from playwright.sync_api import sync_playwright
from pathlib import Path
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

BASE_URL = "https://hostelgatepass.ssn.edu.in"
STATE = Path(__file__).resolve().parent / "auth.json"

IST = ZoneInfo("Asia/Kolkata")
target = datetime.now(IST).date() + timedelta(days=1)

start = datetime.fromisoformat(f"{target}T15:40")
end = datetime.fromisoformat(f"{target}T21:29")

print("Checking outpasses for:", target)

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)

    context = browser.new_context(
        storage_state=str(STATE)
    )

    page = context.new_page()
    page.goto(BASE_URL + "/dashboard/request")

    page.locator("table").first.wait_for()

    rows = page.locator("table tbody tr").all()

    conflicts = []

    for row in rows:
        cells = row.locator("td").all_inner_texts()

        if len(cells) != 6:
            raise RuntimeError("Unexpected table structure")

        pass_type, departure, ret, status, _, _ = cells

        if status.strip().lower() in ["cancelled", "rejected"]:
            continue

        existing_start = datetime.strptime(
            departure.strip(), "%d %b %Y, %I:%M %p"
        )

        existing_end = datetime.strptime(
            ret.strip(), "%d %b %Y, %I:%M %p"
        )

        if existing_start < end and existing_end > start:
            conflicts.append({
                "type": pass_type,
                "departure": departure,
                "return": ret,
                "status": status
            })

    print("Records checked:", len(rows))

    if conflicts:
        print("Overlapping outpass found!")
        for conflict in conflicts:
            print(conflict)
    else:
        print("No overlapping outpasses found.")

    browser.close()