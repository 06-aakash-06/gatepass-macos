# Architecture

Gatepass separates presentation from authority: **SwiftUI/AppKit** renders the native macOS departure terminal and ticket interactions, while the **Python backend** remains the single source of truth for authentication, scheduling, portal parsing, overlap detection, validation, and atomic persistence.

## Component Flow

```mermaid
flowchart LR
    LA["macOS LaunchAgent (15m)"] --> CLI["outpass.py / gatepass.cli"]
    MB["Gatepass.app (Menu Bar)"] --> BB["BackendBridge (async Process)"]
    BB -->|"JSON IPC (--dashboard-json, --sync-json, --submit-home-json)"| CLI
    CLI --> LOCK["outpass.lock (fcntl.flock)"]
    CLI --> SCHED["gatepass.scheduler"]
    CLI --> STATE["state.json / settings.json / portal_cache.json"]
    CLI --> PORTAL["gatepass.portal (Headless Playwright)"]
    PORTAL -->|"Read & validated POST"| SSN["SSN Hostel Gatepass Portal"]
    CLI -->|"--dialog gym|weekend|home|feedback|auth-expired"| MB
```

## JSON IPC Contracts

All menu bar reads avoid launching a browser:

| Flag | Purpose | Launches Browser? |
| --- | --- | --- |
| `--dashboard-json` | Returns cached passes, next planned pass, weekend decision, auth freshness, settings, and recent logs. | No |
| `--sync-json` | Performs read-only headless portal sync, reconciles `state.json`, updates `portal_cache.json`, returns fresh snapshot. | Yes (read-only) |
| `--get-settings-json` | Reads validated `settings.json` (initialized from V2 defaults). | No |
| `--save-settings-json <json>` | Validates and atomically writes `settings.json` (`0600`). | No |
| `--set-paused true\|false` | Toggles prompt execution without unloading the LaunchAgent. | No |
| `--submit-home-json <json>` | Validates, checks live overlaps, fills/verifies form; submits only when `--live` is passed. | Yes |

## Scheduling & Reconciliation Rules (Asia/Kolkata IST)

- **Regular gym (Mon–Thu):** Previous evening `20:00–23:59` (including Sunday evening for Monday) or morning fallback `06:00–11:30`. Enforces the portal's ≥ 4h advance notice requirement.
- **Weekend planning (separate key from Thursday gym):** Wednesday evening `20:00–23:59`, fallback Thursday `06:00–23:59` and Friday `06:00–11:30`. Automatically suppressed when an active multi-day pass (`Working Day Pass`, `Weekend Pass`, or `Holiday Pass` spanning into Sunday) exists on the portal. Explicit user `going_home` decisions persist independently of whether a home pass has been created yet; cancelling the pass builder never reverts the saved decision. `ipc.py` exposes `source_display`, `has_active_home_pass`, and `needs_home_pass` so the UI distinguishes travel intent from an active portal pass and uses human-readable wording.
- **Conditional Friday gym:** Prompted only when weekend decision is `staying` and no blocking pass overlaps `15:40–21:29`. Re-opened automatically if a previously submitted or detected home pass is cancelled or rejected.
- **Short Friday passes:** Daytime passes ending Friday (e.g., `08:00–18:00`) do not suppress weekend planning, though they still block overlapping Friday gym hours.
- **Saturday & Sunday gym:** Always manual.
- **Status semantics:** `Cancelled` and `Rejected` do not block; `Pending`, `Approved`, `Completed`, and unknown statuses block conservatively.
- **Deferral:** `Later` or dismissed/timed-out dialogs defer prompting by the configured retry interval (default `60` minutes).

## Request Lifecycle & Detachable Stub State Machine

```mermaid
stateDiagram-v2
    [*] --> Ready: Prompt opened
    Ready --> Verifying: User confirms stub tear
    Verifying --> DryRunVerified: Dry-run check succeeded
    Verifying --> SubmittedPending: Live POST returned success + id
    Verifying --> NeedsReview: Uncertain response / timeout
    Verifying --> Ready: Definite pre-submission failure (stub reattaches)
    SubmittedPending --> Approved: Portal reconciled Approved
    SubmittedPending --> Ready: Portal cancelled / rejected
```

- **Dry-run safeguard:** Playwright intercepts and aborts all non-GET requests (including analytics) when `allow_mutations=False`.
- **Live safety:** Before clicking `Submit Request`, the backend verifies authentication, checks overlaps, obtains explicit user confirmation, re-validates deadlines, reloads and rechecks overlaps, verifies every form input, and atomically writes `submission_pending`.
- **No blind retries:** If the server response does not return HTTP 2xx with a Next.js Flight JSON payload containing `"success": true` and a non-empty `"id"`, state transitions to `needs_review` and blocks automatic retries.

## Concurrency & Locking

Both the menu bar app (`BackendBridge`) and the scheduled `LaunchAgent` execute through `outpass.py`, sharing an exclusive non-blocking `fcntl.flock` on `outpass.lock`. Concurrent runs exit cleanly without duplicate prompts or submissions.

## Authentication Freshness

`auth.json` presence alone never implies a valid session:

- **`Verified`:** Portal session check succeeded within the last 15 minutes with no sync error.
- **`Cached sign-in`:** Previous check succeeded, now older than 15 minutes.
- **`Unverified`:** `auth.json` exists locally, not yet verified against the portal.
- **`Session expired`:** Last check was rejected by the portal.
- **`Sign-in missing`:** `auth.json` does not exist.

## Native Liquid Glass & Compatibility

- Uses `#available(macOS 26.0, *)` `Glass.regular.tint(_:)`, `.interactive()`, and `GlassEffectContainer` placed in `.background` behind ticket typography so text remains crisp and never occluded.
- Floating AppKit windows use `isOpaque = false`, `backgroundColor = .clear`, and a continuous 16pt rounded `NSVisualEffectView` container (`.popover`, `.behindWindow`) so all four outer corners match macOS curvature without square titlebar bleed.
- Installs a standard AppKit main menu (`Application`, `Edit`, `Window`) in both menu bar and standalone `--dialog` modes so `⌘A`, `⌘C`, `⌘V`, `⌘X`, `⌘Z`, `⇧⌘Z`, and responder-chain focus traversal work natively.
- Dry-run verification uses a unified `dry_run` feedback style (`checkmark.shield`, cool sage glass tint) distinct from live `success` submission confirmation.
- Falls back to `.ultraThinMaterial` on macOS 13–15 and respects `Reduce Transparency`, `Reduce Motion`, VoiceOver, and keyboard navigation.
