# Gatepass V4 — Liquid Glass × Swiss Typography × Digital Tickets

Premium native macOS menu bar application (`Gatepass.app`, `2.8 MB`) combining **Apple Liquid Glass** (`macOS 26+` with graceful `Material` fallbacks), **Swiss International Typography** (`Helvetica Neue` editorial display + `SF Pro` native controls), and **Apple Wallet-inspired digital gatepass tickets** — powered by the preserved Python + Playwright backend.

> **Safety status:** Live submissions remain **disabled**. `com.example.gatepass` is stopped and configured with `--dry-run` until you review dry-run results and confirm automation permission under SSN's portal rules.

## Visual & Architecture Highlights

- **Brand identity:** `gatepass.` (`SSN / PERSONAL UTILITY`) with Crimson `#B51D40`, Carbon `#141416`, Mercury `#88888E`, Paper `#F3F3F0`, muted midnight blue for Home passes, and desaturated graphite for completed/inactive passes.
- **Native Liquid Glass (`macOS 26+`):** Uses `GlassEffectContainer` and `.glassEffect(.regular.interactive(), in:)` for floating controls, action buttons, and filter bars, with `.ultraThinMaterial` fallbacks on macOS 13–15 and full respect for `Reduce Transparency` and `Reduce Motion`.
- **Signature Digital Gatepass Ticket (`macos/TicketView.swift`):** Tactile opaque paper/carbon ticket surfaces with geometric edge notches, perforated dividers aligned to the notches, oversized tabular departure/return times, expandable real approval metadata, semantic status icons + labels, and live unapproved preview mode in the Ticket Builder.
- **Deliberate Safety:** Gym confirmation intentionally omits `.defaultAction` on `Submit Outpass` so accidental `Return` presses cannot trigger a request.
- **Explicit Auth Freshness:** Popover & Settings explicitly distinguish **`Verified`** (fresh check ≤ 15m), **`Cached OK`** (older cached session), **`Unverified`**, **`Expired`**, and **`Missing`**.
- **Custom Icon:** Minimalist notched-ticket × doorway `AppIcon.icns` (`#B51D40` → `#141416`) plus matching monochrome template menu bar icon.
- **Preserved Backend:** `gatepass/`, `BackendBridge.swift`, JSON IPC contracts, `SMAppService` login integration, `outpass.lock` concurrency lock, and all `31` offline automated tests are intact.

## Build, Install & Launch

```bash
# Rebuild & ad-hoc sign Gatepass.app (requires macOS CLT Swift)
bash macos/build_app.sh

# Launch menu bar app (or double-click Gatepass.app in Finder)
open /path/to/gatepass-macos/Gatepass.app
```

Shortcuts inside Gatepass: `⌘N` New Outpass · `⌘R` Refresh Portal · `⌘P` Pause/Resume · `⌘,` Settings · `⌘O` Open Official Portal · `⌘Q` Quit.

## Manual & Testing Commands

```bash
# Offline test suite (31 tests)
.venv/bin/python3 -m unittest discover -s tests -v

# Reconcile / inspect IPC JSON (dry-run / read-only)
.venv/bin/python3 outpass.py --reconcile
.venv/bin/python3 outpass.py --dashboard-json
.venv/bin/python3 outpass.py --dry-run

# Interactive native windows (dry-run by default)
.venv/bin/python3 outpass.py --test-gym 2026-12-29
.venv/bin/python3 outpass.py --weekend-dialog
.venv/bin/python3 outpass.py --home-form

# Render all Light & Dark verification screenshots
./Gatepass.app/Contents/MacOS/Gatepass --render-screenshots ./screenshots

# LaunchAgent controls (currently stopped, plist uses --dry-run)
.venv/bin/python3 outpass.py --scheduler-status
.venv/bin/python3 outpass.py --scheduler-start
.venv/bin/python3 outpass.py --scheduler-stop
```

## Rollback

- **V4 → V3:** `./rollback_v3.sh` (restores `backups/v3/`, keeps `auth.json` untouched)
- **V3 → V2:** `./rollback_v2.sh`
- **V2 → V1:** `./rollback.sh`

## Privacy & Constraints

- Zero Electron, embedded web UI, external hosting, paid fonts, paid APIs, or continuous browser polling.
- `auth.json`, `cookies.txt`, `browser_profile/`, `state.json`, `settings.json`, `portal_cache.json`, `history.json`, logs, `backups/`, and `Gatepass.app/` are gitignored.
