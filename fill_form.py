from playwright.sync_api import sync_playwright
from pathlib import Path
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

BASE_URL = "https://hostelgatepass.ssn.edu.in"
STATE = Path(__file__).resolve().parent / "auth.json"

date = (
    datetime.now(ZoneInfo("Asia/Kolkata")).date()
    + timedelta(days=1)
).isoformat()

with sync_playwright() as p:
    browser = p.chromium.launch(headless=False)

    context = browser.new_context(
        storage_state=str(STATE)
    )

    page = context.new_page()

    session = context.request.get(
        BASE_URL + "/api/auth/session"
    ).json()

    if not session or not session.get("user"):
        print("Session expired. Run login.py again.")
        browser.close()
        exit()

    page.goto(BASE_URL + "/dashboard/request")

    page.get_by_role(
        "button", name="New Request", exact=True
    ).click()

    page.get_by_role("combobox").click()

    page.get_by_role(
        "option", name="Evening Out Pass", exact=True
    ).click()

    fields = {
        "departureDate": date,
        "departureTime": "15:40",
        "returnTime": "21:29",
        "place": "Kelambakkam",
        "purpose": "Gym"
    }

    for name, value in fields.items():
        page.locator(f'input[name="{name}"]').fill(value)
        print(f"{name}: {value}")

    # Verify the automatically filled return date
    actual_return = page.locator(
        'input[name="returnDate"]'
    ).input_value()

    assert actual_return == date, "Return date mismatch"

    # Verify all other fields
    for name, expected in fields.items():
        actual = page.locator(
            f'input[name="{name}"]'
        ).input_value()

        assert actual == expected, (
            f"{name}: expected {expected}, got {actual}"
        )

    print("\nAll field values verified.")
    print("Form filled successfully.")
    print("DRY RUN: Nothing submitted.")

    input("\nInspect the form and press Enter to close: ")

    browser.close()