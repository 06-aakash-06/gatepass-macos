from __future__ import annotations

import json
import subprocess
from datetime import date, datetime, time
from typing import Optional

from .config import (
    APP_BINARY_PATH,
    DEFAULT_HOME_PASS_TYPE,
    DEFAULT_HOME_PLACE,
    DEFAULT_HOME_PURPOSE,
    DEFAULT_HOME_RETURN_TIME,
    HOME_FORM_BIN,
    IST,
)
from .models import PassRequest
from .settings import GatepassSettings, load_settings


def _as_escape(text: str) -> str:
    """Escape a string safely for AppleScript double-quoted literal."""
    return text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def notify(message: str, title: str = "SSN Gatepass", *, force: bool = False) -> None:
    if not force:
        try:
            if not load_settings().notifications_enabled:
                return
        except Exception:
            pass
    script = f'display notification "{_as_escape(message)}" with title "{_as_escape(title)}"'
    subprocess.run(["osascript", "-e", script], check=False)


def _run_native_dialog(args: list[str]) -> Optional[dict]:
    """Run Gatepass.app in floating native dialog mode and decode JSON stdout."""
    if not APP_BINARY_PATH.exists():
        return None
    res = subprocess.run([str(APP_BINARY_PATH), *args], capture_output=True, text=True, check=False)
    if res.returncode != 0:
        return {"action": "cancelled"}
    raw = (res.stdout or "").strip()
    if not raw:
        return None
    try:
        data = json.loads(raw)
        return data if isinstance(data, dict) else None
    except json.JSONDecodeError:
        return None


def show_feedback_dialog(title: str, message: str, *, kind: str = "info") -> None:
    """Show native Gatepass feedback window (kind: 'success' | 'error' | 'warning' | 'info')."""
    if APP_BINARY_PATH.exists():
        _run_native_dialog(["--dialog", "feedback", "--kind", kind, "--title", title, "--message", message])
    else:
        notify(message, title=title)


def show_auth_expired_dialog(message: str = "Your SSN Gatepass session has expired.") -> str:
    """Returns 'login' or 'dismiss'."""
    if APP_BINARY_PATH.exists():
        data = _run_native_dialog(["--dialog", "auth-expired", "--message", message])
        if data and data.get("action") == "login":
            return "login"
        return "dismiss"
    notify(message)
    return "dismiss"


def prompt_gym_confirmation(
    target: date,
    dry_run: bool,
    *,
    settings: Optional[GatepassSettings] = None,
    conditional: bool = False,
) -> str:
    """Returns 'submit', 'skip', or 'later' (timeout/dismissed treated as 'later')."""
    cfg = settings or load_settings()
    if APP_BINARY_PATH.exists():
        args = [
            "--dialog",
            "gym",
            "--date",
            target.isoformat(),
            "--departure-time",
            cfg.gym_departure_time,
            "--return-time",
            cfg.gym_return_time,
            "--place",
            cfg.gym_place,
            "--purpose",
            cfg.gym_purpose,
        ]
        if dry_run:
            args.append("--dry-run")
        if conditional:
            args.append("--conditional")
        data = _run_native_dialog(args)
        action = (data or {}).get("action", "later")
        if action in ("submit", "skip", "later"):
            return action
        return "later"

    # Graceful fallback if Gatepass.app has not been built
    mode_line = "DRY RUN — Nothing will be submitted." if dry_run else "Create this gym outpass?"
    details = (
        f"Date: {target.strftime('%A, %d %B %Y')}\n"
        f"Pass Type: Evening Out Pass\n"
        f"Departure: {cfg.gym_departure_time}\n"
        f"Return: {cfg.gym_return_time}\n"
        f"Destination: {cfg.gym_place}\n"
        f"Purpose: {cfg.gym_purpose}\n\n"
        f"{mode_line}"
    )
    script = (
        f'display dialog "{_as_escape(details)}" '
        'with title "SSN Gatepass — Gym Outpass" '
        'buttons {"Skip", "Later", "Submit"} '
        'default button "Submit" '
        "with icon note "
        "giving up after 300"
    )
    res = subprocess.run(["osascript", "-e", script], capture_output=True, text=True, check=False)
    out = res.stdout or ""
    if "button returned:Submit" in out:
        return "submit"
    if "button returned:Skip" in out:
        return "skip"
    return "later"


def prompt_weekend_planning(friday: date, dry_run: bool) -> str:
    """Returns 'going_home', 'staying', or 'later' (timeout/dismissed treated as 'later')."""
    if APP_BINARY_PATH.exists():
        args = ["--dialog", "weekend", "--friday", friday.isoformat()]
        if dry_run:
            args.append("--dry-run")
        data = _run_native_dialog(args)
        action = (data or {}).get("action", "later")
        if action in ("going_home", "going_home_build", "going_home_later", "staying", "later"):
            return action
        return "later"

    monday = friday.fromordinal(friday.toordinal() + 3)
    mode_line = "\n(DRY RUN mode)" if dry_run else ""
    details = (
        f"Weekend: {friday.strftime('%a, %d %b')} – {monday.strftime('%a, %d %b %Y')}\n\n"
        "Are you going home for the upcoming weekend?"
        f"{mode_line}"
    )
    script = (
        f'display dialog "{_as_escape(details)}" '
        'with title "SSN Gatepass — Weekend Planning" '
        'buttons {"Staying in Hostel", "Later", "Going Home"} '
        'default button "Staying in Hostel" '
        "with icon note "
        "giving up after 300"
    )
    res = subprocess.run(["osascript", "-e", script], capture_output=True, text=True, check=False)
    out = res.stdout or ""
    if "button returned:Going Home" in out:
        return "going_home"
    if "button returned:Staying in Hostel" in out:
        return "staying"
    return "later"


def prompt_home_pass_form(
    default_friday: date,
    dry_run: bool = True,
    *,
    settings: Optional[GatepassSettings] = None,
) -> Optional[PassRequest]:
    """Launch native Gatepass.app home pass form (fallback: bin/home-pass-form) and return PassRequest or None."""
    cfg = settings or load_settings()
    default_monday = default_friday.fromordinal(default_friday.toordinal() + 3)
    common_args = [
        "--pass-type",
        cfg.default_home_pass_type or DEFAULT_HOME_PASS_TYPE,
        "--departure-date",
        default_friday.isoformat(),
        "--return-date",
        default_monday.isoformat(),
        "--return-time",
        cfg.default_home_return_time or DEFAULT_HOME_RETURN_TIME,
        "--place",
        cfg.default_home_place or DEFAULT_HOME_PLACE,
        "--purpose",
        cfg.default_home_purpose or DEFAULT_HOME_PURPOSE,
    ]
    if dry_run:
        common_args.append("--dry-run")

    data: Optional[dict] = None
    if APP_BINARY_PATH.exists():
        data = _run_native_dialog(["--dialog", "home", *common_args])
    elif HOME_FORM_BIN.exists():
        res = subprocess.run([str(HOME_FORM_BIN), *common_args], capture_output=True, text=True, check=False)
        if res.returncode == 0 and (res.stdout or "").strip():
            data = json.loads(res.stdout.strip())
    else:
        raise RuntimeError(f"Native UI binary not found at {APP_BINARY_PATH} or {HOME_FORM_BIN}.")

    if not data or data.get("action") != "submit":
        return None

    return PassRequest(
        pass_type=data["passType"],
        holiday_subtype=data.get("holidaySubtype") or None,
        departure_date=date.fromisoformat(data["departureDate"]),
        departure_time=time.fromisoformat(data["departureTime"]),
        return_date=date.fromisoformat(data["returnDate"]),
        return_time=time.fromisoformat(data["returnTime"]),
        place=data["place"],
        purpose=data["purpose"],
    )


def format_status_timestamp(now: Optional[datetime] = None) -> str:
    dt = now or datetime.now(IST)
    return dt.astimezone(IST).strftime("%Y-%m-%d %H:%M IST")
