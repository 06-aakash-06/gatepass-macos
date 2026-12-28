# Security Policy

## Private Runtime Data

Gatepass handles personal university authentication sessions and hostel outpass records **strictly locally**. The following files must never be committed, uploaded, or shared:

- `auth.json`, `cookies.txt`, `browser_profile/`
- `state.json`, `history.json`, `settings.json`, `portal_cache.json`
- `gatepass.log`, `gatepass-error.log`, `dashboard.html`, `login.html`
- `backups/` and compiled `Gatepass.app/` bundles

Runtime JSON files are written atomically under `umask 0077` (`0600` permissions). Playwright error messages are passed through `sanitize_error()` to redact cookies, authorization headers, CSRF tokens, and session tokens before logging.

## Operational Safeguards

- **Dry-run by default:** Scheduled automation and CLI checks default to dry-run mode, aborting all non-GET network requests at the Playwright routing layer.
- **Explicit confirmation:** Live submissions require deliberate user confirmation and re-check live portal overlaps immediately before submitting.
- **No blind retries:** Uncertain submission outcomes enter `needs_review` and block automatic retry until manually reconciled.
- **No access-control bypass:** Gatepass preserves standard Microsoft Entra ID login, portal validation rules, monthly quotas, advance-notice windows, and mentor/warden approval requirements.

## Reporting Security Issues

This is a private personal utility. If you discover a security or privacy issue, open a private issue or contact the repository owner directly via GitHub. Do not include session tokens, cookies, personal portal records, or credentials in reports.
