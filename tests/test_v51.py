from __future__ import annotations

import json
import tempfile
import unittest
from datetime import date, datetime, timedelta
from pathlib import Path
from unittest.mock import patch

from gatepass import cli
from gatepass.config import AUTH_NOTIFY_COOLDOWN, IST
from gatepass.ipc import build_dashboard_snapshot, format_weekend_source, save_portal_cache
from gatepass.models import PortalRecord
from gatepass.portal import AuthError, sanitize_error
from gatepass.scheduler import (
    evaluate_actions,
    get_gym_target_for_now,
    reconcile_state,
    record_deferral,
)
from gatepass.settings import GatepassSettings
from gatepass.state import StateStore, default_state, file_lock


def dt(y: int, m: int, d: int, hh: int, mm: int) -> datetime:
    return datetime(y, m, d, hh, mm, tzinfo=IST)


def make_rec(
    pass_type: str,
    dep: datetime,
    ret: datetime,
    status: str = "Approved",
    sub_type: str | None = None,
) -> PortalRecord:
    return PortalRecord(
        pass_type=pass_type,
        sub_type=sub_type,
        departure=dep,
        return_dt=ret,
        status=status,
    )


class TestWeekendDecisionIndependence(unittest.TestCase):
    def test_manual_going_home_survives_reconcile_without_portal_pass(self) -> None:
        now = dt(2026, 12, 31, 20, 30)
        for source in ("user_dialog", "manual_cli", "manual_app"):
            state = default_state()
            state["weekend"]["2027-01-01"] = {
                "decision": "going_home",
                "status": "decided",
                "source": source,
                "timestamp": now.isoformat(),
            }
            notes = reconcile_state(state, [], now)
            self.assertEqual(notes, [])
            self.assertEqual(state["weekend"]["2027-01-01"]["decision"], "going_home")
            # Conditional Friday gym remains suppressed
            actions = evaluate_actions(now, state, [])
            self.assertEqual([a.kind for a in actions], ["none"])
            self.assertIn("going_home", actions[0].reason)

    def test_cancelling_home_pass_builder_preserves_going_home(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            store = StateStore(
                path=Path(tmpdir) / "state.json",
                legacy_history_path=Path(tmpdir) / "missing.json",
            )
            state = store.load()
            state["weekend"]["2027-01-01"] = {
                "decision": "going_home",
                "status": "decided",
                "source": "user_dialog",
            }
            store.save(state)

            with patch.object(cli, "prompt_home_pass_form", return_value=None):
                ok = cli._execute_home_form(
                    date(2027, 1, 1),
                    client=None,
                    store=store,
                    state=state,
                    dry_run=False,
                    from_weekend_flow=True,
                )
            self.assertFalse(ok)
            reloaded = store.load()
            self.assertEqual(reloaded["weekend"]["2027-01-01"]["decision"], "going_home")
            self.assertTrue(reloaded["weekend"]["2027-01-01"].get("apply_later"))
            self.assertEqual(
                reloaded["weekend"]["2027-01-01"]["last_action"],
                "home_form_cancelled",
            )

    def test_going_home_later_persists_without_opening_form(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            store = StateStore(
                path=Path(tmpdir) / "state.json",
                legacy_history_path=Path(tmpdir) / "missing.json",
            )
            state = store.load()
            with (
                patch.object(cli, "prompt_weekend_planning", return_value="going_home_later"),
                patch.object(cli, "_execute_home_form") as mock_form,
            ):
                result = cli._execute_weekend_flow(
                    date(2027, 1, 1),
                    client=None,  # type: ignore[arg-type]
                    store=store,
                    state=state,
                    dry_run=False,
                )
            self.assertEqual(result, "going_home")
            mock_form.assert_not_called()
            reloaded = store.load()
            self.assertEqual(reloaded["weekend"]["2027-01-01"]["decision"], "going_home")
            self.assertTrue(reloaded["weekend"]["2027-01-01"]["apply_later"])

    def test_weekend_decision_does_not_affect_next_weekend(self) -> None:
        state = default_state()
        state["weekend"]["2027-01-01"] = {
            "decision": "going_home",
            "status": "decided",
            "source": "user_dialog",
        }
        # Following Wednesday evening -> Friday 2027-01-08 is still undecided
        next_wed = dt(2027, 1, 6, 20, 30)
        actions = evaluate_actions(next_wed, state, [])
        kinds = {a.kind for a in actions}
        self.assertIn("weekend_plan", kinds)
        wk_action = [a for a in actions if a.kind == "weekend_plan"][0]
        self.assertEqual(wk_action.friday_date, date(2027, 1, 8))

    def test_human_readable_weekend_source_and_intent_vs_pass(self) -> None:
        self.assertEqual(format_weekend_source("manual_cli"), "Set manually")
        self.assertEqual(format_weekend_source("user_dialog"), "Confirmed in planner")
        self.assertEqual(format_weekend_source("portal_detected"), "Detected on portal")
        self.assertEqual(format_weekend_source("home_pass_submitted"), "Home pass submitted")
        self.assertEqual(
            format_weekend_source("portal (Working Day Pass)"),
            "Detected on portal · Working Day Pass",
        )
        self.assertEqual(format_weekend_source("not decided"), "Not decided yet")

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            store = StateStore(path=tmp / "state.json", legacy_history_path=tmp / "missing.json")
            state = store.load()
            state["weekend"]["2027-01-01"] = {
                "decision": "going_home",
                "status": "decided",
                "source": "manual_cli",
            }
            store.save(state)
            snap = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=tmp / "empty.json",
                auth_path=tmp / "missing_auth.json",
                now=dt(2026, 12, 28, 12, 0),
            )
            wk = snap["weekend"]
            self.assertEqual(wk["decision"], "going_home")
            self.assertEqual(wk["source_display"], "Set manually")
            self.assertFalse(wk["has_active_home_pass"])
            self.assertTrue(wk["needs_home_pass"])

            # Once an active portal home pass exists, has_active_home_pass flips True
            rec = make_rec("Working Day Pass", dt(2027, 1, 1, 14, 0), dt(2027, 1, 4, 8, 0), "Pending")
            save_portal_cache([rec], authenticated=True, sync_path=tmp / "cache.json", now=dt(2026, 12, 28, 12, 0))
            snap2 = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=tmp / "cache.json",
                auth_path=tmp / "missing_auth.json",
                now=dt(2026, 12, 28, 12, 0),
            )
            self.assertTrue(snap2["weekend"]["has_active_home_pass"])
            self.assertFalse(snap2["weekend"]["needs_home_pass"])


class TestAcceptanceSuitesIsolated(unittest.TestCase):
    def test_10_skip_and_later_isolated_persistence(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            store = StateStore(
                path=Path(tmpdir) / "state.json",
                legacy_history_path=Path(tmpdir) / "missing.json",
            )
            state = store.load()
            now = dt(2026, 12, 28, 20, 30)  # Monday night -> Tuesday 2026-12-29 gym
            tue_eve_start = dt(2026, 12, 29, 20, 30)  # Tuesday night -> Wednesday 2026-12-30 gym
            state["gym"]["2026-12-29"] = {"status": "skipped", "explicit_skip": True}
            state["gym"]["2026-12-30"] = record_deferral({}, tue_eve_start, reason="later", defer_minutes=60)
            store.save(state)

            # Restart simulation
            reloaded = StateStore(
                path=Path(tmpdir) / "state.json",
                legacy_history_path=Path(tmpdir) / "missing.json",
            ).load()

            # Tuesday skipped -> no prompt
            self.assertEqual([a.kind for a in evaluate_actions(now, reloaded, [])], ["none"])

            # Wednesday deferred at 20:30 for 60 min -> suppressed at 20:45, eligible at 21:31
            tue_eve = dt(2026, 12, 29, 20, 45)
            self.assertEqual([a.kind for a in evaluate_actions(tue_eve, reloaded, [])], ["none"])
            later_ok = dt(2026, 12, 29, 21, 31)
            self.assertEqual([a.kind for a in evaluate_actions(later_ok, reloaded, [])], ["gym_prompt"])

            # Unrelated Thursday gym unaffected
            wed_eve = dt(2026, 12, 30, 20, 30)
            self.assertIn("gym_prompt", [a.kind for a in evaluate_actions(wed_eve, reloaded, [])])

    def test_15_conditional_friday_gym_matrix(self) -> None:
        thu_eve = dt(2026, 12, 31, 20, 30)
        # Unresolved -> weekend_plan first, never Friday gym directly
        self.assertEqual([a.kind for a in evaluate_actions(thu_eve, default_state(), [])], ["weekend_plan"])

        # Staying -> Friday gym eligible
        s_stay = default_state()
        s_stay["weekend"]["2027-01-01"] = {"decision": "staying", "status": "decided", "source": "user_dialog"}
        a_stay = evaluate_actions(thu_eve, s_stay, [])
        self.assertEqual([(a.kind, a.target_date) for a in a_stay], [("gym_prompt", date(2027, 1, 1))])

        # Switching to going_home -> suppressed
        s_home = default_state()
        s_home["weekend"]["2027-01-01"] = {"decision": "going_home", "status": "decided", "source": "user_dialog"}
        self.assertEqual([a.kind for a in evaluate_actions(thu_eve, s_home, [])], ["none"])

        # Mon-Thu unaffected and Sat/Sun manual
        self.assertEqual(get_gym_target_for_now(dt(2026, 12, 28, 20, 30)), date(2026, 12, 29))
        self.assertIsNone(get_gym_target_for_now(dt(2027, 1, 1, 20, 30)))
        self.assertIsNone(get_gym_target_for_now(dt(2027, 1, 2, 20, 30)))

    def test_22_duplicate_overlap_lock_and_needs_review(self) -> None:
        thu_eve = dt(2026, 12, 31, 20, 30)
        s_stay = default_state()
        s_stay["weekend"]["2027-01-01"] = {"decision": "staying", "status": "decided", "source": "user_dialog"}

        for status in ("Pending", "Approved", "Unknown Portal State"):
            manual_pass = make_rec("Evening Out Pass", dt(2027, 1, 1, 16, 0), dt(2027, 1, 1, 18, 0), status)
            self.assertEqual([a.kind for a in evaluate_actions(thu_eve, s_stay, [manual_pass])], ["none"])

        for status in ("Cancelled", "Rejected"):
            inactive = make_rec("Evening Out Pass", dt(2027, 1, 1, 16, 0), dt(2027, 1, 1, 18, 0), status)
            self.assertEqual([a.kind for a in evaluate_actions(thu_eve, s_stay, [inactive])], ["gym_prompt"])

        # Ambiguous submission outcome blocks auto-retry
        s_review = default_state()
        s_review["gym"]["2026-12-29"] = {"status": "needs_review", "explicit_skip": False}
        self.assertEqual([a.kind for a in evaluate_actions(dt(2026, 12, 28, 20, 30), s_review, [])], ["none"])

        # Concurrent lock prevents simultaneous GUI/scheduler execution
        with tempfile.TemporaryDirectory() as tmpdir:
            lock_path = Path(tmpdir) / "outpass.lock"
            with file_lock(lock_path) as first:
                self.assertTrue(first)
                with file_lock(lock_path) as second:
                    self.assertFalse(second)

    def test_23_auth_failure_redaction_and_safe_handling(self) -> None:
        leaky = AuthError("Cookie: secret_session_token=abc123; Authorization: Bearer xyz789 expired")
        cleaned = sanitize_error(leaky)
        self.assertNotIn("secret_session_token=abc123", cleaned)
        self.assertNotIn("Bearer xyz789", cleaned)

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            auth_file = tmp / "auth.json"
            auth_file.write_text('{"cookies": [{"name": "sid", "value": "dummy"}]}', encoding="utf-8")
            cache_file = tmp / "portal_cache.json"
            store = StateStore(path=tmp / "state.json", legacy_history_path=tmp / "missing.json")
            now = dt(2026, 12, 28, 12, 0)

            save_portal_cache([], authenticated=False, last_error=cleaned, sync_path=cache_file, now=now)
            snap = build_dashboard_snapshot(
                store=store,
                settings=GatepassSettings(),
                cache_path=cache_file,
                auth_path=auth_file,
                now=now,
            )
            self.assertEqual(snap["auth"]["state"], "expired")
            # Real auth file preserved untouched
            self.assertTrue(auth_file.exists())
            self.assertIn("dummy", auth_file.read_text(encoding="utf-8"))
            # Notification throttling avoids spam
            state = store.load()
            self.assertTrue(store.should_notify(state, "auth_expired", AUTH_NOTIFY_COOLDOWN, now))
            store.mark_notified(state, "auth_expired", now, "expired")
            self.assertFalse(store.should_notify(state, "auth_expired", AUTH_NOTIFY_COOLDOWN, now + timedelta(hours=1)))

    def test_strict_time_validation_no_coercion(self) -> None:
        self.assertIsNotNone(GatepassSettings._strict_hm("15:40"))
        self.assertIsNotNone(GatepassSettings._strict_hm("08:00"))
        self.assertIsNone(GatepassSettings._strict_hm("25:99"))
        self.assertIsNone(GatepassSettings._strict_hm("15:60"))
        self.assertIsNone(GatepassSettings._strict_hm("15:"))
        self.assertIsNone(GatepassSettings._strict_hm("9"))
        self.assertIsNone(GatepassSettings._strict_hm(""))


if __name__ == "__main__":
    unittest.main()
