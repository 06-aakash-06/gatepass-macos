from __future__ import annotations

import json
import subprocess
from datetime import date, datetime, time
from typing import Optional

from .config import (
    DEFAULT_HOME_PASS_TYPE,
    DEFAULT_HOME_PLACE,
    DEFAULT_HOME_PURPOSE,
    DEFAULT_HOME_RETURN_TIME,
    HOME_FORM_BIN,
    IST,
)
from .models import PassRequest


def _as_escape(text: str) -> str:
    """Escape a string safely for AppleScript double-quoted literal."""
    return text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def notify(message: str, title: str = "SSN Gatepass") -> None:
    script = f'display notification "{_as_escape(message)}" with title "{_as_escape(title)}"'
    subprocess.run(["osascript", "-e", script], check=False)


def prompt_gym_confirmation(target: date, dry_run: bool) -> str:
    """Returns 'submit', 'skip', or 'later' (timeout/dismissed treated as 'later')."""
    mode_line = "DRY RUN — Nothing will be submitted." if dry_run else "Create this gym outpass?"
    details = (
        f"Date: {target.strftime('%A, %d %B %Y')}\n"
        "Pass Type: Evening Out Pass\n"
        "Departure: 3:40 PM\n"
        "Return: 9:29 PM\n"
        "Destination: Kelambakkam\n"
        "Purpose: Gym\n\n"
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
) -> Optional[PassRequest]:
    """Launch native SwiftUI home pass form and return a validated PassRequest or None if cancelled."""
    if not HOME_FORM_BIN.exists():
        raise RuntimeError(
            f"Native home pass form binary not found at {HOME_FORM_BIN}. "
            "Build it with: swiftc -O macos/HomePassForm.swift -o bin/home-pass-form"
        )

    default_monday = default_friday.fromordinal(default_friday.toordinal() + 3)
    cmd = [
        str(HOME_FORM_BIN),
        "--pass-type",
        DEFAULT_HOME_PASS_TYPE,
        "--departure-date",
        default_friday.isoformat(),
        "--return-date",
        default_monday.isoformat(),
        "--return-time",
        DEFAULT_HOME_RETURN_TIME,
        "--place",
        DEFAULT_HOME_PLACE,
        "--purpose",
        DEFAULT_HOME_PURPOSE,
    ]
    if dry_run:
        cmd.append("--dry-run")

    res = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if res.returncode != 0:
        return None

    raw = (res.stdout or "").strip()
    if not raw:
        return None

    data = json.loads(raw)
    if data.get("action") != "submit":
        return None

    dep_date = date.fromisoformat(data["departureDate"])
    ret_date = date.fromisoformat(data["returnDate"])
    dep_time = time.fromisoformat(data["departureTime"])
    ret_time = time.fromisoformat(data["returnTime"])
    return PassRequest(
        pass_type=data["passType"],
        holiday_subtype=data.get("holidaySubtype") or None,
        departure_date=dep_date,
        departure_time=dep_time,
        return_date=ret_date,
        return_time=ret_time,
        place=data["place"],
        purpose=data["purpose"],
    )


def format_status_timestamp(now: Optional[datetime] = None) -> str:
    dt = now or datetime.now(IST)
    return dt.astimezone(IST).strftime("%Y-%m-%d %H:%M IST")
