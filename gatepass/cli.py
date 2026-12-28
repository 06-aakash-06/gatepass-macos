from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from datetime import date, datetime, timedelta
from typing import Any, Optional

from .config import (
    AUTH_NOTIFY_COOLDOWN,
    BASE_DIR,
    ERROR_NOTIFY_COOLDOWN,
    IST,
    LAUNCH_AGENT_LABEL,
    LAUNCH_AGENT_PLIST,
    LOCK_PATH,
)
from .ipc import build_dashboard_snapshot, save_portal_cache
from .models import PassRequest
from .portal import AuthError, NetworkError, PortalClient, PortalParseError, sanitize_error
from .scheduler import (
    evaluate_actions,
    find_overlapping_records,
    get_gym_target_for_now,
    is_friday,
    reconcile_state,
    record_deferral,
    upcoming_friday_for,
)
from .settings import GatepassSettings, load_settings, save_settings
from .state import StateStore, file_lock
from .ui import (
    notify,
    prompt_gym_confirmation,
    prompt_home_pass_form,
    prompt_weekend_planning,
    show_auth_expired_dialog,
    show_feedback_dialog,
)


def _now_ist() -> datetime:
    return datetime.now(IST)


def _iso(dt: datetime) -> str:
    return dt.astimezone(IST).isoformat()


def _parse_date_arg(value: str, now: datetime) -> date:
    if value.lower() in ("today",):
        return now.date()
    if value.lower() in ("current", "upcoming"):
        return upcoming_friday_for(now.date())
    return date.fromisoformat(value)


def _handle_throttled_error(
    store: StateStore,
    state: dict[str, Any],
    key: str,
    cooldown,
    message: str,
    now: datetime,
    *,
    dry_run: bool,
) -> None:
    print(message)
    if store.should_notify(state, key, cooldown, now):
        notify(message)
        if not dry_run:
            store.mark_notified(state, key, now, message)
            store.save(state)
    else:
        print(f"Notification throttled ({key}).")


def _execute_gym_prompt(
    target: date,
    client: PortalClient,
    store: StateStore,
    state: dict[str, Any],
    *,
    dry_run: bool,
    settings: Optional[GatepassSettings] = None,
) -> None:
    cfg = settings or load_settings()
    now = _now_ist()
    request = PassRequest.gym_for_date(
        target,
        departure_time=cfg.dep_time_obj(),
        return_time=cfg.ret_time_obj(),
        place=cfg.gym_place,
        purpose=cfg.gym_purpose,
    )
    errors = request.validate(now)
    if errors:
        print(f"Gym {target} not valid right now: {'; '.join(errors)}")
        return

    decision = prompt_gym_confirmation(target, dry_run=dry_run, settings=cfg, conditional=is_friday(target))
    g_key = target.isoformat()
    gym_state = state.setdefault("gym", {})
    existing = dict(gym_state.get(g_key, {}))

    if decision == "skip":
        if not dry_run:
            gym_state[g_key] = {
                "status": "skipped",
                "explicit_skip": True,
                "timestamp": _iso(now),
                "last_prompt_at": _iso(now),
                "source": "user_dialog",
            }
            store.save(state)
        print(f"Gym {g_key}: skipped.")
        return

    if decision != "submit":
        if not dry_run:
            gym_state[g_key] = record_deferral(
                existing,
                now,
                reason="later_or_timeout",
                defer_minutes=cfg.retry_interval_minutes,
            )
            store.save(state)
        print(f"Gym {g_key}: deferred by {cfg.retry_interval_minutes} minutes.")
        return

    def mark_pending() -> None:
        gym_state[g_key] = {
            "status": "submission_pending",
            "explicit_skip": False,
            "timestamp": _iso(_now_ist()),
            "last_prompt_at": _iso(now),
            "source": "automation",
            "request": request.to_dict(),
        }
        store.save(state)

    outcome = client.submit_request(
        request,
        now_fn=_now_ist,
        before_submit_hook=None if dry_run else mark_pending,
    )
    print(f"Gym {g_key}: {outcome.status} — {outcome.message}")

    if dry_run:
        show_feedback_dialog(
            "Dry run verified",
            f"Gym outpass for {g_key} was filled and verified on the portal. No request was submitted.",
            kind="dry_run",
        )
        return

    if outcome.status == "submitted":
        gym_state[g_key] = {
            "status": "submitted",
            "explicit_skip": False,
            "request_id": outcome.request_id,
            "portal_confirmed": outcome.reconciled,
            "timestamp": _iso(_now_ist()),
            "last_prompt_at": _iso(now),
            "source": "automation",
            "request": request.to_dict(),
        }
        store.save(state)
        suffix = " (confirmed on dashboard)" if outcome.reconciled else " (awaiting dashboard sync)"
        notify(f"Gym outpass created for {g_key}{suffix}.")
        show_feedback_dialog("Outpass submitted", f"Gym outpass created for {g_key}{suffix}.", kind="success")
    elif outcome.status == "needs_review":
        gym_state[g_key] = {
            "status": "needs_review",
            "explicit_skip": False,
            "timestamp": _iso(_now_ist()),
            "last_prompt_at": _iso(now),
            "source": "automation",
            "error": outcome.message,
            "request": request.to_dict(),
        }
        store.save(state)
        notify(f"Gym submission for {g_key} needs manual review on portal.")
        show_feedback_dialog("Manual review needed", outcome.message, kind="warning")
    else:
        if outcome.message:
            notify(f"Gym {g_key} aborted: {outcome.message}")
            show_feedback_dialog("Not submitted", outcome.message, kind="error")


def _execute_home_form(
    friday: date,
    client: Optional[PortalClient],
    store: StateStore,
    state: dict[str, Any],
    *,
    dry_run: bool,
    from_weekend_flow: bool = False,
) -> bool:
    """Open native home pass form and handle validation, overlap check, and optional submission.
    Returns True if handled (submitted or dry-run verified), False if cancelled.
    """
    cfg = load_settings()
    req = prompt_home_pass_form(friday, dry_run=dry_run, settings=cfg)
    now = _now_ist()
    if req is None:
        print("Home pass form cancelled.")
        if from_weekend_flow and not dry_run:
            fri_key = friday.isoformat()
            w_state = state.setdefault("weekend", {})
            existing = dict(w_state.get(fri_key, {}))
            if existing.get("decision") == "going_home":
                # Preserve the saved Going Home decision even when the builder is cancelled.
                existing["apply_later"] = True
                existing["home_pass_reminder_after"] = _iso(
                    now + timedelta(minutes=cfg.retry_interval_minutes)
                )
                existing["last_action"] = "home_form_cancelled"
                existing["timestamp"] = _iso(now)
                w_state[fri_key] = existing
            else:
                w_state[fri_key] = record_deferral(
                    existing,
                    now,
                    reason="home_form_cancelled",
                    defer_minutes=cfg.retry_interval_minutes,
                )
            store.save(state)
        return False

    errors = req.validate(now)
    if errors:
        msg = "Validation failed: " + "; ".join(errors)
        print(msg)
        notify(msg)
        return False

    def _run_with_client(active_client: PortalClient) -> bool:
        records = active_client.get_records(reload_first=True)
        overlaps = find_overlapping_records(records, req.departure_dt, req.return_dt, blocking_only=True)
        if overlaps:
            msg = (
                f"Home pass overlaps existing {overlaps[0].pass_type} "
                f"({overlaps[0].status}). Nothing submitted."
            )
            print(msg)
            notify(msg)
            return False

        fri_key = upcoming_friday_for(req.departure_date).isoformat()
        w_state = state.setdefault("weekend", {})

        def mark_pending() -> None:
            w_state[fri_key] = {
                "decision": "going_home",
                "status": "submission_pending",
                "source": "home_pass_submitted",
                "timestamp": _iso(_now_ist()),
                "last_prompt_at": _iso(now),
                "request": req.to_dict(),
            }
            store.save(state)

        outcome = active_client.submit_request(
            req,
            now_fn=_now_ist,
            before_submit_hook=None if dry_run else mark_pending,
        )
        print(f"Home pass: {outcome.status} — {outcome.message}")

        if dry_run:
            notify("DRY RUN: Home pass form validated and verified on portal (not submitted).")
            return True

        if outcome.status == "submitted":
            w_state[fri_key] = {
                "decision": "going_home",
                "status": "submitted",
                "source": "home_pass_submitted",
                "request_id": outcome.request_id,
                "portal_confirmed": outcome.reconciled,
                "portal_home_detected": outcome.reconciled,
                "timestamp": _iso(_now_ist()),
                "last_prompt_at": _iso(now),
                "request": req.to_dict(),
            }
            store.save(state)
            notify(f"Home pass created ({req.pass_type}).")
            return True
        elif outcome.status == "needs_review":
            w_state[fri_key] = {
                "decision": "going_home",
                "status": "needs_review",
                "source": "home_pass_submitted",
                "timestamp": _iso(_now_ist()),
                "last_prompt_at": _iso(now),
                "error": outcome.message,
                "request": req.to_dict(),
            }
            store.save(state)
            notify("Home pass submission needs manual review on portal.")
            return True
        else:
            notify(f"Home pass aborted: {outcome.message}")
            return False

    if client is not None:
        return _run_with_client(client)

    with PortalClient(allow_mutations=not dry_run) as new_client:
        return _run_with_client(new_client)


def _execute_weekend_flow(
    friday: date,
    client: PortalClient,
    store: StateStore,
    state: dict[str, Any],
    *,
    dry_run: bool,
) -> Optional[str]:
    """Prompt user for weekend plan. Returns 'going_home', 'staying', or 'later'."""
    now = _now_ist()
    fri_key = friday.isoformat()
    choice = prompt_weekend_planning(friday, dry_run=dry_run)
    w_state = state.setdefault("weekend", {})
    existing = dict(w_state.get(fri_key, {}))

    if choice == "staying":
        if not dry_run:
            w_state[fri_key] = {
                "decision": "staying",
                "status": "decided",
                "source": "user_dialog",
                "timestamp": _iso(now),
                "last_prompt_at": _iso(now),
            }
            store.save(state)
        print(f"Weekend {fri_key}: Staying in Hostel.")
        return "staying"

    if choice in ("going_home", "going_home_build", "going_home_later"):
        if not dry_run:
            saved = {
                "decision": "going_home",
                "status": "decided",
                "source": "user_dialog",
                "timestamp": _iso(now),
                "last_prompt_at": _iso(now),
            }
            if choice == "going_home_later":
                saved["apply_later"] = True
                saved["last_action"] = "apply_later"
            w_state[fri_key] = saved
            store.save(state)
        if choice == "going_home_later":
            print(f"Weekend {fri_key}: Going Home saved (apply later).")
            return "going_home"
        print(f"Weekend {fri_key}: Going Home saved — opening native form.")
        _execute_home_form(
            friday,
            client,
            store,
            state,
            dry_run=dry_run,
            from_weekend_flow=True,
        )
        return "going_home"

    if not dry_run:
        cfg = load_settings()
        w_state[fri_key] = record_deferral(
            existing,
            now,
            reason="later_or_timeout",
            defer_minutes=cfg.retry_interval_minutes,
        )
        store.save(state)
    print(f"Weekend {fri_key}: deferred by 60 minutes.")
    return "later"


def run_scheduled(dry_run: bool) -> int:
    store = StateStore()
    state = store.load()
    settings = load_settings()
    now = _now_ist()

    print(f"[{now.strftime('%Y-%m-%d %H:%M:%S IST')}] Mode: {'DRY RUN' if dry_run else 'LIVE'}")

    if settings.automation_paused:
        print("Automation is paused in settings. Skipping scheduled check.")
        return 0

    # Quick pre-check: if outside all scheduling windows, exit cleanly without opening browser!
    from .scheduler import get_weekend_planning_friday

    gym_target_now = get_gym_target_for_now(now)
    if gym_target_now is not None and gym_target_now.weekday() not in set(settings.gym_days) and gym_target_now.weekday() != 4:
        gym_target_now = None
    if gym_target_now is None and get_weekend_planning_friday(now) is None:
        print("Outside scheduling window.")
        return 0

    try:
        with PortalClient(allow_mutations=not dry_run) as client:
            # Clear stale error/auth notification throttles once we connect cleanly
            if not dry_run and (
                "auth_expired" in state.get("notifications", {})
                or "network_error" in state.get("notifications", {})
                or "portal_error" in state.get("notifications", {})
            ):
                store.clear_notification(state, "auth_expired")
                store.clear_notification(state, "network_error")
                store.clear_notification(state, "portal_error")
                store.save(state)

            records = client.get_records()
            print(f"Records checked: {len(records)}")
            save_portal_cache(records, authenticated=True, now=now)

            changes = reconcile_state(state, records, now)
            for note in changes:
                print(f"Reconcile: {note}")
            if changes and not dry_run:
                store.save(state)

            actions = evaluate_actions(now, state, records)
            handled_friday_gym = False

            for action in actions:
                if action.kind == "none":
                    print(f"No action: {action.reason}")
                elif action.kind == "weekend_plan" and action.friday_date:
                    print(f"Action: weekend_plan for {action.friday_date} ({action.reason})")
                    result = _execute_weekend_flow(action.friday_date, client, store, state, dry_run=dry_run)
                    # If user just chose "staying" and today is Thursday evening or Friday morning,
                    # re-evaluate immediately so Friday gym is offered without waiting 15 minutes.
                    if result == "staying":
                        gym_target = get_gym_target_for_now(_now_ist())
                        if gym_target and is_friday(gym_target) and gym_target == action.friday_date:
                            post_state = state
                            if dry_run:
                                # Simulate staying in-memory for dry-run preview
                                post_state = json.loads(json.dumps(state))
                                post_state.setdefault("weekend", {})[gym_target.isoformat()] = {
                                    "decision": "staying"
                                }
                            follow_up = evaluate_actions(_now_ist(), post_state, records)
                            for fa in follow_up:
                                if fa.kind == "gym_prompt" and fa.target_date == gym_target:
                                    _execute_gym_prompt(
                                        gym_target, client, store, state, dry_run=dry_run, settings=settings
                                    )
                                    handled_friday_gym = True
                elif action.kind == "gym_prompt" and action.target_date:
                    if handled_friday_gym and is_friday(action.target_date):
                        continue
                    if action.target_date.weekday() not in set(settings.gym_days) and not is_friday(action.target_date):
                        print(f"Gym {action.target_date} skipped: day disabled in settings.")
                        continue
                    print(f"Action: gym_prompt for {action.target_date} ({action.reason})")
                    _execute_gym_prompt(
                        action.target_date, client, store, state, dry_run=dry_run, settings=settings
                    )

        return 0

    except AuthError as exc:
        save_portal_cache([], authenticated=False, last_error=str(exc), now=now)
        if store.should_notify(state, "auth_expired", AUTH_NOTIFY_COOLDOWN, now):
            choice = show_auth_expired_dialog(str(exc))
            if not dry_run:
                store.mark_notified(state, "auth_expired", now, str(exc))
                store.save(state)
            if choice == "login":
                subprocess.call([sys.executable, str(BASE_DIR / "login.py")])
        else:
            print(f"Auth notification throttled: {exc}")
        return 1
    except NetworkError as exc:
        _handle_throttled_error(
            store, state, "network_error", ERROR_NOTIFY_COOLDOWN, str(exc), now, dry_run=dry_run
        )
        return 1
    except PortalParseError as exc:
        _handle_throttled_error(
            store,
            state,
            "portal_error",
            ERROR_NOTIFY_COOLDOWN,
            f"Portal parse error (failing safely): {exc}",
            now,
            dry_run=dry_run,
        )
        return 1


def cmd_status() -> int:
    store = StateStore()
    state = store.load()
    print(json.dumps(state, indent=2, sort_keys=True))
    return 0


def cmd_reconcile() -> int:
    store = StateStore()
    state = store.load()
    now = _now_ist()
    with PortalClient(allow_mutations=False) as client:
        records = client.get_records()
        save_portal_cache(records, authenticated=True, now=now)
        print(f"Records checked: {len(records)}")
        changes = reconcile_state(state, records, now)
        if changes:
            for note in changes:
                print(f"Reconcile: {note}")
            store.save(state)
        else:
            print("No reconciliation changes.")
        # Also report current planned actions without prompting
        actions = evaluate_actions(now, state, records)
        for act in actions:
            print(f"Planned: {act.kind} — {act.reason}")
    return 0


def cmd_dashboard_json() -> int:
    snapshot = build_dashboard_snapshot()
    print(json.dumps(snapshot, indent=2))
    return 0


def cmd_sync_json() -> int:
    store = StateStore()
    state = store.load()
    now = _now_ist()
    try:
        with PortalClient(allow_mutations=False) as client:
            records = client.get_records()
            save_portal_cache(records, authenticated=True, now=now)
            changes = reconcile_state(state, records, now)
            if changes:
                store.save(state)
        snapshot = build_dashboard_snapshot(store=store, now=now)
        snapshot["sync_changes"] = changes
        print(json.dumps(snapshot))
        return 0
    except AuthError as exc:
        save_portal_cache([], authenticated=False, last_error=str(exc), now=now)
        print(json.dumps({"error": str(exc), "error_type": "auth"}))
        return 1
    except (NetworkError, PortalParseError) as exc:
        print(json.dumps({"error": sanitize_error(exc), "error_type": "network_or_parse"}))
        return 1


def cmd_get_settings_json() -> int:
    print(json.dumps(load_settings().to_dict(), indent=2))
    return 0


def cmd_save_settings_json(raw_json: str) -> int:
    try:
        data = json.loads(raw_json)
        if not isinstance(data, dict):
            raise ValueError("Settings payload must be a JSON object.")
        settings = GatepassSettings.from_dict(data)
        save_settings(settings)
        print(json.dumps({"ok": True, "settings": settings.to_dict()}))
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1


def cmd_set_paused(value: str) -> int:
    paused = value.lower() in ("true", "1", "yes", "pause", "paused")
    settings = load_settings()
    settings.automation_paused = paused
    save_settings(settings)
    print(json.dumps({"ok": True, "automation_paused": paused}))
    return 0


def cmd_submit_home_json(raw_json: str, *, dry_run: bool) -> int:
    from datetime import time as dt_time

    try:
        data = json.loads(raw_json)
        req = PassRequest(
            pass_type=str(data["passType"]),
            holiday_subtype=data.get("holidaySubtype") or None,
            departure_date=date.fromisoformat(data["departureDate"]),
            departure_time=dt_time.fromisoformat(data["departureTime"]),
            return_date=date.fromisoformat(data["returnDate"]),
            return_time=dt_time.fromisoformat(data["returnTime"]),
            place=str(data["place"]),
            purpose=str(data["purpose"]),
        )
    except Exception as exc:
        print(json.dumps({"status": "aborted", "message": f"Invalid request data: {exc}"}))
        return 1

    now = _now_ist()
    errors = req.validate(now)
    if errors:
        print(json.dumps({"status": "aborted", "message": "; ".join(errors)}))
        return 1

    store = StateStore()
    state = store.load()
    fri_key = upcoming_friday_for(req.departure_date).isoformat()
    w_state = state.setdefault("weekend", {})

    def mark_pending() -> None:
        w_state[fri_key] = {
            "decision": "going_home",
            "status": "submission_pending",
            "source": "home_pass_submitted",
            "timestamp": _iso(_now_ist()),
            "request": req.to_dict(),
        }
        store.save(state)

    try:
        with PortalClient(allow_mutations=not dry_run) as client:
            records = client.get_records()
            save_portal_cache(records, authenticated=True, now=now)
            overlaps = find_overlapping_records(records, req.departure_dt, req.return_dt, blocking_only=True)
            if overlaps:
                print(
                    json.dumps(
                        {
                            "status": "aborted",
                            "message": f"Overlaps existing {overlaps[0].pass_type} ({overlaps[0].status}).",
                        }
                    )
                )
                return 1
            outcome = client.submit_request(
                req,
                now_fn=_now_ist,
                before_submit_hook=None if dry_run else mark_pending,
            )
    except AuthError as exc:
        save_portal_cache([], authenticated=False, last_error=str(exc), now=now)
        print(json.dumps({"status": "auth_error", "message": str(exc)}))
        return 1
    except (NetworkError, PortalParseError) as exc:
        print(json.dumps({"status": "error", "message": sanitize_error(exc)}))
        return 1

    if not dry_run and outcome.status == "submitted":
        w_state[fri_key] = {
            "decision": "going_home",
            "status": "submitted",
            "source": "home_pass_submitted",
            "request_id": outcome.request_id,
            "portal_confirmed": outcome.reconciled,
            "portal_home_detected": outcome.reconciled,
            "timestamp": _iso(_now_ist()),
            "request": req.to_dict(),
        }
        store.save(state)
    elif not dry_run and outcome.status == "needs_review":
        w_state[fri_key] = {
            "decision": "going_home",
            "status": "needs_review",
            "source": "home_pass_submitted",
            "timestamp": _iso(_now_ist()),
            "error": outcome.message,
            "request": req.to_dict(),
        }
        store.save(state)

    print(
        json.dumps(
            {
                "status": outcome.status,
                "request_id": outcome.request_id,
                "reconciled": outcome.reconciled,
                "message": outcome.message,
            }
        )
    )
    return 0 if outcome.status in ("dry_run", "submitted") else 1


def cmd_reset_gym(date_str: str) -> int:
    target = _parse_date_arg(date_str, _now_ist())
    store = StateStore()
    state = store.load()
    removed = state.get("gym", {}).pop(target.isoformat(), None)
    store.save(state)
    if removed:
        print(f"Reset gym state for {target.isoformat()} (was: {removed.get('status')}).")
    else:
        print(f"No gym entry found for {target.isoformat()}.")
    return 0


def cmd_set_weekend(date_str: str, decision: str) -> int:
    ref = _parse_date_arg(date_str, _now_ist())
    friday = ref if ref.weekday() == 4 else upcoming_friday_for(ref)
    store = StateStore()
    state = store.load()
    w_state = state.setdefault("weekend", {})
    now = _now_ist()
    if decision == "unknown":
        w_state.pop(friday.isoformat(), None)
        print(f"Cleared weekend decision for {friday.isoformat()}.")
    else:
        w_state[friday.isoformat()] = {
            "decision": decision,
            "status": "decided",
            "source": "manual_cli",
            "timestamp": _iso(now),
        }
        print(f"Set weekend {friday.isoformat()} -> {decision}.")
    store.save(state)
    return 0


def cmd_scheduler(action: str) -> int:
    uid = str(os.getuid())
    if action == "status":
        res = subprocess.run(["launchctl", "list"], capture_output=True, text=True, check=False)
        matches = [ln for ln in res.stdout.splitlines() if LAUNCH_AGENT_LABEL in ln]
        print("\n".join(matches) if matches else f"{LAUNCH_AGENT_LABEL} is not loaded.")
        return 0
    if action == "stop":
        res = subprocess.run(
            ["launchctl", "bootout", f"gui/{uid}", str(LAUNCH_AGENT_PLIST)],
            capture_output=True,
            text=True,
            check=False,
        )
        print(res.stdout.strip() or res.stderr.strip() or "Stopped.")
        return 0
    if action == "start":
        res = subprocess.run(
            ["launchctl", "bootstrap", f"gui/{uid}", str(LAUNCH_AGENT_PLIST)],
            capture_output=True,
            text=True,
            check=False,
        )
        print(res.stdout.strip() or res.stderr.strip() or "Started.")
        return res.returncode
    return 1


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="SSN Hostel Gatepass Automation V2")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true", help="Run in safe dry-run mode (default).")
    mode.add_argument("--live", action="store_true", help="Allow live submission after explicit confirmation.")

    action = parser.add_mutually_exclusive_group()
    action.add_argument("--status", action="store_true", help="Print current persistent state.")
    action.add_argument("--reconcile", action="store_true", help="Reconcile local state against portal.")
    action.add_argument("--weekend-dialog", action="store_true", help="Test weekend planning dialog.")
    action.add_argument("--home-form", action="store_true", help="Open native macOS custom home pass form.")
    action.add_argument(
        "--test-gym",
        nargs="?",
        const="upcoming",
        metavar="YYYY-MM-DD",
        help="Test gym confirmation dialog and dry-run form verification.",
    )
    action.add_argument("--reset-gym", metavar="YYYY-MM-DD", help="Reset a gym decision (including explicit skip).")
    action.add_argument(
        "--set-weekend",
        nargs=2,
        metavar=("DATE|current", "staying|going_home|unknown"),
        help="Override weekend decision for the specified week.",
    )
    action.add_argument("--login", action="store_true", help="Run login.py to renew authentication.")
    action.add_argument("--scheduler-status", action="store_true", help="Check LaunchAgent status.")
    action.add_argument("--scheduler-start", action="store_true", help="Load/start LaunchAgent.")
    action.add_argument("--scheduler-stop", action="store_true", help="Unload/stop LaunchAgent.")
    action.add_argument("--dashboard-json", action="store_true", help="Emit cached dashboard state as JSON.")
    action.add_argument("--sync-json", action="store_true", help="Sync portal headlessly and emit JSON snapshot.")
    action.add_argument("--get-settings-json", action="store_true", help="Emit settings.json as JSON.")
    action.add_argument("--save-settings-json", metavar="JSON", help="Validate and save settings.json.")
    action.add_argument("--set-paused", metavar="true|false", help="Pause or resume automation.")
    action.add_argument("--submit-home-json", metavar="JSON", help="Validate/verify (or submit if --live) home pass JSON.")
    return parser


def main(argv: Optional[list[str]] = None) -> int:
    os.umask(0o077)
    parser = build_parser()
    args = parser.parse_args(argv)
    dry_run = not args.live

    if args.status:
        return cmd_status()
    if args.dashboard_json:
        return cmd_dashboard_json()
    if args.get_settings_json:
        return cmd_get_settings_json()
    if args.save_settings_json is not None:
        return cmd_save_settings_json(args.save_settings_json)
    if args.set_paused is not None:
        return cmd_set_paused(args.set_paused)
    if args.reset_gym:
        return cmd_reset_gym(args.reset_gym)
    if args.set_weekend:
        date_arg, decision = args.set_weekend
        if decision not in ("staying", "going_home", "unknown"):
            parser.error("Decision must be one of: staying, going_home, unknown")
        return cmd_set_weekend(date_arg, decision)
    if args.login:
        return subprocess.call([sys.executable, str(BASE_DIR / "login.py")])
    if args.scheduler_status:
        return cmd_scheduler("status")
    if args.scheduler_start:
        return cmd_scheduler("start")
    if args.scheduler_stop:
        return cmd_scheduler("stop")

    # Lock all portal/dialog operations against concurrent execution
    with file_lock(LOCK_PATH) as acquired:
        if not acquired:
            if args.sync_json or args.submit_home_json:
                print(json.dumps({"error": "Another Gatepass operation is currently running.", "error_type": "busy"}))
            else:
                print("Another instance is already running.")
            return 0

        try:
            if args.sync_json:
                return cmd_sync_json()
            if args.submit_home_json is not None:
                return cmd_submit_home_json(args.submit_home_json, dry_run=dry_run)
            if args.reconcile:
                return cmd_reconcile()

            if args.weekend_dialog:
                friday = upcoming_friday_for(_now_ist().date())
                choice = prompt_weekend_planning(friday, dry_run=dry_run)
                print(f"Weekend dialog returned: {choice}")
                store = StateStore()
                state = store.load()
                fri_key = friday.isoformat()
                now = _now_ist()
                if choice in ("going_home", "going_home_build", "going_home_later"):
                    if not dry_run:
                        entry = {
                            "decision": "going_home",
                            "status": "decided",
                            "source": "user_dialog",
                            "timestamp": _iso(now),
                            "last_prompt_at": _iso(now),
                        }
                        if choice == "going_home_later":
                            entry["apply_later"] = True
                        state.setdefault("weekend", {})[fri_key] = entry
                        store.save(state)
                    if choice in ("going_home", "going_home_build"):
                        _execute_home_form(
                            friday,
                            None,
                            store,
                            state,
                            dry_run=dry_run,
                            from_weekend_flow=True,
                        )
                elif choice == "staying" and not dry_run:
                    state.setdefault("weekend", {})[fri_key] = {
                        "decision": "staying",
                        "status": "decided",
                        "source": "user_dialog",
                        "timestamp": _iso(now),
                        "last_prompt_at": _iso(now),
                    }
                    store.save(state)
                return 0

            if args.home_form:
                friday = upcoming_friday_for(_now_ist().date())
                store = StateStore()
                state = store.load()
                # In dry-run with --home-form, still open the native form and validate/check portal if authenticated
                _execute_home_form(friday, None, store, state, dry_run=dry_run)
                return 0

            if args.test_gym is not None:
                now = _now_ist()
                if args.test_gym == "upcoming":
                    target = get_gym_target_for_now(now) or now.date()
                else:
                    target = date.fromisoformat(args.test_gym)
                store = StateStore()
                state = store.load()
                with PortalClient(allow_mutations=not dry_run) as client:
                    records = client.get_records()
                    print(f"Records checked: {len(records)}")
                    _execute_gym_prompt(target, client, store, state, dry_run=dry_run)
                return 0

            return run_scheduled(dry_run=dry_run)

        except Exception as exc:
            msg = sanitize_error(exc)
            print(f"Error: {msg}", file=sys.stderr)
            notify("Gatepass error. Check gatepass.log.")
            return 1


if __name__ == "__main__":
    raise SystemExit(main())
