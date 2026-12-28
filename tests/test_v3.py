from __future__ import annotations

import json
import tempfile
import unittest
from datetime import datetime, timedelta
from pathlib import Path

from gatepass.config import IST
from gatepass.ipc import build_dashboard_snapshot, load_portal_cache, save_portal_cache
from gatepass.models import PortalRecord
from gatepass.settings import GatepassSettings, load_settings, save_settings
from gatepass.state import StateStore


def dt(y: int, m: int, d: int, hh: int, mm: int) -> datetime:
    return datetime(y, m, d, hh, mm, tzinfo=IST)


class TestV3SettingsAndIPC(unittest.TestCase):
    def test_settings_defaults_match_v2(self) -> None:
        s = GatepassSettings()
        self.assertEqual(s.gym_departure_time, "15:40")
        self.assertEqual(s.gym_return_time, "21:29")
        self.assertEqual(s.gym_place, "Kelambakkam")
        self.assertEqual(s.gym_purpose, "Gym")
        self.assertEqual(s.gym_days, [0, 1, 2, 3])
        self.assertEqual(s.weekend_prompt_day, 2)
        self.assertEqual(s.retry_interval_minutes, 60)
        self.assertEqual(s.default_home_pass_type, "Working Day Pass")
        self.assertEqual(s.default_home_return_time, "08:00")
        self.assertEqual(s.default_home_place, "Home")
        self.assertEqual(s.default_home_purpose, "Going home")
        self.assertTrue(s.notifications_enabled)
        self.assertFalse(s.automation_paused)
        self.assertEqual(s.validate(), [])

    def test_settings_validation_and_persistence(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            p = Path(tmpdir) / "settings.json"
            bad = GatepassSettings(gym_departure_time="10:00")  # outside 15:40-21:30
            self.assertTrue(bad.validate())
            with self.assertRaises(ValueError):
                save_settings(bad, p)

            bad_days = GatepassSettings(gym_days=[0, 5])  # Saturday rejected
            self.assertTrue(bad_days.validate())

            bad_retry = GatepassSettings(retry_interval_minutes=5)
            self.assertTrue(bad_retry.validate())

            good = GatepassSettings(
                gym_departure_time="16:00",
                gym_return_time="21:00",
                retry_interval_minutes=45,
                automation_paused=True,
            )
            save_settings(good, p)
            reloaded = load_settings(p)
            self.assertEqual(reloaded.gym_departure_time, "16:00")
            self.assertEqual(reloaded.retry_interval_minutes, 45)
            self.assertTrue(reloaded.automation_paused)

    def test_portal_cache_and_dashboard_snapshot_never_fabricate_auth(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            store = StateStore(path=tmp / "state.json", legacy_history_path=tmp / "missing.json")
            cache_path = tmp / "portal_cache.json"
            auth_path = tmp / "auth.json"
            now = dt(2026, 12, 28, 10, 0)

            # Missing auth file + no cache -> missing + stale
            snap_empty = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=cache_path,
                auth_path=auth_path,
                now=now,
            )
            self.assertEqual(snap_empty["auth"]["state"], "missing")
            self.assertTrue(snap_empty["sync"]["stale"])
            self.assertIsNone(snap_empty["sync"]["synced_at"])
            self.assertTrue(snap_empty["next_planned"]["is_planned"])

            # Existing auth file + unverified cache -> unverified (not fabricated "authenticated"!)
            auth_path.write_text("{}", encoding="utf-8")
            snap_unv = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=cache_path,
                auth_path=auth_path,
                now=now,
            )
            self.assertEqual(snap_unv["auth"]["state"], "unverified")

            # After real portal cache save with approved upcoming pass -> authenticated + fresh
            rec = PortalRecord(
                pass_type="Working Day Pass",
                sub_type=None,
                departure=dt(2027, 1, 1, 14, 0),
                return_dt=dt(2027, 1, 4, 8, 0),
                status="Approved",
                approvals="Mentor",
            )
            save_portal_cache([rec], authenticated=True, sync_path=cache_path, now=now)
            loaded = load_portal_cache(cache_path)
            self.assertEqual(loaded["record_count"], 1)

            snap = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=cache_path,
                auth_path=auth_path,
                now=now + timedelta(minutes=5),
            )
            self.assertEqual(snap["auth"]["state"], "authenticated")
            self.assertFalse(snap["sync"]["stale"])
            self.assertEqual(len(snap["upcoming_passes"]), 1)
            self.assertEqual(snap["weekend"]["decision"], "going_home")
            self.assertIn("portal", snap["weekend"]["source"])

            # Expired auth reflected accurately
            save_portal_cache([], authenticated=False, last_error="expired", sync_path=cache_path, now=now)
            snap_exp = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=cache_path,
                auth_path=auth_path,
                now=now,
            )
            self.assertEqual(snap_exp["auth"]["state"], "expired")

    def test_next_planned_skips_explicit_skip_and_weekends(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            store = StateStore(path=tmp / "state.json", legacy_history_path=tmp / "missing.json")
            state = store.load()
            state["gym"]["2026-12-28"] = {"status": "skipped", "explicit_skip": True}
            store.save(state)
            snap = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=tmp / "none.json",
                auth_path=tmp / "none_auth.json",
                now=dt(2026, 12, 28, 9, 0),
            )
            self.assertEqual(snap["next_planned"]["date"], "2026-12-29")

    def test_dashboard_json_cli_runs_cleanly(self) -> None:
        import subprocess, sys
        res = subprocess.run(
            [sys.executable, "outpass.py", "--dashboard-json"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res.returncode, 0)
        parsed = json.loads(res.stdout)
        self.assertIn("auth", parsed)
        self.assertIn("automation", parsed)
        self.assertIn("settings", parsed)


if __name__ == "__main__":
    unittest.main()
