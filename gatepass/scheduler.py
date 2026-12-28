from __future__ import annotations

from dataclasses import dataclass
from datetime import date, datetime, time, timedelta
from typing import Any, Optional

from .config import (
    DEFER_DURATION,
    EVENING_PASS_MIN_ADVANCE,
    EVENING_WINDOW_START,
    GYM_DEP_TIME,
    GYM_RET_TIME,
    HOME_TRIP_BASE_TYPES,
    INACTIVE_HOME_TRIP_STATUSES,
    IST,
    MORNING_WINDOW_END,
    MORNING_WINDOW_START,
    NON_BLOCKING_STATUSES,
)
from .models import PortalRecord
from .state import parse_iso


def ensure_ist(dt: datetime) -> datetime:
    if dt.tzinfo is None:
        return dt.replace(tzinfo=IST)
    return dt.astimezone(IST)


def _iso(dt: datetime) -> str:
    return ensure_ist(dt).isoformat()


def intervals_overlap(
    start_a: datetime,
    end_a: datetime,
    start_b: datetime,
    end_b: datetime,
) -> bool:
    return ensure_ist(start_a) < ensure_ist(end_b) and ensure_ist(end_a) > ensure_ist(start_b)


def is_blocking_status(status: str) -> bool:
    """Cancelled and rejected do not block. Pending, approved, completed, and unknown DO block."""
    return status.strip().lower() not in NON_BLOCKING_STATUSES


def is_active_home_trip_status(status: str) -> bool:
    """Home trip suppression ignores cancelled, rejected, and completed passes."""
    return status.strip().lower() not in INACTIVE_HOME_TRIP_STATUSES


def find_overlapping_records(
    records: list[PortalRecord],
    start: datetime,
    end: datetime,
    *,
    blocking_only: bool = True,
) -> list[PortalRecord]:
    matches: list[PortalRecord] = []
    for rec in records:
        if blocking_only and not is_blocking_status(rec.status):
            continue
        if intervals_overlap(rec.departure, rec.return_dt, start, end):
            matches.append(rec)
    return matches


def gym_window_for_date(target: date) -> tuple[datetime, datetime]:
    return (
        datetime.combine(target, GYM_DEP_TIME, tzinfo=IST),
        datetime.combine(target, GYM_RET_TIME, tzinfo=IST),
    )


def gym_advance_valid(target: date, now: datetime) -> bool:
    now_ist = ensure_ist(now)
    dep = datetime.combine(target, GYM_DEP_TIME, tzinfo=IST)
    return (dep - now_ist) >= EVENING_PASS_MIN_ADVANCE


def in_evening_window(now: datetime) -> bool:
    return ensure_ist(now).time() >= EVENING_WINDOW_START


def in_morning_window(now: datetime) -> bool:
    t = ensure_ist(now).time()
    return MORNING_WINDOW_START <= t < MORNING_WINDOW_END


def is_regular_gym_day(target: date) -> bool:
    """Monday (0) through Thursday (3)."""
    return target.weekday() in (0, 1, 2, 3)


def is_friday(target: date) -> bool:
    return target.weekday() == 4


def is_weekend(target: date) -> bool:
    return target.weekday() in (5, 6)


def upcoming_friday_for(ref_date: date) -> date:
    """Return the Friday associated with ref_date's week (Mon-Fri -> that Fri; Sat-Sun -> next Fri)."""
    wd = ref_date.weekday()
    if wd <= 4:
        return ref_date + timedelta(days=(4 - wd))
    return ref_date + timedelta(days=(11 - wd))


def find_active_home_trip(
    records: list[PortalRecord],
    friday: date,
) -> Optional[PortalRecord]:
    """Identify an active multi-day pass representing a home trip for the weekend starting `friday`.

    Rules:
    - Must be Working Day Pass, Weekend Pass, or Holiday Pass (NOT Evening Out Pass).
    - Must be active (not cancelled, rejected, or completed; unknown statuses treated conservatively as active).
    - Must overlap the weekend and extend into Sunday (so short Friday daytime passes are NOT misclassified
      as home trips).
    """
    sunday_start = datetime.combine(friday + timedelta(days=2), time(0, 0), tzinfo=IST)
    saturday_end = datetime.combine(friday + timedelta(days=1), time(23, 59, 59), tzinfo=IST)
    weekend_window_start = datetime.combine(friday, time(0, 0), tzinfo=IST)
    monday_end = datetime.combine(friday + timedelta(days=3), time(23, 59, 59), tzinfo=IST)

    for rec in records:
        if rec.base_type_lower not in HOME_TRIP_BASE_TYPES:
            continue
        if not is_active_home_trip_status(rec.status):
            continue
        if not intervals_overlap(rec.departure, rec.return_dt, weekend_window_start, monday_end):
            continue
        dep = ensure_ist(rec.departure)
        ret = ensure_ist(rec.return_dt)
        # Must depart by end of Saturday and return on or after Sunday 00:00.
        if dep <= saturday_end and ret >= sunday_start:
            return rec
    return None


def get_gym_target_for_now(now: datetime) -> Optional[date]:
    """Determine which weekday (Mon-Fri) gym pass is eligible right now based purely on time window."""
    now_ist = ensure_ist(now)
    if in_evening_window(now_ist):
        target = now_ist.date() + timedelta(days=1)
    elif in_morning_window(now_ist):
        target = now_ist.date()
    else:
        return None

    if is_weekend(target):
        return None
    if not gym_advance_valid(target, now_ist):
        return None
    return target


def get_weekend_planning_friday(now: datetime) -> Optional[date]:
    """Return the Friday date if now falls in the weekend planning window:
    - Wednesday evening (20:00-23:59)
    - Thursday fallback (06:00-23:59)
    - Friday morning fallback (06:00-11:30, before Friday gym decision)
    """
    now_ist = ensure_ist(now)
    wd = now_ist.weekday()
    t = now_ist.time()

    if wd == 2 and t >= EVENING_WINDOW_START:  # Wednesday evening
        return now_ist.date() + timedelta(days=2)
    if wd == 3 and t >= MORNING_WINDOW_START:  # Thursday fallback (morning through night)
        return now_ist.date() + timedelta(days=1)
    if wd == 4 and MORNING_WINDOW_START <= t < MORNING_WINDOW_END:  # Friday morning fallback
        return now_ist.date()
    return None


def is_deferred(entry: Optional[dict[str, Any]], now: datetime) -> bool:
    if not entry:
        return False
    defer_until = parse_iso(entry.get("defer_until"))
    if defer_until is None:
        return False
    return ensure_ist(now) < defer_until


def record_deferral(
    entry: dict[str, Any],
    now: datetime,
    reason: str = "later",
    defer_minutes: Optional[int] = None,
) -> dict[str, Any]:
    now_ist = ensure_ist(now)
    updated = dict(entry)
    updated["status"] = "deferred"
    duration = timedelta(minutes=defer_minutes) if defer_minutes is not None else DEFER_DURATION
    updated["defer_until"] = _iso(now_ist + duration)
    updated["last_prompt_at"] = _iso(now_ist)
    updated["last_action"] = reason
    updated["timestamp"] = _iso(now_ist)
    return updated


def reconcile_state(
    state: dict[str, Any],
    records: list[PortalRecord],
    now: datetime,
) -> list[str]:
    """Reconcile local gym and weekend state against authoritative portal records.

    Returns human-readable descriptions of any reconciliation changes.
    """
    now_ist = ensure_ist(now)
    notes: list[str] = []

    # 1. Reconcile gym entries
    gym_state = state.setdefault("gym", {})
    for date_key, entry in list(gym_state.items()):
        if not isinstance(entry, dict):
            continue
        try:
            target = date.fromisoformat(date_key)
        except ValueError:
            continue

        # Never override explicit user skip decisions
        if entry.get("explicit_skip") or entry.get("status") == "skipped":
            continue

        start, end = gym_window_for_date(target)
        blocking = find_overlapping_records(records, start, end, blocking_only=True)
        all_overlaps = find_overlapping_records(records, start, end, blocking_only=False)
        status = entry.get("status")

        if status in ("submitted", "submission_pending"):
            if blocking:
                if not entry.get("portal_confirmed"):
                    entry["portal_confirmed"] = True
                    entry["portal_status"] = blocking[0].status
                    entry["last_reconciled_at"] = _iso(now_ist)
                    notes.append(f"Gym {date_key}: confirmed active on portal ({blocking[0].status}).")
            else:
                # Portal no longer has an active overlapping pass (e.g., cancelled/rejected).
                # Re-open eligibility for future/upcoming targets so prompts are not permanently suppressed.
                entry["status"] = "reopened"
                entry["portal_confirmed"] = False
                entry["previous_status"] = status
                entry["reopened_reason"] = (
                    f"portal_{all_overlaps[0].status_lower}" if all_overlaps else "not_found_active_on_portal"
                )
                entry["last_reconciled_at"] = _iso(now_ist)
                entry.pop("defer_until", None)
                notes.append(f"Gym {date_key}: reopened ({entry['reopened_reason']}).")

        elif status == "needs_review":
            # Only auto-resolve needs_review if the portal clearly shows an active or cancelled/rejected match.
            if blocking:
                entry["status"] = "submitted"
                entry["portal_confirmed"] = True
                entry["portal_status"] = blocking[0].status
                entry["last_reconciled_at"] = _iso(now_ist)
                notes.append(f"Gym {date_key}: needs_review resolved — active pass found ({blocking[0].status}).")
            elif all_overlaps and all(not is_blocking_status(r.status) for r in all_overlaps):
                entry["status"] = "reopened"
                entry["portal_confirmed"] = False
                entry["reopened_reason"] = f"portal_{all_overlaps[0].status_lower}"
                entry["last_reconciled_at"] = _iso(now_ist)
                notes.append(f"Gym {date_key}: needs_review resolved — matching pass is {all_overlaps[0].status}.")

    # 2. Reconcile weekend decisions
    weekend_state = state.setdefault("weekend", {})
    for fri_key, entry in list(weekend_state.items()):
        if not isinstance(entry, dict):
            continue
        try:
            friday = date.fromisoformat(fri_key)
        except ValueError:
            continue

        active_home = find_active_home_trip(records, friday)
        decision = entry.get("decision")
        source = entry.get("source")

        if active_home is not None:
            # Recognize portal home trip, without locking permanently if later cancelled.
            if decision != "going_home" or not entry.get("portal_home_detected"):
                prev_decision = decision
                entry["decision"] = "going_home"
                if prev_decision and prev_decision != "going_home":
                    entry["previous_decision"] = prev_decision
                entry["source"] = source if source == "home_pass_submitted" else "portal_detected"
                entry["portal_home_detected"] = True
                entry["portal_home_type"] = active_home.pass_type
                entry["portal_home_status"] = active_home.status
                entry["portal_home_departure"] = _iso(active_home.departure)
                entry["portal_home_return"] = _iso(active_home.return_dt)
                entry["last_reconciled_at"] = _iso(now_ist)
                entry.pop("defer_until", None)
                notes.append(
                    f"Weekend {fri_key}: detected active {active_home.pass_type} ({active_home.status})."
                )
        else:
            # No active home pass found on portal.
            # If the going_home decision came from a portal pass or a submitted home pass,
            # clear it so Friday gym and weekend planning are re-evaluated!
            if entry.get("portal_home_detected") or source in ("portal_detected", "home_pass_submitted"):
                entry["decision"] = "unknown"
                entry["previous_decision"] = "going_home"
                entry["portal_home_detected"] = False
                entry["reopened_reason"] = "home_pass_no_longer_active"
                entry["source"] = "reconciled"
                entry["last_reconciled_at"] = _iso(now_ist)
                entry.pop("defer_until", None)
                notes.append(
                    f"Weekend {fri_key}: previous home pass no longer active; re-evaluating weekend & Friday gym."
                )

    return notes


@dataclass
class PlannedAction:
    kind: str  # "none" | "weekend_plan" | "gym_prompt"
    reason: str
    target_date: Optional[date] = None
    friday_date: Optional[date] = None
    conflicts: tuple[PortalRecord, ...] = ()
    detected_home_trip: Optional[PortalRecord] = None


def evaluate_actions(
    now: datetime,
    state: dict[str, Any],
    records: list[PortalRecord],
) -> list[PlannedAction]:
    """Return ordered list of actions to take right now given IST time, reconciled state, and portal records.

    On Wednesday evening, both Thursday gym and Wednesday weekend planning can be returned.
    On Thursday evening / Friday morning, weekend planning (if unknown) runs before deciding Friday gym.
    """
    now_ist = ensure_ist(now)
    actions: list[PlannedAction] = []

    # --- 1. Gym target evaluation (Mon-Thu regular, Fri conditional) ---
    gym_target = get_gym_target_for_now(now_ist)
    friday_for_plan = get_weekend_planning_friday(now_ist)

    gym_action: Optional[PlannedAction] = None
    weekend_action: Optional[PlannedAction] = None

    # Evaluate weekend planning FIRST if we're in its window
    if friday_for_plan is not None:
        fri_key = friday_for_plan.isoformat()
        w_entry = state.get("weekend", {}).get(fri_key, {})
        active_home = find_active_home_trip(records, friday_for_plan)

        if active_home is not None:
            # Active manually submitted or automated home pass already exists
            weekend_action = PlannedAction(
                kind="none",
                reason=f"Active home pass detected ({active_home.pass_type}, {active_home.status}).",
                friday_date=friday_for_plan,
                detected_home_trip=active_home,
            )
        elif w_entry.get("decision") == "going_home":
            weekend_action = PlannedAction(
                kind="none",
                reason=f"Weekend {fri_key} decided: going_home (home pass not applied yet).",
                friday_date=friday_for_plan,
            )
        elif w_entry.get("decision") == "staying":
            weekend_action = PlannedAction(
                kind="none",
                reason=f"Weekend {fri_key} already decided: staying.",
                friday_date=friday_for_plan,
            )
        elif w_entry.get("status") == "needs_review":
            weekend_action = PlannedAction(
                kind="none",
                reason=f"Weekend {fri_key} home pass submission needs manual review.",
                friday_date=friday_for_plan,
            )
        elif is_deferred(w_entry, now_ist):
            weekend_action = PlannedAction(
                kind="none",
                reason=f"Weekend {fri_key} prompt deferred until {w_entry.get('defer_until')}.",
                friday_date=friday_for_plan,
            )
        else:
            weekend_action = PlannedAction(
                kind="weekend_plan",
                reason=f"Weekend decision unknown for {fri_key}.",
                friday_date=friday_for_plan,
            )

    # Evaluate gym target
    if gym_target is not None:
        g_key = gym_target.isoformat()
        g_entry = state.get("gym", {}).get(g_key, {})
        g_start, g_end = gym_window_for_date(gym_target)
        overlaps = find_overlapping_records(records, g_start, g_end, blocking_only=True)

        if g_entry.get("explicit_skip") or g_entry.get("status") == "skipped":
            gym_action = PlannedAction(
                kind="none",
                reason=f"Gym {g_key} explicitly skipped.",
                target_date=gym_target,
            )
        elif g_entry.get("status") in ("submitted", "submission_pending", "needs_review"):
            gym_action = PlannedAction(
                kind="none",
                reason=f"Gym {g_key} already {g_entry.get('status')}.",
                target_date=gym_target,
            )
        elif overlaps:
            gym_action = PlannedAction(
                kind="none",
                reason=f"Gym {g_key} blocked by overlapping portal pass ({overlaps[0].pass_type}, {overlaps[0].status}).",
                target_date=gym_target,
                conflicts=tuple(overlaps),
            )
        elif is_deferred(g_entry, now_ist):
            gym_action = PlannedAction(
                kind="none",
                reason=f"Gym {g_key} deferred until {g_entry.get('defer_until')}.",
                target_date=gym_target,
            )
        elif is_friday(gym_target):
            # Conditional Friday gym: depends on weekend decision for this Friday!
            fri_key = gym_target.isoformat()
            w_entry = state.get("weekend", {}).get(fri_key, {})
            active_home = find_active_home_trip(records, gym_target)

            if active_home is not None:
                gym_action = PlannedAction(
                    kind="none",
                    reason=f"Friday gym {g_key} suppressed: active home pass ({active_home.pass_type}).",
                    target_date=gym_target,
                    friday_date=gym_target,
                    detected_home_trip=active_home,
                )
            elif w_entry.get("decision") == "going_home":
                gym_action = PlannedAction(
                    kind="none",
                    reason=f"Friday gym {g_key} suppressed: weekend decision is going_home.",
                    target_date=gym_target,
                    friday_date=gym_target,
                )
            elif w_entry.get("decision") == "staying":
                gym_action = PlannedAction(
                    kind="gym_prompt",
                    reason=f"Friday gym {g_key} eligible (staying in hostel).",
                    target_date=gym_target,
                    friday_date=gym_target,
                )
            else:
                # Decision unknown: must ask weekend plans BEFORE deciding Friday gym.
                # (weekend_action already handles prompting when in window.)
                gym_action = PlannedAction(
                    kind="none",
                    reason=f"Friday gym {g_key} awaiting weekend decision.",
                    target_date=gym_target,
                    friday_date=gym_target,
                )
        else:
            # Mon-Thu regular gym
            gym_action = PlannedAction(
                kind="gym_prompt",
                reason=f"Regular gym {g_key} eligible.",
                target_date=gym_target,
            )

    # Ordering:
    # - On Thursday evening / Friday morning: weekend planning comes FIRST so if user picks Staying,
    #   CLI can immediately evaluate Friday gym right after!
    # - On Wednesday evening: gym prompt (Thursday) and weekend planning are independent.
    if weekend_action and weekend_action.kind == "weekend_plan":
        actions.append(weekend_action)
    if gym_action and gym_action.kind == "gym_prompt":
        actions.append(gym_action)

    if not actions:
        reasons = []
        if gym_action:
            reasons.append(gym_action.reason)
        if weekend_action:
            reasons.append(weekend_action.reason)
        if not reasons:
            reasons.append("Outside scheduling window.")
        actions.append(
            PlannedAction(
                kind="none",
                reason=" | ".join(reasons),
                target_date=gym_action.target_date if gym_action else None,
                friday_date=(
                    weekend_action.friday_date
                    if weekend_action and weekend_action.friday_date
                    else (gym_action.friday_date if gym_action else None)
                ),
                conflicts=gym_action.conflicts if gym_action else (),
                detected_home_trip=(
                    weekend_action.detected_home_trip
                    if weekend_action and weekend_action.detected_home_trip
                    else (gym_action.detected_home_trip if gym_action else None)
                ),
            )
        )

    return actions
