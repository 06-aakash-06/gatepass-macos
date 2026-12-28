
from playwright.sync_api import sync_playwright, expect
from pathlib import Path
from datetime import datetime, timedelta, time
from zoneinfo import ZoneInfo
import subprocess
import json
import sys
import fcntl
import os

os.umask(0o077)

BASE = Path(__file__).resolve().parent
BASE_URL = "https://hostelgatepass.ssn.edu.in"
AUTH = BASE / "auth.json"
HISTORY = BASE / "history.json"
IST = ZoneInfo("Asia/Kolkata")

DRY_RUN = "--live" not in sys.argv
TEST = "--test" in sys.argv


def notify(message):
    script = (
        f"display notification {json.dumps(message)} "
        'with title "SSN Gatepass"'
    )
    subprocess.run(["osascript", "-e", script])


def get_target():
    now = datetime.now(IST)

    if TEST or now.hour >= 20:
        target = now.date() + timedelta(days=1)
    elif time(6, 0) <= now.time() < time(11, 30):
        target = now.date()
    else:
        return None

    if target.weekday() >= 5:
        return None

    return target


def load_history():
    if HISTORY.exists():
        return json.loads(HISTORY.read_text())
    return {}


def save_status(date, status):
    history = load_history()
    history[str(date)] = {
        "status": status,
        "timestamp": datetime.now(IST).isoformat()
    }

    temp = HISTORY.with_suffix(".tmp")
    temp.write_text(json.dumps(history, indent=2))
    temp.replace(HISTORY)


def confirm(date):
    details = f"""Date: {date.strftime('%A, %d %B %Y')}
Departure: 3:40 PM
Return: 9:29 PM
Destination: Kelambakkam
Purpose: Gym

{"DRY RUN" if DRY_RUN else "Create outpass?"}"""

    script = f'''
    display dialog "{details}" ¬
    with title "SSN Gatepass" ¬
    buttons {{"Skip", "Submit"}} ¬
    default button "Submit" ¬
    with icon note ¬
    giving up after 300
    '''

    result = subprocess.run(
        ["osascript", "-e", script],
        capture_output=True,
        text=True
    )

    if "button returned:Submit" in result.stdout:
        return "submit"

    if "button returned:Skip" in result.stdout:
        return "skip"

    return "timeout"


def find_conflicts(page, target):
    start = datetime.combine(target, time(15, 40))
    end = datetime.combine(target, time(21, 29))

    table = page.locator("table").first
    table.wait_for()

    headers = table.locator("thead th").all_inner_texts()

    if headers != [
        "Type", "Departure", "Return",
        "Status", "Approvals", "Actions"
    ]:
        raise RuntimeError("Unexpected table headings")

    rows = table.locator("tbody tr").all()
    conflicts = []

    for row in rows:
        cells = row.locator("td").all_inner_texts()

        if len(cells) != 6:
            raise RuntimeError("Unexpected table structure")

        kind, dep, ret, status, _, _ = cells

        if status.strip().lower() in [
            "cancelled", "rejected"
        ]:
            continue

        old_start = datetime.strptime(
            dep.strip(), "%d %b %Y, %I:%M %p"
        )
        old_end = datetime.strptime(
            ret.strip(), "%d %b %Y, %I:%M %p"
        )

        if old_start < end and old_end > start:
            conflicts.append(cells[:4])

    print("Records checked:", len(rows))
    return conflicts


def fill_form(page, target):
    page.get_by_role(
        "button", name="New Request", exact=True
    ).click()

    page.get_by_role("combobox").click()

    page.get_by_role(
        "option", name="Evening Out Pass", exact=True
    ).click()

    fields = {
        "departureDate": str(target),
        "departureTime": "15:40",
        "returnTime": "21:29",
        "place": "Kelambakkam",
        "purpose": "Gym"
    }

    for name, value in fields.items():
        page.locator(f'input[name="{name}"]').fill(value)

    fields["returnDate"] = str(target)

    for name, value in fields.items():
        expect(
            page.locator(f'input[name="{name}"]')
        ).to_have_value(value)

    print("All form values verified")


def valid_deadline(target):
    departure = datetime.combine(
        target, time(15, 40), tzinfo=IST
    )

    return (
        departure - datetime.now(IST)
        >= timedelta(hours=4)
    )


def main():
    target = get_target()

    if target is None:
        print("Outside execution window")
        return

    print("Target date:", target)
    print("Dry run:", DRY_RUN)

    history = load_history()

    if str(target) in history and not TEST:
        print("Date already handled:", history[str(target)])
        return

    if not valid_deadline(target):
        print("Four-hour advance deadline missed")
        return

    if not AUTH.exists():
        notify("Login required. Run login.py.")
        return

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=not DRY_RUN)

        try:
            context = browser.new_context(
                storage_state=str(AUTH)
            )

            session = context.request.get(
                BASE_URL + "/api/auth/session"
            ).json()

            if not session or not session.get("user"):
                notify("Session expired. Run login.py.")
                return

            page = context.new_page()
            page.goto(BASE_URL + "/dashboard/request")

            conflicts = find_conflicts(page, target)

            if conflicts:
                print("Existing overlapping outpass:", conflicts)
                return

            decision = confirm(target)

            if decision == "skip":
                if not DRY_RUN:
                    save_status(target, "skipped")
                print("Skipped")
                return

            if decision != "submit":
                print("Confirmation timed out")
                return

            if not valid_deadline(target):
                print("Submission deadline missed")
                return

            # Recheck after confirmation
            page.reload()

            if find_conflicts(page, target):
                print("Overlapping request now exists")
                return

            fill_form(page, target)

            if DRY_RUN:
                print("DRY RUN: Nothing submitted")
                input("Inspect form and press Enter to close: ")
                return

            # Record attempt before submitting.
            # Prevent automatic retries if result is uncertain.
            save_status(target, "submission_pending")

            with page.expect_response(
                lambda r: (
                    r.request.method == "POST"
                    and "/dashboard/request" in r.url
                    and "text/x-component" in
                    r.headers.get("content-type", "")
                ),
                timeout=30000
            ) as response_info:
                page.get_by_role(
                    "button",
                    name="Submit Request",
                    exact=True
                ).click()

            response = response_info.value
            body = response.text()
            result = None

            for line in body.splitlines():
                _, separator, payload = line.partition(":")

                if not separator:
                    continue

                try:
                    data = json.loads(payload)
                except json.JSONDecodeError:
                    continue

                if isinstance(data, dict) and "success" in data:
                    result = data
                    break

            if (
                response.ok
                and result
                and result.get("success") is True
                and result.get("id")
            ):
                save_status(target, "submitted")
                print("Outpass created:", result["id"])
                notify(f"Outpass created for {target}. Awaiting approval.")
            else:
                save_status(target, "needs_review")
                notify("Submission not confirmed. Check portal manually.")
                print("Submission not confirmed")

        finally:
            browser.close()


if __name__ == "__main__":
    with open(BASE / "outpass.lock", "a") as lock:
        try:
            fcntl.flock(
                lock,
                fcntl.LOCK_EX | fcntl.LOCK_NB
            )
        except BlockingIOError:
            print("Another instance is already running")
            sys.exit(0)

        try:
            main()
        except Exception as error:
            print("Error:", error)
            notify("Gatepass script error. Check terminal or logs.")
            sys.exit(1)
