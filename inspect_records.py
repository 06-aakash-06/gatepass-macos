from playwright.sync_api import sync_playwright
from pathlib import Path

BASE_URL = "https://hostelgatepass.ssn.edu.in"
STATE = Path(__file__).resolve().parent / "auth.json"

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)

    context = browser.new_context(
        storage_state=str(STATE)
    )

    page = context.new_page()
    page.goto(BASE_URL + "/dashboard/request")

    page.locator("table").first.wait_for()

    rows = page.locator("table tr").all()

    print("Total rows:", len(rows))

    for row in rows[:6]:
        cells = row.locator("th, td").all_inner_texts()
        print(cells)

    browser.close()