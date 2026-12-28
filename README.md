# SSN Hostel Gatepass Automation V2

Lightweight local macOS background utility for automated SSN hostel outpass scheduling with conditional Friday gym prompts, native macOS home-pass request entry, and portal-backed reconciliation.

> **Important:** Scheduled execution stays **unloaded** (or in `--dry-run` mode) until you review dry-run results and explicitly verify automation permission under SSN's portal rules.

## Architecture

- **`outpass.py`** — Thin CLI entry point (keeps existing LaunchAgent path stable).
- **`gatepass/config.py`** — IST timezone, scheduling windows, portal rules, defaults, and file paths.
- **`gatepass/models.py`** — `PortalRecord`, `PassRequest` (per-type portal validation), and `SubmissionOutcome`.
- **`gatepass/portal.py`** — Headless Playwright client with hard mutation blocking in dry-run, cookie-safe error redaction, table/pagination parsing, form filling for all 4 pass types (including `Holiday Pass` sub-types), and Next.js Flight response verification.
- **`gatepass/scheduler.py`** — Pure scheduling, interval overlap detection, multi-day home-trip classification, 60-minute deferral, and portal-to-state reconciliation.
- **`gatepass/state.py`** — Atomic JSON persistence (`state.json`, `0600`), V1 `history.json` migration, notification throttling, and exclusive `flock` concurrency lock (`outpass.lock`).
- **`gatepass/ui.py`** — Native macOS AppleScript dialogs/notifications and SwiftUI form launcher.
- **`macos/HomePassForm.swift`** — Compact single-window native macOS SwiftUI form (compiled to `bin/home-pass-form`).
- **`tests/`** — Offline unit tests for scheduling, reconciliation, parsing, validation, locking, and migration.
- **`backups/v1/`** & **`rollback.sh`** — Complete V1 backup and rollback helper (gitignored).

## Scheduling Behaviour (Asia/Kolkata IST)

| Workflow | Window | Details |
| --- | --- | --- |
| **Regular gym (Mon–Thu)** | Prev evening `20:00–23:59`, fallback `06:00–11:30` | `Evening Out Pass`, `15:40 → 21:29`, `Kelambakkam`, `Gym`. Enforces ≥4h advance. |
| **Weekend planning** | Wed evening `20:00–23:59`, fallback Thu `06:00–23:59` & Fri `06:00–11:30` | Separate state key from Thursday gym. Suppressed if an active multi-day home pass exists on the portal. |
| **Home pass form** | Triggered on `Going Home` (or `--home-form`) | Native SwiftUI window: `Working Day Pass` (default), `Weekend Pass`, `Holiday Pass` (+ sub-type), `Evening Out Pass`. Departure time starts blank. |
| **Conditional Friday gym** | Thu evening `20:00–23:59`, fallback Fri `06:00–11:30` | Prompted only if weekend decision is `staying` and no overlapping pass exists. Suppressed for `going_home` or overlapping active passes; reopened automatically if a home pass is cancelled/rejected. |
| **Sat & Sun gym** | Never prompted | Always manual. |

- **Skip** (gym) suppresses that date permanently until manually reset (`--reset-gym`).
- **Later** or dismissed/timed-out dialogs defer the next prompt by **60 minutes** (not 15 minutes).
- **Portal is source of truth**: active overlapping passes (`Pending`, `Approved`, `Completed`, or unknown status) block duplicates; `Cancelled` and `Rejected` do not block and automatically reopen cancelled submissions.
- **Short Friday passes** (e.g., Fri `08:00–18:00`) are **not** misclassified as weekend home trips, though they still block overlapping Friday gym hours.
- **Uncertain submissions** (`needs_review`) never auto-retry.

## Build Native Form

```bash
mkdir -p bin
swiftc -O macos/HomePassForm.swift -o bin/home-pass-form
```

## Manual Commands

Run from `/path/to/gatepass-macos` (no venv activation needed):

```bash
# Dry-run scheduled check (default; never submits)
.venv/bin/python3 outpass.py --dry-run

# Inspect current persistent state (migrates history.json automatically)
.venv/bin/python3 outpass.py --status

# Reconcile local state against live portal without prompting or submitting
.venv/bin/python3 outpass.py --reconcile

# Test weekend planning dialog (dry-run)
.venv/bin/python3 outpass.py --weekend-dialog

# Open custom native home pass form (dry-run by default)
.venv/bin/python3 outpass.py --home-form

# Test gym confirmation dialog & dry-run form verification
.venv/bin/python3 outpass.py --test-gym
.venv/bin/python3 outpass.py --test-gym 2026-12-29

# Reset a specific gym decision (e.g., explicit skip or needs_review)
.venv/bin/python3 outpass.py --reset-gym 2026-12-28

# Change weekend decision for the current/specified week
.venv/bin/python3 outpass.py --set-weekend current staying
.venv/bin/python3 outpass.py --set-weekend current going_home
.venv/bin/python3 outpass.py --set-weekend current unknown

# Renew Microsoft Entra ID authentication
.venv/bin/python3 outpass.py --login

# Scheduler controls (LaunchAgent: com.example.gatepass)
.venv/bin/python3 outpass.py --scheduler-status
.venv/bin/python3 outpass.py --scheduler-stop
.venv/bin/python3 outpass.py --scheduler-start

# View logs
tail -n 50 gatepass.log gatepass-error.log

# Run offline tests
.venv/bin/python3 -m unittest discover -s tests -v

# Roll back to V1
./rollback.sh
```

## Activating Live Submissions (Only After Review)

Live submission is **disabled** during setup. Once you verify dry-run results and confirm automation permission with SSN's portal rules, update `~/Library/LaunchAgents/com.example.gatepass.plist` to pass `--live` (or keep `--dry-run` for prompt-only dry runs), then start:

```bash
.venv/bin/python3 outpass.py --scheduler-start
```

## Security & Privacy

- `auth.json`, `cookies.txt`, `browser_profile/`, `state.json`, `history.json`, logs, and `backups/` are excluded via `.gitignore`.
- Runtime files are written atomically with `umask 0077` (`0600` permissions).
- Playwright error messages are redacted before logging so cookies/session tokens are never written to logs.

## Troubleshooting

- **Session expired:** Run `.venv/bin/python3 outpass.py --login`. Auth-expiry notifications are throttled to once every 6 hours.
- **Network unavailable / sleep-wake:** Temporary failures fail safely and are throttled to once every 3 hours.
- **Portal table changed:** Parsing fails safely rather than submitting blindly; check `gatepass.log` / `gatepass-error.log`.
- **Native form missing:** Recompile `macos/HomePassForm.swift` to `bin/home-pass-form`.
