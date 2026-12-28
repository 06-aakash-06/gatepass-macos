from __future__ import annotations

import fcntl
import json
import os
from contextlib import contextmanager
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Iterator, Optional

from .config import IST, LEGACY_HISTORY_PATH, LOCK_PATH, STATE_PATH

SCHEMA_VERSION = 2


def default_state() -> dict[str, Any]:
    return {
        "schema_version": SCHEMA_VERSION,
        "gym": {},
        "weekend": {},
        "notifications": {},
        "meta": {
            "migrated_from_history": False,
        },
    }


def _now_iso(now: Optional[datetime] = None) -> str:
    dt = now or datetime.now(IST)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=IST)
    return dt.astimezone(IST).isoformat()


def parse_iso(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    try:
        dt = datetime.fromisoformat(value)
    except ValueError:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=IST)
    return dt.astimezone(IST)


def atomic_write_json(path: Path, data: dict[str, Any]) -> None:
    os.umask(0o077)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    payload = json.dumps(data, indent=2, sort_keys=True) + "\n"
    with open(tmp_path, "w", encoding="utf-8") as f:
        f.write(payload)
        f.flush()
        os.fsync(f.fileno())
    os.chmod(tmp_path, 0o600)
    os.replace(tmp_path, path)


def _normalize_state(raw: Any) -> dict[str, Any]:
    state = default_state()
    if not isinstance(raw, dict):
        return state
    for key in ("gym", "weekend", "notifications"):
        val = raw.get(key)
        if isinstance(val, dict):
            state[key] = val
    meta = raw.get("meta")
    if isinstance(meta, dict):
        state["meta"].update(meta)
    state["schema_version"] = SCHEMA_VERSION
    return state


def migrate_legacy_history(
    state: dict[str, Any],
    legacy_path: Path = LEGACY_HISTORY_PATH,
    now: Optional[datetime] = None,
) -> bool:
    """Import V1 history.json entries into state['gym'] without overwriting existing V2 entries."""
    if not legacy_path.exists():
        return False
    try:
        legacy = json.loads(legacy_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return False
    if not isinstance(legacy, dict):
        return False

    changed = False
    gym = state.setdefault("gym", {})
    for date_key, entry in legacy.items():
        if date_key in gym:
            continue
        if not isinstance(entry, dict):
            continue
        old_status = str(entry.get("status", "")).strip().lower()
        timestamp = entry.get("timestamp") or _now_iso(now)
        mapped = {
            "status": old_status or "unknown",
            "timestamp": timestamp,
            "source": "v1_history",
            "explicit_skip": old_status == "skipped",
        }
        if entry.get("id"):
            mapped["request_id"] = str(entry["id"])
        gym[date_key] = mapped
        changed = True

    if changed or not state["meta"].get("migrated_from_history"):
        state["meta"]["migrated_from_history"] = True
        state["meta"]["migrated_at"] = _now_iso(now)
        changed = True
    return changed


class StateStore:
    def __init__(
        self,
        path: Path = STATE_PATH,
        legacy_history_path: Path = LEGACY_HISTORY_PATH,
    ) -> None:
        self.path = path
        self.legacy_history_path = legacy_history_path

    def load(self) -> dict[str, Any]:
        existed = self.path.exists()
        if existed:
            try:
                raw = json.loads(self.path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                raise RuntimeError(f"Failed to read state file {self.path.name}: {exc}") from exc
            state = _normalize_state(raw)
        else:
            state = default_state()

        if not state["meta"].get("migrated_from_history"):
            if migrate_legacy_history(state, self.legacy_history_path):
                self.save(state)
        return state

    def save(self, state: dict[str, Any]) -> None:
        state["schema_version"] = SCHEMA_VERSION
        atomic_write_json(self.path, state)

    # --- Notification throttling ---
    def should_notify(
        self,
        state: dict[str, Any],
        key: str,
        cooldown: timedelta,
        now: datetime,
    ) -> bool:
        last_str = state.get("notifications", {}).get(key, {}).get("last_sent")
        last_dt = parse_iso(last_str)
        if last_dt is None:
            return True
        now_ist = now.astimezone(IST) if now.tzinfo else now.replace(tzinfo=IST)
        return (now_ist - last_dt) >= cooldown

    def mark_notified(
        self,
        state: dict[str, Any],
        key: str,
        now: datetime,
        message: str = "",
    ) -> None:
        state.setdefault("notifications", {})[key] = {
            "last_sent": _now_iso(now),
            "message": message[:200],
        }

    def clear_notification(self, state: dict[str, Any], key: str) -> None:
        state.get("notifications", {}).pop(key, None)


@contextmanager
def file_lock(path: Path = LOCK_PATH) -> Iterator[bool]:
    """Acquire non-blocking exclusive flock. Yields True if acquired, False if already locked."""
    os.umask(0o077)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "a", encoding="utf-8") as lock_file:
        try:
            fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            yield False
            return
        try:
            yield True
        finally:
            try:
                fcntl.flock(lock_file, fcntl.LOCK_UN)
            except OSError:
                pass
