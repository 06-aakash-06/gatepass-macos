from playwright.sync_api import sync_playwright
from pathlib import Path

BASE_URL = "https://hostelgatepass.ssn.edu.in"
STATE = Path(__file__).resolve().parent / "auth.json"

with sync_playwright() as p:
    browser = p.chromium.launch(headless=False)

    context = browser.new_context(
        storage_state=str(STATE)
    )

    page = context.new_page()
    page.goto(BASE_URL + "/dashboard/request")

    input("Open the New Request form, then press Enter: ")

    controls = page.locator(
        "input, select, textarea, button, [role='combobox']"
    ).evaluate_all("""
        elements => elements.filter(e => e.getClientRects().length)
        .map(e => ({
            tag: e.tagName,
            type: e.getAttribute('type'),
            name: e.getAttribute('name'),
            id: e.id,
            role: e.getAttribute('role'),
            placeholder: e.getAttribute('placeholder'),
            text: e.innerText?.trim().slice(0, 100)
        }))
    """)

    for control in controls:
        print(control)

    browser.close()