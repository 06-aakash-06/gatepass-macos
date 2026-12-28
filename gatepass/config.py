from __future__ import annotations

from datetime import time, timedelta
import json
import os
from pathlib import Path
from zoneinfo import ZoneInfo

BASE_DIR = Path(__file__).resolve().parent.parent
LOCAL_WORKSPACE_CONFIG = Path.home() / ".config" / "gatepass" / "workspace.json"


def resolve_launch_agent_label(
    *,
    env: dict[str, str] | None = None,
    config_path: Path = LOCAL_WORKSPACE_CONFIG,
) -> str:
    """Resolve LaunchAgent label from env, local ~/.config/gatepass/workspace.json, or generic default."""
    environ = env if env is not None else os.environ
    env_label = environ.get("GATEPASS_LAUNCH_AGENT_LABEL", "").strip()
    if env_label:
        return env_label
    if config_path.exists():
        try:
            data = json.loads(config_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                cfg_label = str(data.get("launch_agent_label", "")).strip()
                if cfg_label:
                    return cfg_label
        except (OSError, json.JSONDecodeError):
            pass
    return "com.example.gatepass"


BASE_URL = "https://hostelgatepass.ssn.edu.in"
DASHBOARD_URL = f"{BASE_URL}/dashboard/request"
SESSION_URL = f"{BASE_URL}/api/auth/session"

AUTH_PATH = BASE_DIR / "auth.json"
LEGACY_HISTORY_PATH = BASE_DIR / "history.json"
STATE_PATH = BASE_DIR / "state.json"
SETTINGS_PATH = BASE_DIR / "settings.json"
CACHE_PATH = BASE_DIR / "portal_cache.json"
LOCK_PATH = BASE_DIR / "outpass.lock"
LOG_PATH = BASE_DIR / "gatepass.log"
ERROR_LOG_PATH = BASE_DIR / "gatepass-error.log"
APP_BUNDLE_PATH = BASE_DIR / "Gatepass.app"
APP_BINARY_PATH = APP_BUNDLE_PATH / "Contents" / "MacOS" / "Gatepass"
HOME_FORM_BIN = BASE_DIR / "bin" / "home-pass-form"
LAUNCH_AGENT_LABEL = resolve_launch_agent_label()
LAUNCH_AGENT_PLIST = Path.home() / "Library" / "LaunchAgents" / f"{LAUNCH_AGENT_LABEL}.plist"

IST = ZoneInfo("Asia/Kolkata")

# Regular gym defaults (Mon-Thu, plus conditional Fri)
GYM_DEP_TIME = time(15, 40)
GYM_RET_TIME = time(21, 29)
GYM_PASS_TYPE = "Evening Out Pass"
GYM_PLACE = "Kelambakkam"
GYM_PURPOSE = "Gym"

# Scheduling windows (IST)
EVENING_WINDOW_START = time(20, 0)
MORNING_WINDOW_START = time(6, 0)
MORNING_WINDOW_END = time(11, 30)  # Exclusive

# Notice & deferral rules
EVENING_PASS_MIN_ADVANCE = timedelta(hours=4)
MULTI_DAY_PASS_MIN_ADVANCE = timedelta(hours=12)
HOLIDAY_PASS_MAX_ADVANCE = timedelta(days=7)
DEFER_DURATION = timedelta(minutes=60)

# Evening out pass daily bounds (observed on portal)
EVENING_PASS_EARLIEST = time(15, 40)
EVENING_PASS_LATEST = time(21, 30)

# Weekend pass return bound (observed on portal: "before Monday 8:00 AM")
WEEKEND_PASS_MON_CUTOFF = time(8, 0)

# Notification throttling
AUTH_NOTIFY_COOLDOWN = timedelta(hours=6)
ERROR_NOTIFY_COOLDOWN = timedelta(hours=3)

# Pass types supported by the portal
PASS_TYPES = (
    "Working Day Pass",
    "Weekend Pass",
    "Holiday Pass",
    "Evening Out Pass",
)

HOLIDAY_SUBTYPES = (
    "Study Holiday",
    "Semester Break",
    "Declared Holiday",
)

HOME_TRIP_BASE_TYPES = {
    "working day pass",
    "weekend pass",
    "holiday pass",
}

EXPECTED_TABLE_HEADERS = [
    "Type",
    "Departure",
    "Return",
    "Status",
    "Approvals",
    "Actions",
]

NON_BLOCKING_STATUSES = {"cancelled", "rejected"}
INACTIVE_HOME_TRIP_STATUSES = {"cancelled", "rejected", "completed"}
PORTAL_DATE_FORMAT = "%d %b %Y, %I:%M %p"

# Home pass form defaults
DEFAULT_HOME_PASS_TYPE = "Working Day Pass"
DEFAULT_HOME_RETURN_TIME = "08:00"
DEFAULT_HOME_PLACE = "Home"
DEFAULT_HOME_PURPOSE = "Going home"
