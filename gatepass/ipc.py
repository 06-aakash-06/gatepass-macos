from __future__ import annotations

import json
import os
import subprocess
from datetime import date, datetime, time, timedelta
from pathlib import Path
from typing import Any, Optional

from .config import (
    AUTH_PATH,
    CACHE_PATH,
    ERROR_LOG_PATH,
    IST,
    LAUNCH_AGENT_LABEL,
    LAUNCH_AGENT_PLIST,
    LOG_PATH,
)
from .models import PortalRecord
from .scheduler import (
    ensure_ist,
    find_active_home_trip,
    gym_window_for_date,
    is_blocking_status,
    upcoming_friday_for,
)
from .settings import GatepassSettings, load_settings
from .state import StateStore, atomic_write_json, parse_iso


def record_to_dict(rec: PortalRecord) -> dict[str, Any]:
    dep = ensure_ist(rec.departure)
    ret = ensure_ist(rec.return_dt)
    return {
        "pass_type": rec.pass_type,
        "sub_type": rec.sub_type,
        "departure_iso": dep.isoformat(),
        "return_iso": ret.isoformat(),
        "departure_display": dep.strftime("%a, %d %b · %I:%M %p"),
        "return_display": ret.strftime("%a, %d %b · %I:%M %p"),
        "status": rec.status,
        "approvals": rec.approvals,
        "is_blocking": is_blocking_status(rec.status),
    }


def record_from_dict(d: dict[str, Any]) -> Optional[PortalRecord]:
    try:
        dep = parse_iso(d.get("departure_iso"))
        ret = parse_iso(d.get("return_iso"))
        if dep is None or ret is None:
            return None
        return PortalRecord(
            pass_type=str(d["pass_type"]),
            sub_type=d.get("sub_type") or None,
            departure=dep,
            return_dt=ret,
            status=str(d.get("status", "")),
            approvals=str(d.get("approvals", "")),
        )
    except (KeyError, TypeError, ValueError):
        return None


def save_portal_cache(
    records: list[PortalRecord],
    *,
    authenticated: bool,
    last_error: Optional[str] = None,
    sync_path: Path = CACHE_PATH,
    now: Optional[datetime] = None,
) -> dict[str, Any]:
    dt = ensure_ist(now or datetime.now(IST))
    payload: dict[str, Any] = {
        "synced_at": dt.isoformat(),
        "authenticated": authenticated,
        "record_count": len(records),
        "last_error": last_error,
        "records": [record_to_dict(r) for r in records],
    }
    atomic_write_json(sync_path, payload)
    return payload


def load_portal_cache(sync_path: Path = CACHE_PATH) -> dict[str, Any]:
    if not sync_path.exists():
        return {
            "synced_at": None,
            "authenticated": None,
            "record_count": 0,
            "last_error": None,
            "records": [],
        }
    try:
        raw = json.loads(sync_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {
            "synced_at": None,
            "authenticated": None,
            "record_count": 0,
            "last_error": "Cache unreadable",
            "records": [],
        }
    return raw if isinstance(raw, dict) else {"synced_at": None, "records": []}


def read_launch_agent_status() -> dict[str, Any]:
    plist_exists = LAUNCH_AGENT_PLIST.exists()
    mode = "unknown"
    if plist_exists:
        try:
            text = LAUNCH_AGENT_PLIST.read_text(encoding="utf-8")
            if "--live" in text:
                mode = "live"
            elif "--dry-run" in text:
                mode = "dry_run"
        except OSError:
            mode = "unknown"
    loaded = False
    try:
        res = subprocess.run(["launchctl", "list"], capture_output=True, text=True, check=False, timeout=3)
        loaded = any(LAUNCH_AGENT_LABEL in ln for ln in res.stdout.splitlines())
    except Exception:
        loaded = False
    return {
        "plist_exists": plist_exists,
        "loaded": loaded,
        "mode": mode,
        "label": LAUNCH_AGENT_LABEL,
    }


def read_recent_logs(max_lines: int = 40) -> list[dict[str, str]]:
    entries: list[dict[str, str]] = []
    for level, path in (("info", LOG_PATH), ("error", ERROR_LOG_PATH)):
        if not path.exists():
            continue
        try:
            lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        except OSError:
            continue
        for ln in lines[-max_lines:]:
            cleaned = ln.strip()
            if cleaned:
                entries.append({"level": level, "text": cleaned[:220]})
    return entries[-max_lines:]


def format_weekend_source(source: str) -> str:
    """Map internal weekend source codes to concise, human-readable wording."""
    raw = (source or "").strip()
    if raw.startswith("portal ("):
        return f"Detected on portal · {raw[8:-1]}" if raw.endswith(")") else "Detected on portal"
    mapping = {
        "manual_cli": "Set manually",
        "manual_app": "Set in app",
        "user_dialog": "Confirmed in planner",
        "portal_detected": "Detected on portal",
        "home_pass_submitted": "Home pass submitted",
        "reconciled": "Re-evaluated from portal",
        "not decided": "Not decided yet",
    }
    return mapping.get(raw, raw.replace("_", " ").capitalize() if raw else "Not decided yet")


def _compute_next_planned_gym(
    now: datetime,
    state: dict[str, Any],
    settings: GatepassSettings,
    records: list[PortalRecord],
) -> Optional[dict[str, Any]]:
    """Find the next planned automated gym outpass (clearly distinguished from submitted requests)."""
    now_ist = ensure_ist(now)
    gym_state = state.get("gym", {})
    allowed_days = set(settings.gym_days)

    for offset in range(0, 8):
        candidate = now_ist.date() + timedelta(days=offset)
        wd = candidate.weekday()
        if wd in (5, 6):
            continue  # Sat/Sun always manual
        if wd not in allowed_days and wd != 4:
            continue

        g_key = candidate.isoformat()
        g_entry = gym_state.get(g_key, {})
        status = g_entry.get("status")
        if g_entry.get("explicit_skip") or status in ("skipped", "submitted", "submission_pending", "needs_review"):
            continue

        # Must still satisfy 4h advance notice for Evening Out Pass
        dep_t = settings.dep_time_obj()
        ret_t = settings.ret_time_obj()
        dep_dt = datetime.combine(candidate, dep_t, tzinfo=IST)
        ret_dt = datetime.combine(candidate, ret_t, tzinfo=IST)
        if dep_dt - now_ist < timedelta(hours=4):
            continue

        # Check active overlaps on cached portal records
        if any(
            is_blocking_status(r.status) and ensure_ist(r.departure) < ret_dt and ensure_ist(r.return_dt) > dep_dt
            for r in records
        ):
            continue

        # Friday is conditional on weekend decision
        if wd == 4:
            w_entry = state.get("weekend", {}).get(g_key, {})
            active_home = find_active_home_trip(records, candidate)
            if active_home is not None or w_entry.get("decision") == "going_home":
                continue
            note = (
                "Conditional — awaiting weekend plan"
                if w_entry.get("decision") != "staying"
                else "Conditional — staying in hostel"
            )
        else:
            note = "Regular gym schedule"

        if status == "deferred" and g_entry.get("defer_until"):
            note = f"Deferred until {g_entry['defer_until'][11:16]} IST"

        return {
            "date": g_key,
            "date_display": candidate.strftime("%A, %d %b"),
            "pass_type": "Evening Out Pass",
            "departure_time": dep_t.strftime("%H:%M"),
            "return_time": ret_t.strftime("%H:%M"),
            "departure_display": dep_dt.strftime("%I:%M %p"),
            "return_display": ret_dt.strftime("%I:%M %p"),
            "place": settings.gym_place,
            "purpose": settings.gym_purpose,
            "conditional": wd == 4,
            "note": note,
            "is_planned": True,
        }
    return None


def build_dashboard_snapshot(
    *,
    store: Optional[StateStore] = None,
    settings: Optional[GatepassSettings] = None,
    cache_path: Path = CACHE_PATH,
    auth_path: Path = AUTH_PATH,
    now: Optional[datetime] = None,
) -> dict[str, Any]:
    """Build real-time JSON snapshot for the menu bar app WITHOUT launching a browser."""
    now_ist = ensure_ist(now or datetime.now(IST))
    active_store = store or StateStore()
    state = active_store.load()
    active_settings = settings or load_settings()
    cache = load_portal_cache(cache_path)

    records: list[PortalRecord] = []
    for raw in cache.get("records", []):
        if isinstance(raw, dict):
            parsed = record_from_dict(raw)
            if parsed is not None:
                records.append(parsed)

    # Upcoming actual passes (active/blocking OR returning in the future)
    upcoming: list[dict[str, Any]] = []
    recent: list[dict[str, Any]] = []
    for rec in sorted(records, key=lambda r: r.departure, reverse=True):
        d = record_to_dict(rec)
        if ensure_ist(rec.return_dt) >= now_ist and is_blocking_status(rec.status):
            upcoming.append(d)
        recent.append(d)

    upcoming.sort(key=lambda x: x["departure_iso"])

    # Weekend decision
    fri = upcoming_friday_for(now_ist.date())
    fri_key = fri.isoformat()
    w_entry = state.get("weekend", {}).get(fri_key, {})
    active_home = find_active_home_trip(records, fri)
    if active_home is not None:
        weekend_decision = "going_home"
        weekend_source = f"portal ({active_home.pass_type})"
        has_active_home_pass = True
    else:
        weekend_decision = w_entry.get("decision") or "unknown"
        weekend_source = w_entry.get("source") or "not decided"
        has_active_home_pass = False
    needs_home_pass = weekend_decision == "going_home" and not has_active_home_pass

    # Auth status reflects actual file existence + last verified sync result (never fabricated)
    auth_file_exists = auth_path.exists()
    cached_auth = cache.get("authenticated")
    if not auth_file_exists:
        auth_state = "missing"
    elif cached_auth is False:
        auth_state = "expired"
    elif cached_auth is True:
        auth_state = "authenticated"
    else:
        auth_state = "unverified"

    synced_at = cache.get("synced_at")
    synced_dt = parse_iso(synced_at) if synced_at else None
    stale = True
    if synced_dt is not None:
        stale = (now_ist - synced_dt) > timedelta(hours=6)

    pending_reviews = [
        {"date": k, "status": v.get("status"), "error": v.get("error", "")}
        for k, v in state.get("gym", {}).items()
        if isinstance(v, dict) and v.get("status") in ("needs_review", "submission_pending")
    ]

    agent = read_launch_agent_status()
    next_planned = _compute_next_planned_gym(now_ist, state, active_settings, records)

    return {
        "generated_at": now_ist.isoformat(),
        "auth": {
            "state": auth_state,
            "file_exists": auth_file_exists,
            "last_checked": synced_at,
        },
        "sync": {
            "synced_at": synced_at,
            "record_count": cache.get("record_count", len(records)),
            "stale": stale,
            "last_error": cache.get("last_error"),
        },
        "automation": {
            "paused": active_settings.automation_paused,
            "scheduler_loaded": agent["loaded"],
            "scheduler_mode": agent["mode"],
            "plist_exists": agent["plist_exists"],
        },
        "weekend": {
            "friday": fri_key,
            "friday_display": fri.strftime("%a, %d %b"),
            "monday_display": (fri + timedelta(days=3)).strftime("%a, %d %b"),
            "decision": weekend_decision,
            "source": weekend_source,
            "source_display": format_weekend_source(weekend_source),
            "has_active_home_pass": has_active_home_pass,
            "needs_home_pass": needs_home_pass,
        },
        "next_planned": next_planned,
        "upcoming_passes": upcoming[:8],
        "recent_passes": recent[:25],
        "pending_reviews": pending_reviews,
        "settings": active_settings.to_dict(),
        "recent_logs": read_recent_logs(40),
    }
