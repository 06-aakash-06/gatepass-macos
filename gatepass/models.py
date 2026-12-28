from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date, datetime, time, timedelta
from typing import Optional

from .config import (
    EVENING_PASS_EARLIEST,
    EVENING_PASS_LATEST,
    EVENING_PASS_MIN_ADVANCE,
    GYM_DEP_TIME,
    GYM_PASS_TYPE,
    GYM_PLACE,
    GYM_PURPOSE,
    GYM_RET_TIME,
    HOLIDAY_PASS_MAX_ADVANCE,
    HOLIDAY_SUBTYPES,
    IST,
    MULTI_DAY_PASS_MIN_ADVANCE,
    PASS_TYPES,
    WEEKEND_PASS_MON_CUTOFF,
)


@dataclass(frozen=True)
class PortalRecord:
    pass_type: str
    sub_type: Optional[str]
    departure: datetime  # tz-aware IST
    return_dt: datetime  # tz-aware IST
    status: str
    approvals: str = ""

    @property
    def base_type_lower(self) -> str:
        return self.pass_type.strip().lower()

    @property
    def status_lower(self) -> str:
        return self.status.strip().lower()


@dataclass(frozen=True)
class PassRequest:
    pass_type: str
    departure_date: date
    departure_time: time
    return_date: date
    return_time: time
    place: str
    purpose: str
    holiday_subtype: Optional[str] = None

    @property
    def departure_dt(self) -> datetime:
        return datetime.combine(self.departure_date, self.departure_time, tzinfo=IST)

    @property
    def return_dt(self) -> datetime:
        return datetime.combine(self.return_date, self.return_time, tzinfo=IST)

    def to_form_fields(self) -> dict[str, str]:
        return {
            "departureDate": self.departure_date.isoformat(),
            "departureTime": self.departure_time.strftime("%H:%M"),
            "returnDate": self.return_date.isoformat(),
            "returnTime": self.return_time.strftime("%H:%M"),
            "place": self.place.strip(),
            "purpose": self.purpose.strip(),
        }

    def to_dict(self) -> dict[str, str | None]:
        return {
            "pass_type": self.pass_type,
            "holiday_subtype": self.holiday_subtype,
            "departure_date": self.departure_date.isoformat(),
            "departure_time": self.departure_time.strftime("%H:%M"),
            "return_date": self.return_date.isoformat(),
            "return_time": self.return_time.strftime("%H:%M"),
            "place": self.place.strip(),
            "purpose": self.purpose.strip(),
        }

    @classmethod
    def gym_for_date(
        cls,
        target: date,
        *,
        departure_time: time = GYM_DEP_TIME,
        return_time: time = GYM_RET_TIME,
        place: str = GYM_PLACE,
        purpose: str = GYM_PURPOSE,
    ) -> PassRequest:
        return cls(
            pass_type=GYM_PASS_TYPE,
            departure_date=target,
            departure_time=departure_time,
            return_date=target,
            return_time=return_time,
            place=place,
            purpose=purpose,
        )

    def validate(self, now: datetime) -> list[str]:
        """Validate request against observed portal rules."""
        errors: list[str] = []
        now_ist = now.astimezone(IST) if now.tzinfo else now.replace(tzinfo=IST)

        if self.pass_type not in PASS_TYPES:
            errors.append(f"Unsupported pass type: {self.pass_type}")
            return errors

        if not self.place.strip():
            errors.append("Destination / Place is required.")
        if not self.purpose.strip():
            errors.append("Purpose is required.")

        dep = self.departure_dt
        ret = self.return_dt

        if ret <= dep:
            errors.append("Return date/time must be after departure date/time.")

        if self.pass_type == "Evening Out Pass":
            if self.departure_date != self.return_date:
                errors.append("Evening Out Pass must start and return on the same day.")
            if not (EVENING_PASS_EARLIEST <= self.departure_time <= EVENING_PASS_LATEST):
                errors.append("Evening Out Pass departure must be between 15:40 and 21:30.")
            if not (EVENING_PASS_EARLIEST <= self.return_time <= EVENING_PASS_LATEST):
                errors.append("Evening Out Pass return must be between 15:40 and 21:30.")
            if dep - now_ist < EVENING_PASS_MIN_ADVANCE:
                errors.append("Evening Out Pass requires at least 4 hours advance notice.")

        elif self.pass_type == "Working Day Pass":
            if dep - now_ist < MULTI_DAY_PASS_MIN_ADVANCE:
                errors.append("Working Day Pass requires at least 12 hours advance notice.")

        elif self.pass_type == "Weekend Pass":
            wd = self.departure_date.weekday()
            if wd == 4:
                if self.departure_time < EVENING_PASS_EARLIEST:
                    errors.append("Weekend Pass Friday departure must be at or after 15:40.")
            elif wd not in (5, 6):
                errors.append("Weekend Pass departure must be Friday (after 15:40), Saturday, or Sunday.")

            # Return must be before the Monday 08:00 AM following departure
            days_until_mon = (7 - wd) if wd != 0 else 0
            monday_cutoff = datetime.combine(
                self.departure_date + timedelta(days=days_until_mon),
                WEEKEND_PASS_MON_CUTOFF,
                tzinfo=IST,
            )
            if ret >= monday_cutoff:
                errors.append("Weekend Pass return must be before Monday 08:00 AM.")
            if dep - now_ist < MULTI_DAY_PASS_MIN_ADVANCE:
                errors.append("Weekend Pass requires at least 12 hours advance notice.")

        elif self.pass_type == "Holiday Pass":
            if not self.holiday_subtype or self.holiday_subtype not in HOLIDAY_SUBTYPES:
                errors.append("Holiday Pass sub-type is required (Study Holiday, Semester Break, or Declared Holiday).")
            if dep - now_ist < MULTI_DAY_PASS_MIN_ADVANCE:
                errors.append("Holiday Pass requires at least 12 hours advance notice.")
            if dep - now_ist > HOLIDAY_PASS_MAX_ADVANCE:
                errors.append("Holiday Pass cannot be requested more than 7 days in advance.")

        return errors


@dataclass
class SubmissionOutcome:
    status: str  # "submitted" | "needs_review" | "dry_run" | "aborted"
    request_id: Optional[str] = None
    reconciled: bool = False
    message: str = ""
    details: dict[str, object] = field(default_factory=dict)
