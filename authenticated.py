from playwright.sync_api import sync_playwright
from pathlib import Path

BASE_URL = "https://hostelgatepass.ssn.edu.in"
STATE = Path(__file__).resolve().parent / "auth.json"

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)

    context = browser.new_context(
        storage_state=str(STATE)
    )

    r = context.request.get(BASE_URL + "/api/auth/session")
    data = r.json()

    print("Session status:", r.status)
    print("Authenticated:", bool(data and data.get("user")))

    r = context.request.get(
    BASE_URL + "/dashboard/request",
    max_redirects=0
)

    print("Dashboard status:", r.status)
    print("Content type:", r.headers.get("content-type"))
    print("Response size:", len(r.body()), "bytes")
    
    Path("dashboard.html").write_text(r.text(), encoding="utf-8")

    print("Dashboard HTML saved")
    browser.close()