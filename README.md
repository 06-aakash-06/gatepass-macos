# Gatepass V3 — Native macOS Menu Bar & Hostel Outpass Automation

Lightweight, Raycast-inspired native macOS menu bar application (`Gatepass.app`) built with SwiftUI + AppKit, powered by the existing Python + Playwright backend for SSN hostel outpasses.

> **Safety status:** Live submissions remain **disabled**. `com.example.gatepass` is stopped and configured with `--dry-run` until you review dry-run results and confirm automation permission under SSN's portal rules.

## Architecture

- **`Gatepass.app`** — Signed local native macOS menu bar bundle (`LSUIElement`, custom `AppIcon.icns`, automatic Light/Dark appearance, deep crimson accent, zero Electron/browser UI, zero continuous polling).
  - **`macos/ThemeAndModels.swift`** — Adaptive crimson design system, reusable cards/badges/action rows, IST helpers, validation, and IPC DTOs.
  - **`macos/BackendBridge.swift`** — Lightweight async `Process` bridge calling `.venv/bin/python3 outpass.py` + `SMAppService` Launch at Login.
  - **`macos/DialogsAndForms.swift`** — Unified native floating windows: daily gym confirmation, weekend planning (`Going Home` / `Staying in Hostel` / `Later`), custom outpass form (with `Holiday Pass` sub-types & blank departure time), submission confirmation, feedback, authentication expiry, settings, and passes/activity log viewer.
  - **`macos/MenuBarMain.swift`** — `NSStatusItem` + `NSPopover`, keyboard shortcuts (`⌘N`, `⌘R`, `⌘P`, `⌘,`, `⌘O`, `⌘Q`), `--dialog <type>` floating prompt mode (invoked by Python/LaunchAgent), and `--render-screenshots <dir>`.
  - **`macos/generate_icon.swift`** & **`macos/build_app.sh`** — Icon generator and single-command bundle/sign builder.
- **Python Backend (`gatepass/`)** — Remains the single source of truth for authentication, portal access, overlap detection, scheduling, validation, and atomic state:
  - `config.py`, `models.py`, `portal.py`, `scheduler.py`, `state.py`, `settings.py`, `ipc.py`, `ui.py`, `cli.py`.
  - IPC files (gitignored, `0600`): `state.json`, `settings.json`, `portal_cache.json`, `outpass.lock`.
- **Concurrency Safety:** Menu bar actions and LaunchAgent runs share `outpass.lock` (`fcntl.flock`), preventing duplicate prompts or submissions.

## Menu Bar App Features & Shortcuts

| Action | Shortcut | Notes |
| --- | --- | --- |
| Create Custom Outpass | `⌘N` | Opens native form (dry-run by default unless LaunchAgent is in `--live` mode). |
| Refresh Portal Data | `⌘R` | Single headless read-only sync updating `portal_cache.json`. |
| Pause / Resume Automation | `⌘P` | Persists `automation_paused` in `settings.json`. |
| Settings | `⌘,` | Gym schedule/times, weekend prompt day/time, retry interval, home defaults, notifications, Launch at Login. |
| Open Official Portal | `⌘O` | Opens `hostelgatepass.ssn.edu.in/dashboard/request`. |
| Quit Gatepass | `⌘Q` | Quits menu bar app cleanly (does not affect `state.json`). |

The popover displays **real** backend data only: upcoming active outpasses, next **planned** automated pass (clearly marked `Planned` / dashed border), approval status, weekend decision, auth status (`Signed In` / `Expired` / `Missing` / `Unverified`), agent status, and last sync time.

## Build, Install & Launch

```bash
# Rebuild & ad-hoc sign Gatepass.app
bash macos/build_app.sh

# Open from terminal (or double-click Gatepass.app in Finder)
open Gatepass.app
```

To enable Launch at Login, open **Settings… (`⌘,`)** and toggle **Launch Gatepass at login** (uses native macOS `SMAppService`).

## CLI & Manual Controls

Run from `/path/to/gatepass-macos`:

```bash
# Dry-run scheduled check (default; never submits)
.venv/bin/python3 outpass.py --dry-run

# JSON IPC inspection
.venv/bin/python3 outpass.py --dashboard-json
.venv/bin/python3 outpass.py --sync-json
.venv/bin/python3 outpass.py --get-settings-json

# Native dialog previews
.venv/bin/python3 outpass.py --test-gym 2026-12-29
.venv/bin/python3 outpass.py --weekend-dialog
.venv/bin/python3 outpass.py --home-form

# Manual overrides & auth
.venv/bin/python3 outpass.py --reconcile
.venv/bin/python3 outpass.py --reset-gym 2026-12-28
.venv/bin/python3 outpass.py --set-weekend current staying
.venv/bin/python3 outpass.py --login

# LaunchAgent controls (currently stopped, plist set to --dry-run)
.venv/bin/python3 outpass.py --scheduler-status
.venv/bin/python3 outpass.py --scheduler-start
.venv/bin/python3 outpass.py --scheduler-stop

# Run all offline tests
.venv/bin/python3 -m unittest discover -s tests -v
```

## Rollback

- **Roll back V3 → V2:** `./rollback_v2.sh` (restores `backups/v2/` without touching `auth.json`).
- **Roll back V2 → V1:** `./rollback.sh` (restores `backups/v1/` without touching `auth.json`).

## Privacy & Security

- `auth.json`, `cookies.txt`, `browser_profile/`, `state.json`, `settings.json`, `portal_cache.json`, `history.json`, logs, `backups/`, and `Gatepass.app/` are gitignored.
- No paid Apple Developer account, Electron, cloud service, or continuous background browser polling is used.
- Cookie/token headers are redacted from error output before logging.
