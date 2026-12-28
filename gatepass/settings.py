from __future__ import annotations

import json
from dataclasses import asdict, dataclass, field
from datetime import time
from pathlib import Path
from typing import Any

from .config import (
    DEFAULT_HOME_PASS_TYPE,
    DEFAULT_HOME_PLACE,
    DEFAULT_HOME_PURPOSE,
    DEFAULT_HOME_RETURN_TIME,
    GYM_DEP_TIME,
    GYM_PLACE,
    GYM_PURPOSE,
    GYM_RET_TIME,
    PASS_TYPES,
    SETTINGS_PATH,
)
from .state import atomic_write_json


def parse_hm(value: str, fallback: time) -> time:
    try:
        parts = value.strip().split(":")
        if len(parts) != 2:
            return fallback
        h, m = int(parts[0]), int(parts[1])
        if 0 <= h <= 23 and 0 <= m <= 59:
            return time(h, m)
    except (ValueError, AttributeError):
        pass
    return fallback


@dataclass
class GatepassSettings:
    """User-configurable settings initialized strictly from V2 defaults."""

    gym_departure_time: str = GYM_DEP_TIME.strftime("%H:%M")  # "15:40"
    gym_return_time: str = GYM_RET_TIME.strftime("%H:%M")  # "21:29"
    gym_place: str = GYM_PLACE  # "Kelambakkam"
    gym_purpose: str = GYM_PURPOSE  # "Gym"
    gym_days: list[int] = field(default_factory=lambda: [0, 1, 2, 3])  # Mon-Thu
    weekend_prompt_day: int = 2  # Wednesday
    weekend_prompt_time: str = "20:00"
    retry_interval_minutes: int = 60
    default_home_pass_type: str = DEFAULT_HOME_PASS_TYPE  # "Working Day Pass"
    default_home_return_time: str = DEFAULT_HOME_RETURN_TIME  # "08:00"
    default_home_place: str = DEFAULT_HOME_PLACE  # "Home"
    default_home_purpose: str = DEFAULT_HOME_PURPOSE  # "Going home"
    notifications_enabled: bool = True
    automation_paused: bool = False

    def dep_time_obj(self) -> time:
        return parse_hm(self.gym_departure_time, GYM_DEP_TIME)

    def ret_time_obj(self) -> time:
        return parse_hm(self.gym_return_time, GYM_RET_TIME)

    def weekend_time_obj(self) -> time:
        return parse_hm(self.weekend_prompt_time, time(20, 0))

    def validate(self) -> list[str]:
        errors: list[str] = []
        dep = self._strict_hm(self.gym_departure_time)
        ret = self._strict_hm(self.gym_return_time)
        wk_t = self._strict_hm(self.weekend_prompt_time)
        ret_home = self._strict_hm(self.default_home_return_time)

        if dep is None:
            errors.append("Gym departure time must be valid HH:MM.")
        if ret is None:
            errors.append("Gym return time must be valid HH:MM.")
        if dep and ret and ret <= dep:
            errors.append("Gym return time must be after departure time.")
        if dep and not (time(15, 40) <= dep <= time(21, 30)):
            errors.append("Gym departure must be within Evening Out Pass window (15:40–21:30).")
        if ret and not (time(15, 40) <= ret <= time(21, 30)):
            errors.append("Gym return must be within Evening Out Pass window (15:40–21:30).")
        if not self.gym_place.strip():
            errors.append("Gym destination cannot be empty.")
        if not self.gym_purpose.strip():
            errors.append("Gym purpose cannot be empty.")
        if any(d not in (0, 1, 2, 3, 4) for d in self.gym_days):
            errors.append("Regular gym days must be weekdays (Mon–Fri); Sat/Sun remain manual.")
        if self.weekend_prompt_day not in (0, 1, 2, 3):
            errors.append("Weekend prompt day must be Mon–Thu.")
        if wk_t is None:
            errors.append("Weekend prompt time must be valid HH:MM.")
        if not (15 <= int(self.retry_interval_minutes) <= 240):
            errors.append("Prompt retry interval must be between 15 and 240 minutes.")
        if self.default_home_pass_type not in PASS_TYPES:
            errors.append(f"Unsupported default home pass type: {self.default_home_pass_type}")
        if ret_home is None:
            errors.append("Default home return time must be valid HH:MM.")
        if not self.default_home_place.strip():
            errors.append("Default home destination cannot be empty.")
        if not self.default_home_purpose.strip():
            errors.append("Default home purpose cannot be empty.")
        return errors

    @staticmethod
    def _strict_hm(value: str) -> time | None:
        try:
            parts = value.strip().split(":")
            if len(parts) != 2:
                return None
            h, m = int(parts[0]), int(parts[1])
            if 0 <= h <= 23 and 0 <= m <= 59:
                return time(h, m)
        except (ValueError, AttributeError):
            return None
        return None

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> GatepassSettings:
        defaults = cls()
        raw_days = data.get("gym_days", defaults.gym_days)
        if isinstance(raw_days, list):
            days = sorted({int(d) for d in raw_days if isinstance(d, (int, float)) and 0 <= int(d) <= 4})
        else:
            days = list(defaults.gym_days)
        return cls(
            gym_departure_time=str(data.get("gym_departure_time", defaults.gym_departure_time)),
            gym_return_time=str(data.get("gym_return_time", defaults.gym_return_time)),
            gym_place=str(data.get("gym_place", defaults.gym_place)),
            gym_purpose=str(data.get("gym_purpose", defaults.gym_purpose)),
            gym_days=days,
            weekend_prompt_day=int(data.get("weekend_prompt_day", defaults.weekend_prompt_day)),
            weekend_prompt_time=str(data.get("weekend_prompt_time", defaults.weekend_prompt_time)),
            retry_interval_minutes=int(data.get("retry_interval_minutes", defaults.retry_interval_minutes)),
            default_home_pass_type=str(data.get("default_home_pass_type", defaults.default_home_pass_type)),
            default_home_return_time=str(data.get("default_home_return_time", defaults.default_home_return_time)),
            default_home_place=str(data.get("default_home_place", defaults.default_home_place)),
            default_home_purpose=str(data.get("default_home_purpose", defaults.default_home_purpose)),
            notifications_enabled=bool(data.get("notifications_enabled", defaults.notifications_enabled)),
            automation_paused=bool(data.get("automation_paused", defaults.automation_paused)),
        )


def load_settings(path: Path = SETTINGS_PATH) -> GatepassSettings:
    if not path.exists():
        return GatepassSettings()
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return GatepassSettings()
    if not isinstance(raw, dict):
        return GatepassSettings()
    return GatepassSettings.from_dict(raw)


def save_settings(settings: GatepassSettings, path: Path = SETTINGS_PATH) -> None:
    errs = settings.validate()
    if errs:
        raise ValueError("; ".join(errs))
    atomic_write_json(path, settings.to_dict())
