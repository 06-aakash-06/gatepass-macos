from playwright.sync_api import sync_playwright
from pathlib import Path
import os

BASE_URL = "https://hostelgatepass.ssn.edu.in"
STATE = Path(__file__).resolve().parent / "auth.json"

os.umask(0o077)

with sync_playwright() as p:
    browser = p.chromium.launch(headless=False)
    context = browser.new_context()
    page = context.new_page()

    page.goto(BASE_URL + "/dashboard/request")

    input("Complete Microsoft login and press Enter: ")

    r = context.request.get(BASE_URL + "/api/auth/session")
    data = r.json()

    if data and data.get("user"):
        context.storage_state(path=str(STATE))
        print("Authenticated: True")
        print("Session saved successfully")
    else:
        print("Authentication failed. Session not saved.")

    browser.close()