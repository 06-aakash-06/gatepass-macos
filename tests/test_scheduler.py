from __future__ import annotations

import json
import tempfile
import unittest
from datetime import date, datetime, time, timedelta
from pathlib import Path

from gatepass.config import AUTH_NOTIFY_COOLDOWN, IST
from gatepass.models import PassRequest, PortalRecord
from gatepass.scheduler import (
    evaluate_actions,
    find_active_home_trip,
    find_overlapping_records,
    get_gym_target_for_now,
    get_weekend_planning_friday,
    gym_advance_valid,
    intervals_overlap,
    is_deferred,
    reconcile_state,
    record_deferral,
    upcoming_friday_for,
)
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


class TestGymAndWindowScheduling(unittest.TestCase):
    def test_sunday_evening_prepares_monday_gym(self) -> None:
        # 2026-12-27 is Sunday 20:15 IST -> Monday 2026-12-28
        now = dt(2026, 12, 27, 20, 15)
        self.assertEqual(get_gym_target_for_now(now), date(2026, 12, 28))
        actions = evaluate_actions(now, default_state(), [])
        self.assertEqual(len(actions), 1)
        self.assertEqual(actions[0].kind, "gym_prompt")
        self.assertEqual(actions[0].target_date, date(2026, 12, 28))

    def test_mon_to_thu_regular_gym_evening_and_morning(self) -> None:
        # Mon morning -> Mon; Mon evening -> Tue; Tue evening -> Wed; Wed evening -> Thu
        cases = [
            (dt(2026, 12, 28, 7, 0), date(2026, 12, 28)),   # Mon morning
            (dt(2026, 12, 28, 20, 0), date(2026, 12, 29)),  # Mon night -> Tue
            (dt(2026, 12, 29, 9, 30), date(2026, 12, 29)),  # Tue morning
            (dt(2026, 12, 29, 23, 45), date(2026, 12, 30)), # Tue night -> Wed
            (dt(2026, 12, 30, 11, 29), date(2026, 12, 30)), # Wed morning
            (dt(2026, 12, 30, 21, 0), date(2026, 12, 31)),  # Wed night -> Thu
        ]
        for now, expected in cases:
            self.assertEqual(get_gym_target_for_now(now), expected, f"Failed for {now}")

    def test_saturday_and_sunday_gym_never_prompted(self) -> None:
        # Fri evening -> Sat (None); Sat morning -> Sat (None); Sat night -> Sun (None); Sun morning -> Sun (None)
        for now in (
            dt(2027, 1, 1, 21, 0),
            dt(2027, 1, 2, 8, 0),
            dt(2027, 1, 2, 21, 0),
            dt(2027, 1, 3, 8, 0),
        ):
            self.assertIsNone(get_gym_target_for_now(now), f"Should be None for {now}")

    def test_outside_windows_returns_none(self) -> None:
        for now in (
            dt(2026, 12, 28, 5, 59),
            dt(2026, 12, 28, 11, 30),
            dt(2026, 12, 28, 15, 0),
            dt(2026, 12, 28, 19, 59),
        ):
            self.assertIsNone(get_gym_target_for_now(now))

    def test_month_and_year_boundary(self) -> None:
        # Thursday 2026-12-31 21:00 -> Friday 2027-01-01
        now = dt(2026, 12, 31, 21, 0)
        self.assertEqual(get_gym_target_for_now(now), date(2027, 1, 1))
        self.assertEqual(get_weekend_planning_friday(now), date(2027, 1, 1))

        # Sunday 2027-01-31 20:30 -> Monday 2027-02-01
        now2 = dt(2027, 1, 31, 20, 30)
        self.assertEqual(get_gym_target_for_now(now2), date(2027, 2, 1))

    def test_four_hour_advance_cutoff(self) -> None:
        target = date(2026, 12, 28)
        self.assertTrue(gym_advance_valid(target, dt(2026, 12, 28, 11, 40)))
        self.assertFalse(gym_advance_valid(target, dt(2026, 12, 28, 11, 41)))
        req = PassRequest.gym_for_date(target)
        self.assertEqual(req.validate(dt(2026, 12, 28, 11, 40)), [])
        self.assertTrue(req.validate(dt(2026, 12, 28, 11, 41)))


class TestWeekendAndFridayGym(unittest.TestCase):
    def test_wednesday_evening_both_gym_and_weekend_independent(self) -> None:
        # Wed 2026-12-30 20:30 -> Thursday gym (2026-12-31) AND weekend plan (Fri 2027-01-01)
        now = dt(2026, 12, 30, 20, 30)
        actions = evaluate_actions(now, default_state(), [])
        kinds = {a.kind for a in actions}
        self.assertEqual(kinds, {"weekend_plan", "gym_prompt"})

        # Skipping Thursday gym does NOT suppress Wednesday weekend planning
        state = default_state()
        state["gym"]["2026-12-31"] = {"status": "skipped", "explicit_skip": True}
        actions2 = evaluate_actions(now, state, [])
        self.assertEqual([a.kind for a in actions2], ["weekend_plan"])

        # Deciding weekend does NOT suppress Thursday gym
        state2 = default_state()
        state2["weekend"]["2027-01-01"] = {"decision": "going_home", "status": "decided"}
        actions3 = evaluate_actions(now, state2, [])
        self.assertEqual([a.kind for a in actions3], ["gym_prompt"])
        self.assertEqual(actions3[0].target_date, date(2026, 12, 31))

    def test_thursday_fallback_and_friday_gym_when_staying(self) -> None:
        now_thu_eve = dt(2026, 12, 31, 20, 30)
        # Weekend unknown -> asks weekend FIRST, does NOT immediately prompt Friday gym
        actions = evaluate_actions(now_thu_eve, default_state(), [])
        self.assertEqual([a.kind for a in actions], ["weekend_plan"])
        self.assertEqual(actions[0].friday_date, date(2027, 1, 1))

        # Staying in hostel -> offers Friday gym on Thursday night
        state = default_state()
        state["weekend"]["2027-01-01"] = {"decision": "staying", "status": "decided"}
        actions_stay = evaluate_actions(now_thu_eve, state, [])
        self.assertEqual([a.kind for a in actions_stay], ["gym_prompt"])
        self.assertEqual(actions_stay[0].target_date, date(2027, 1, 1))

        # Friday morning fallback works too
        now_fri_am = dt(2027, 1, 1, 7, 30)
        actions_fri = evaluate_actions(now_fri_am, state, [])
        self.assertEqual([a.kind for a in actions_fri], ["gym_prompt"])
        self.assertEqual(actions_fri[0].target_date, date(2027, 1, 1))

    def test_going_home_suppresses_friday_gym(self) -> None:
        state = default_state()
        state["weekend"]["2027-01-01"] = {"decision": "going_home", "status": "decided"}
        actions = evaluate_actions(dt(2026, 12, 31, 20, 30), state, [])
        self.assertEqual(actions[0].kind, "none")

    def test_friday_morning_unknown_weekend_asks_weekend_first(self) -> None:
        now = dt(2027, 1, 1, 8, 0)
        actions = evaluate_actions(now, default_state(), [])
        self.assertEqual([a.kind for a in actions], ["weekend_plan"])

    def test_manual_home_pass_suppresses_weekend_and_friday_gym(self) -> None:
        fri = date(2027, 1, 1)
        for ptype in ("Working Day Pass", "Weekend Pass", "Holiday Pass"):
            rec = make_rec(ptype, dt(2027, 1, 1, 14, 0), dt(2027, 1, 4, 8, 0), "Approved")
            self.assertIsNotNone(find_active_home_trip([rec], fri))
            actions = evaluate_actions(dt(2026, 12, 30, 20, 30), default_state(), [rec])
            # Only Thursday gym should be prompted, NOT weekend_plan
            self.assertEqual([a.kind for a in actions], ["gym_prompt"])
            self.assertEqual(actions[0].target_date, date(2026, 12, 31))

            actions_thu = evaluate_actions(dt(2026, 12, 31, 20, 30), default_state(), [rec])
            self.assertEqual(actions_thu[0].kind, "none")

    def test_short_friday_pass_not_classified_as_home_trip(self) -> None:
        fri = date(2027, 1, 1)
        short_fri = make_rec("Working Day Pass", dt(2027, 1, 1, 8, 0), dt(2027, 1, 1, 18, 0), "Approved")
        self.assertIsNone(find_active_home_trip([short_fri], fri))

        # Still asks weekend planning on Wed evening!
        actions = evaluate_actions(dt(2026, 12, 30, 20, 30), default_state(), [short_fri])
        self.assertIn("weekend_plan", [a.kind for a in actions])

        # Still suppresses Friday gym overlap because short pass overlaps 15:40-21:29!
        state = default_state()
        state["weekend"]["2027-01-01"] = {"decision": "staying", "status": "decided"}
        actions_thu = evaluate_actions(dt(2026, 12, 31, 20, 30), state, [short_fri])
        self.assertEqual(actions_thu[0].kind, "none")
        self.assertTrue(actions_thu[0].conflicts)

    def test_cancelled_home_pass_reopens_weekend_and_friday_gym(self) -> None:
        now = dt(2026, 12, 31, 20, 30)
        state = default_state()
        state["weekend"]["2027-01-01"] = {
            "decision": "going_home",
            "status": "submitted",
            "source": "home_pass_submitted",
            "portal_home_detected": True,
        }
        cancelled = make_rec("Working Day Pass", dt(2027, 1, 1, 14, 0), dt(2027, 1, 4, 8, 0), "Cancelled")
        notes = reconcile_state(state, [cancelled], now)
        self.assertTrue(notes)
        self.assertEqual(state["weekend"]["2027-01-01"]["decision"], "unknown")
        actions = evaluate_actions(now, state, [cancelled])
        self.assertEqual([a.kind for a in actions], ["weekend_plan"])


class TestOverlapsStatusesAndReconciliation(unittest.TestCase):
    def test_status_rules_and_interval_overlaps(self) -> None:
        start = dt(2026, 12, 28, 15, 40)
        end = dt(2026, 12, 28, 21, 29)
        recs = [
            make_rec("Evening Out Pass", dt(2026, 12, 28, 15, 40), dt(2026, 12, 28, 21, 29), "Cancelled"),
            make_rec("Evening Out Pass", dt(2026, 12, 28, 15, 40), dt(2026, 12, 28, 21, 29), "Rejected"),
            make_rec("Evening Out Pass", dt(2026, 12, 28, 8, 0), dt(2026, 12, 28, 15, 40), "Approved"),  # touching edge
            make_rec("Evening Out Pass", dt(2026, 12, 28, 21, 29), dt(2026, 12, 28, 22, 0), "Approved"),  # touching edge
        ]
        self.assertEqual(find_overlapping_records(recs, start, end), [])

        # Pending, Approved, and Unknown status DO block
        for blocking_status in ("Pending", "Approved", "Under Review"):
            rec = make_rec("Working Day Pass", dt(2026, 12, 27, 10, 0), dt(2026, 12, 29, 8, 0), blocking_status)
            self.assertEqual(len(find_overlapping_records([rec], start, end)), 1)

        self.assertFalse(intervals_overlap(start, end, dt(2026, 12, 28, 21, 29), dt(2026, 12, 28, 23, 0)))

    def test_reconcile_reopens_cancelled_submission_but_preserves_explicit_skip(self) -> None:
        now = dt(2026, 12, 28, 8, 0)
        state = default_state()
        state["gym"]["2026-12-28"] = {"status": "submitted", "explicit_skip": False, "portal_confirmed": True}
        state["gym"]["2026-12-29"] = {"status": "skipped", "explicit_skip": True}

        cancelled = make_rec("Evening Out Pass", dt(2026, 12, 28, 15, 40), dt(2026, 12, 28, 21, 29), "Cancelled")
        reconcile_state(state, [cancelled], now)

        self.assertEqual(state["gym"]["2026-12-28"]["status"], "reopened")
        self.assertEqual(state["gym"]["2026-12-29"]["status"], "skipped")
        self.assertTrue(state["gym"]["2026-12-29"]["explicit_skip"])

    def test_needs_review_blocks_auto_retry_when_missing(self) -> None:
        now = dt(2026, 12, 28, 8, 0)
        state = default_state()
        state["gym"]["2026-12-28"] = {"status": "needs_review", "explicit_skip": False}
        reconcile_state(state, [], now)
        self.assertEqual(state["gym"]["2026-12-28"]["status"], "needs_review")
        actions = evaluate_actions(now, state, [])
        self.assertEqual(actions[0].kind, "none")

    def test_deferral_sixty_minutes(self) -> None:
        now = dt(2026, 12, 28, 7, 0)
        entry = record_deferral({}, now, reason="later")
        self.assertTrue(is_deferred(entry, now + timedelta(minutes=15)))
        self.assertTrue(is_deferred(entry, now + timedelta(minutes=59)))
        self.assertFalse(is_deferred(entry, now + timedelta(minutes=60)))


class TestPersistenceLockingAndMigration(unittest.TestCase):
    def test_persistence_across_restarts_and_history_migration(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            legacy = tmp / "history.json"
            state_file = tmp / "state.json"
            legacy.write_text(
                json.dumps(
                    {
                        "2026-12-28": {
                            "status": "skipped",
                            "timestamp": "2026-12-28T09:05:39.014312+05:30",
                        }
                    }
                ),
                encoding="utf-8",
            )
            store = StateStore(path=state_file, legacy_history_path=legacy)
            state = store.load()
            self.assertEqual(state["gym"]["2026-12-28"]["status"], "skipped")
            self.assertTrue(state["gym"]["2026-12-28"]["explicit_skip"])

            # Persist weekend decision and reload (simulating restart)
            state["weekend"]["2027-01-01"] = {"decision": "staying", "status": "decided"}
            store.save(state)

            store2 = StateStore(path=state_file, legacy_history_path=legacy)
            reloaded = store2.load()
            self.assertEqual(reloaded["weekend"]["2027-01-01"]["decision"], "staying")

            # Auth notification throttling
            now = dt(2026, 12, 28, 8, 0)
            self.assertTrue(store2.should_notify(reloaded, "auth_expired", AUTH_NOTIFY_COOLDOWN, now))
            store2.mark_notified(reloaded, "auth_expired", now, "expired")
            self.assertFalse(
                store2.should_notify(reloaded, "auth_expired", AUTH_NOTIFY_COOLDOWN, now + timedelta(hours=2))
            )
            self.assertTrue(
                store2.should_notify(reloaded, "auth_expired", AUTH_NOTIFY_COOLDOWN, now + timedelta(hours=6))
            )

    def test_concurrent_file_lock_prevention(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            lock_path = Path(tmpdir) / "test.lock"
            with file_lock(lock_path) as first:
                self.assertTrue(first)
                with file_lock(lock_path) as second:
                    self.assertFalse(second)
            with file_lock(lock_path) as third:
                self.assertTrue(third)

    def test_pass_request_validation_per_type(self) -> None:
        now = dt(2026, 12, 30, 20, 0)
        # Valid Working Day Pass Fri -> Mon 08:00
        wd = PassRequest("Working Day Pass", date(2027, 1, 1), time(14, 0), date(2027, 1, 4), time(8, 0), "Home", "Going home")
        self.assertEqual(wd.validate(now), [])

        # Weekend Pass returning Monday 08:00 violates "before Monday 8:00 AM"
        wk_bad = PassRequest("Weekend Pass", date(2027, 1, 1), time(16, 0), date(2027, 1, 4), time(8, 0), "Home", "Going home")
        self.assertTrue(wk_bad.validate(now))
        wk_ok = PassRequest("Weekend Pass", date(2027, 1, 1), time(16, 0), date(2027, 1, 4), time(7, 30), "Home", "Going home")
        self.assertEqual(wk_ok.validate(now), [])

        # Holiday Pass requires subtype and <= 7 days advance
        hol_no_sub = PassRequest("Holiday Pass", date(2027, 1, 2), time(9, 0), date(2027, 1, 5), time(18, 0), "Home", "Break")
        self.assertTrue(hol_no_sub.validate(now))
        hol_far = PassRequest("Holiday Pass", date(2027, 1, 10), time(9, 0), date(2027, 1, 12), time(18, 0), "Home", "Break", "Study Holiday")
        self.assertTrue(hol_far.validate(now))
        hol_ok = PassRequest("Holiday Pass", date(2027, 1, 2), time(9, 0), date(2027, 1, 5), time(18, 0), "Home", "Break", "Study Holiday")
        self.assertEqual(hol_ok.validate(now), [])

    def test_upcoming_friday_for(self) -> None:
        self.assertEqual(upcoming_friday_for(date(2026, 12, 28)), date(2027, 1, 1))
        self.assertEqual(upcoming_friday_for(date(2026, 12, 30)), date(2027, 1, 1))
        self.assertEqual(upcoming_friday_for(date(2027, 1, 1)), date(2027, 1, 1))
        self.assertEqual(upcoming_friday_for(date(2027, 1, 2)), date(2027, 1, 8))


if __name__ == "__main__":
    unittest.main()
