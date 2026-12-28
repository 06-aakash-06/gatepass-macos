# gatepass

A native macOS hostel gatepass assistant featuring intelligent scheduling, chromatic **Liquid Glass** tickets, and automated dry-run-first request workflows for SSN College of Engineering's hostel portal.

Gatepass turns routine outpass scheduling into a compact personal departure terminal built with **SwiftUI**, **AppKit**, and a reliable **Python + Playwright** backend — with no Electron, no embedded web frontend, no cloud services, and no continuous browser polling.

---

## Glass Transit (V5)

V5 reimagines Gatepass around three principles:

- **Chromatic Liquid Glass:** Tickets themselves are translucent optical glass tinted by semantic category using genuine macOS 26+ `Glass.regular.tint(_:)` APIs layered behind typography (with `.ultraThinMaterial` fallbacks on macOS 13–15 and full `Reduce Transparency` support):
  - **Gym:** botanical chartreuse glass with deep forest ink (`#294B17`).
  - **Home:** warm peach / muted rose glass with deep plum ink (`#702C40`).
  - **Other outings:** lavender / periwinkle glass with deep indigo ink (`#343477`).
  - **Inactive passes:** desaturated smoke glass with graphite ink.
- **Swiss Typography:** `Helvetica Neue` display headings and oversized tabular departure/return numerals paired with `SF Pro` native controls.
- **Detachable Ticket Stub Interaction:** Primary confirmation is physically integrated into the ticket as a perforated glass stub. Hover lifts the stub and highlights the seam; confirming tears, drops, rotates, and fades the stub while immediately starting the real backend lifecycle (`Checking portal…` → `Verified (dry run)` / `Submitted · Pending` / `Needs review`), smoothly reattaching on definite pre-submission failure.

---

## Visual Tour

> All screenshots and the interaction GIF below are rendered from **synthetic demonstration fixtures** (`DashboardSnapshot.previewSample()`). No personal portal records or credentials are shown.

### Detachable Ticket Stub Interaction
![Detachable ticket stub lifecycle animation](docs/assets/ticket_stub_demo.gif)

### Menu Bar Popover (Light & Dark)
| Light | Dark |
| --- | --- |
| ![Menu bar popover light](docs/assets/popover_light.png) | ![Menu bar popover dark](docs/assets/popover_dark.png) |

### Gym Confirmation & Weekend Planner
| Gym Confirmation (Wallpaper) | Gym Confirmation (Dark) |
| --- | --- |
| ![Gym confirmation wallpaper](docs/assets/gym_confirm_wallpaper.png) | ![Gym confirmation dark](docs/assets/gym_confirm_dark.png) |

| Weekend Planner (Wallpaper) | Weekend Planner (Dark) |
| --- | --- |
| ![Weekend planner wallpaper](docs/assets/weekend_plan_wallpaper.png) | ![Weekend planner dark](docs/assets/weekend_plan_dark.png) |

### Ticket Builder & Wallet History
| Home Pass Builder (Blank Dep. Time) | Evening Outing Builder (Lavender) |
| --- | --- |
| ![Home pass builder](docs/assets/ticket_builder_light.png) | ![Outing pass builder](docs/assets/outing_builder_light.png) |

| Wallet History (Light) | Expanded Ticket Details (Dark) |
| --- | --- |
| ![Wallet history](docs/assets/wallet_history_light.png) | ![Expanded ticket dark](docs/assets/wallet_expanded_dark.png) |

### Settings
![Settings window](docs/assets/settings_light.png)

---

## Features

- **Weekday gym scheduling (Mon–Thu):** Previous-evening window (`20:00–23:59` IST, including Sunday night for Monday) and morning fallback (`06:00–11:30` IST), enforcing the portal's ≥ 4h advance notice requirement.
- **Wednesday weekend planning:** Separate decision key from Thursday gym, with Thursday and Friday-morning fallbacks; automatically suppressed when an active multi-day home pass exists on the portal.
- **Conditional Friday gym:** Offered only when staying in the hostel and no overlapping pass covers `15:40–21:29`. Re-opens automatically if a home pass is cancelled or rejected. Saturday and Sunday gym passes remain manual.
- **Editable custom outpass builder:** Supports `Working Day Pass`, `Weekend Pass`, `Holiday Pass` (with `Study Holiday`, `Semester Break`, and `Declared Holiday` sub-types), and `Evening Out Pass` (auto-synced read-only return date). Home departure time intentionally starts blank so it must be entered manually.
- **Portal-backed detection & reconciliation:** Detects passes submitted from phone or browser, treats `Pending`/`Approved`/`Completed`/unknown statuses conservatively as blocking, excludes `Cancelled`/`Rejected`, avoids misclassifying short Friday daytime passes as home trips, and respects explicit user skips.
- **Dry-run-first safety:** Dry-run mode aborts all non-GET requests at the Playwright layer. Live submission re-checks overlaps immediately before submitting and transitions uncertain responses to `needs_review` with automatic retries disabled.
- **Native macOS experience:** Compact menu bar popover, unified native dialogs, cached Wallet history, settings persistence, `SMAppService` Launch at Login, keyboard shortcuts (`⌘N`, `⌘R`, `⌘P`, `⌘,`, `⌘O`, `⌘Q`), and authentic `Verified` vs `Cached sign-in` auth indicators.

---

## Architecture

```mermaid
flowchart LR
    LA["macOS LaunchAgent (15m)"] --> CLI["outpass.py / gatepass.cli"]
    MB["Gatepass.app (Menu Bar)"] --> BB["BackendBridge (async Process)"]
    BB -->|"JSON IPC"| CLI
    CLI --> LOCK["outpass.lock (fcntl.flock)"]
    CLI --> SCHED["gatepass.scheduler"]
    CLI --> STATE["state.json / settings.json / portal_cache.json"]
    CLI --> PORTAL["gatepass.portal (Headless Playwright)"]
    PORTAL --> SSN["SSN Hostel Gatepass Portal"]
    CLI -->|"--dialog mode"| MB
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for JSON IPC contracts, scheduling rules, request state machine, concurrency locking, and Liquid Glass fallback details.

---

## Technology Stack

- **Frontend:** Swift, SwiftUI, AppKit (`NSStatusItem`, `NSPopover`, `NSVisualEffectView`), `ServiceManagement` (`SMAppService`), native macOS 26+ Liquid Glass (`Glass`, `GlassEffectContainer`), CoreGraphics icon generation.
- **Backend:** Python 3.12+, Playwright (headless Chromium), `requests`, `zoneinfo` (`Asia/Kolkata`), `fcntl` file locking, atomic JSON persistence.
- **Scheduling & CI:** macOS `launchd` LaunchAgent, GitHub Actions (offline backend tests & macOS SDK check).

---

## Installation & Build

### Requirements
- macOS 13.0+ (macOS 26+ SDK required for native Liquid Glass APIs; falls back to `.ultraThinMaterial` on macOS 13–15).
- Xcode Command Line Tools (`swiftc`).
- Python 3.12+ and Chromium via Playwright.

### Setup

```bash
git clone https://github.com/06-aakash-06/gatepass-macos.git
cd gatepass-macos

# Python virtual environment & dependencies
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/playwright install chromium

# Build & ad-hoc sign Gatepass.app
bash macos/build_app.sh

# Install to /Applications and launch the menu bar application
rm -rf /Applications/Gatepass.app
cp -R Gatepass.app /Applications/Gatepass.app
codesign --verify --verbose=1 /Applications/Gatepass.app
open /Applications/Gatepass.app
```

### Login Item Fallback (SMAppService Permission Errors)

The **Launch Gatepass at login** toggle in Settings uses Apple's `SMAppService`. If macOS blocks registration with a permission error (common with ad-hoc signed local builds):

1. Open **System Settings → General → Login Items & Extensions**.
2. Under **Open at Login**, click **+**.
3. Select `/Applications/Gatepass.app` and confirm.

### Local Authentication & Dry-Run Verification

```bash
# Sign in locally via Microsoft Entra ID (writes gitignored auth.json with 0600 permissions)
.venv/bin/python3 outpass.py --login

# Run a read-only reconciliation check against the portal
.venv/bin/python3 outpass.py --reconcile

# Execute scheduled logic in safe dry-run mode (default)
.venv/bin/python3 outpass.py --dry-run
```

Example sanitized configuration templates are provided in [`examples/`](examples/). To use a custom LaunchAgent label locally, set `GATEPASS_LAUNCH_AGENT_LABEL`.

---

## Testing

```bash
.venv/bin/python3 -m unittest discover -s tests -v
```

Unit tests cover (offline, synthetic fixtures only — no live portal calls):
- Mon–Thu & Sunday-evening gym scheduling, Sat/Sun exclusion, and month/year boundaries.
- Conditional Friday gym, Wednesday weekend planning, Thu/Fri fallbacks, weekend decision independence (cancelling builder never reverts `going_home`), `going_home_later`, rollover isolation, and human-readable source labels.
- Manual daily & multi-day home pass detection, short Friday pass filtering, cancelled/rejected reopening, and unknown status handling.
- 4-hour advance cutoff, 60-minute prompt deferral, notification throttling, `flock` concurrency lock, uncertain submission handling, and V1 `history.json` migration.
- Table parsing (including `Holiday Pass` sub-types), Next.js Flight response parsing, cookie/header error redaction, V3 settings validation, portable workspace config precedence, and JSON IPC auth freshness.

No live portal requests are made in unit tests or CI. Desktop-composited WindowServer Liquid Glass refraction, live LaunchAgent popups, and live POST submission require manual verification in an authorized desktop session.

## Operational Controls

> **Release status (`v5.1.0`):** Gatepass has completed a user-confirmed **manually triggered live gym pass submission**. The **automatic scheduled reminder** remains to be verified during normal day-to-day use. Development is officially frozen after `v5.1.0`.

```bash
# Launch installed menu bar app
open /Applications/Gatepass.app

# View or change current weekend decision (e.g. Going Home without creating a pass)
.venv/bin/python3 outpass.py --set-weekend 2027-01-01 going_home
.venv/bin/python3 outpass.py --set-weekend 2027-01-01 staying
.venv/bin/python3 outpass.py --set-weekend 2027-01-01 unknown

# Reset an explicit gym skip
.venv/bin/python3 outpass.py --reset-gym 2026-12-28

# Pause / resume prompts without unloading LaunchAgent
.venv/bin/python3 outpass.py --set-paused true
.venv/bin/python3 outpass.py --set-paused false

# Check, stop, or start LaunchAgent
.venv/bin/python3 outpass.py --scheduler-status
.venv/bin/python3 outpass.py --scheduler-stop
.venv/bin/python3 outpass.py --scheduler-start
```

### Live-Mode Scheduler Configuration

Dry-run mode (`--dry-run`) is the default and aborts all non-GET Playwright requests. To run the 15-minute LaunchAgent in **live mode**, configure the LaunchAgent plist (`~/Library/LaunchAgents/<label>.plist`) so its `ProgramArguments` invoke `.venv/bin/python3 outpass.py` **without** `--dry-run`, then reload with `outpass.py --scheduler-stop && outpass.py --scheduler-start`. Verify the active mode in the Settings header (`Live execution` vs `Dry-run mode`).

### Emergency Stop

To **disable all automation immediately**:
```bash
.venv/bin/python3 outpass.py --scheduler-stop
.venv/bin/python3 outpass.py --set-paused true
```
This unloads the LaunchAgent and pauses prompts without deleting your local history, settings, or portal cache. Local migration backups remain outside Git at `~/.gatepass-migration-backup-20261228` and version backups inside `backups/` (gitignored).

---

## Privacy, Security & Responsible Use

- Credentials (`auth.json`), cookies, browser profiles, private runtime state (`state.json`, `settings.json`, `portal_cache.json`, `history.json`), logs, backups, and built `.app` bundles are gitignored.
- Runtime files use `umask 0077` (`0600`). Error logs redact cookie and session headers before output.
- Dry-run mode is the default and blocks all non-GET Playwright requests. Live execution requires explicit user confirmation and never bypasses portal validation, authentication, quotas, or approval workflows.
- **Disclaimer:** Gatepass is an independent personal project and is not affiliated with or endorsed by SSN College of Engineering. Portal structure changes may break automation, and institutional permission should be confirmed before enabling live automated submissions.

---

## Documentation

- [CHANGELOG.md](CHANGELOG.md) — V1 through V5 evolution (noting retrospective imports from local backups).
- [SECURITY.md](SECURITY.md) — Credential boundaries, safeguards, and reporting guidance.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — Backend/frontend design, IPC contracts, state machine, and Liquid Glass details.
