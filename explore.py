
import requests

BASE_URL = "https://hostelgatepass.ssn.edu.in"

session = requests.Session()

# Discover authentication providers
r = session.get(f"{BASE_URL}/api/auth/providers", timeout=15)
r.raise_for_status()

print("Providers:", r.json())

# Get CSRF token
r = session.get(f"{BASE_URL}/api/auth/csrf", timeout=15)
r.raise_for_status()

csrf = r.json().get("csrfToken")
print("\nCSRF token received:", bool(csrf))

# Check authentication status
r = session.get(f"{BASE_URL}/api/auth/session", timeout=15)
r.raise_for_status()

print("\nSession:", r.json())

# Inspect stored cookies without exposing values
print("\nStored cookies:")
for cookie in session.cookies:
    print(cookie.name)

# Check dashboard access
r = session.get(
    f"{BASE_URL}/dashboard/request",
    allow_redirects=False,
    timeout=15
)

print("\nDashboard status:", r.status_code)
print("Redirect:", r.headers.get("Location"))
