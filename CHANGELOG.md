# Changelog

> Historical versions **V1.0.0** through **V4.0.0** were imported retrospectively into this repository from preserved local backups using current commit timestamps. No historical dates or intermediate commits were fabricated.

## v5.1.0 — Final Release & Development Freeze
- **First user-confirmed live submission:** Completed a manually triggered live gym pass submission through Gatepass V5.1. The automatic scheduled reminder workflow remains to be verified during normal day-to-day use. Development is officially frozen after `v5.1.0`.
- **Menu bar popover positioning & lifecycle:** Fixed Settings two-line weekend status truncation (`d4dbd9f`), balanced Weekend planner card height/wrapping so descriptions are never clipped, and replaced reused `NSHostingController` state with a fresh `NSPopover` + `NSHostingController` per open (`3524dda`) with `maxHeight` bounds, `ScrollView` fallback, and passive downward-only top-edge clamping.
- **Weekend decision independence:** Selecting `Going Home` persists immediately before opening the pass builder, shows confirmation with **Build pass** and **Apply later** options, suppresses conditional Friday gym, and is never reverted if the builder is cancelled. Selecting `Staying in Hostel` shows an explicit save confirmation explaining Friday gym eligibility. Decisions are scoped per weekend and include human-readable source wording (e.g., `Set manually`, `Confirmed in planner`, `Detected on portal · Working Day Pass`).
- **Native macOS editing shortcuts:** Installed a standard AppKit main menu (`Application`, `Edit`, `Window`) so `⌘A`, `⌘C`, `⌘V`, `⌘X`, `⌘Z`, `⇧⌘Z`, `Tab`/`⇧Tab`, and arrow navigation work natively via the responder chain across both menu bar windows and standalone `--dialog` windows.
- **Persistent ticket stub & validation recovery:** Kept the review stub attached and visibly disabled while inputs are missing or invalid, re-enabling it automatically when fields become valid without reopening the builder. Preserved entered values when returning from Review and surfaced field-level errors adjacent to each input.
- **Pass builder & 24-hour time entry:** Replaced stepper date pickers with compact graphical calendar popovers connected as a Departure → Return journey, and introduced an AppKit-backed `HH : MM` time entry control (`1540` → `15:40`, `0800` → `08:00`, auto-advance, paste/backspace/arrow support, `-- : --` blank home departure placeholder, zero silent coercion) across both the builder and Settings.
- **Consistent window corners & result screens:** Unified floating windows with continuous 16pt rounded `NSVisualEffectView` containers so all four corners share matching macOS curvature. Unified dry-run verification styling (`kind="dry_run"`, `checkmark.shield`, cool sage tint) across Gym and custom pass workflows so dry-run results stay unmistakably distinct from live submissions.
- **Same-day ticket dates:** Wallet tickets now render a single date (e.g., `Tue, 29 Dec`) when departure and return fall on the same day.
- **Regression tests:** Added `tests/test_v51.py` covering weekend decision independence, builder cancellation, `going_home_later`, rollover isolation, human-readable IPC labels, isolated Skip/Later & Friday gym acceptance checks, overlap/lock/`needs_review` safeguards, auth failure redaction, and strict time validation.

## v5.0.0 — Glass Transit
- Replaced V4's single-accent visual system with **chromatic Liquid Glass** ticket identities:
  - Gym: botanical chartreuse glass with deep forest ink (`#294B17`).
  - Home: warm peach/apricot/rose glass with deep plum ink (`#702C40`).
  - Other outings: lavender/periwinkle glass with deep indigo ink (`#343477`).
  - Inactive passes: desaturated smoke glass with graphite ink.
- Implemented genuine `#available(macOS 26.0, *)` `Glass.regular.tint(_:)` layered in `.background`, translucent AppKit windows (`isOpaque = false`), and `Material` / `Reduce Transparency` fallbacks.
- Introduced the **detachable glass ticket stub** confirmation interaction with hover lift, spring separation, real backend lifecycle transitions (`verifying` → `dryRunVerified` / `submittedPending` / `needsReview`), and smooth reattachment on definite pre-submission failure.
- Redesigned every surface: compact translucent menu bar popover, flagship gym confirmation, two-ticket weekend planner with dynamic fallback phrasing, two-column Ticket Builder with live chromatic preview, Wallet with underline text tabs, and typography-led Settings distinguishing Scheduler status, Prompts paused/enabled, Dry-run/Live mode, and Auth freshness.
- Replaced generic crimson app icon with translucent layered glass tickets and detaching stub, paired with a monochrome notched-ticket menu bar template icon.

## v4.0.0 — Liquid Glass & Digital Tickets
- Introduced native macOS 26+ Liquid Glass controls (`GlassEffectContainer`, `.glassEffect`) with material fallbacks.
- Adopted Swiss International typography (`Helvetica Neue` editorial display + `SF Pro` controls).
- Built notched digital gatepass ticket component with perforated divider, live builder preview, and expandable Wallet history.
- Removed `.defaultAction` from gym confirmation submit button for deliberate confirmation.

## v3.0.0 — Native macOS Menu Bar Application
- Packaged signed local `Gatepass.app` bundle (`LSUIElement`) using SwiftUI + AppKit with custom icon and `SMAppService` Launch at Login.
- Added `gatepass/settings.py` and `gatepass/ipc.py` with JSON IPC flags (`--dashboard-json`, `--sync-json`, `--get-settings-json`, `--save-settings-json`, `--set-paused`, `--submit-home-json`).
- Replaced AppleScript modal dialogs with cohesive native floating windows while preserving AppleScript fallback.
- Added V3 settings and IPC regression tests (`31` total offline tests).

## v2.0.0 — Intelligent Scheduling & Reconciliation
- Refactored V1 script into modular `gatepass/` package (`config`, `models`, `portal`, `scheduler`, `state`, `ui`, `cli`).
- Added Mon–Thu gym scheduling with previous-evening and morning fallback windows, Wednesday weekend planning (with Thu/Fri fallback), conditional Friday gym eligibility, and manual Sat/Sun exclusion.
- Implemented portal-based detection and reconciliation across all 4 pass types (including `Holiday Pass` sub-types), short Friday pass filtering, 60-minute prompt deferral, atomic `0600` state persistence, V1 `history.json` migration, notification throttling, cookie-safe error redaction, and hard dry-run mutation blocking.
- Added standalone native SwiftUI home pass form (`macos/HomePassForm.swift`) and `26` offline unit tests.

## v1.0.0 — Initial Automation Foundation
- Initial Playwright scripts for portal exploration, Microsoft Entra ID login (`auth.json` session persistence), table inspection, overlap checking, and Evening Out Pass form filling.
- Initial `outpass.py` scheduler script with AppleScript confirmation, `history.json` tracking, `fcntl.flock` lock, and dry-run flag.
