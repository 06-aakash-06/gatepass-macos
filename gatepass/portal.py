from __future__ import annotations

import json
import re
from datetime import datetime
from typing import Any, Callable, Optional

from playwright.sync_api import BrowserContext, Page, TimeoutError as PlaywrightTimeoutError
from playwright.sync_api import expect, sync_playwright

from .config import (
    AUTH_PATH,
    DASHBOARD_URL,
    EXPECTED_TABLE_HEADERS,
    IST,
    PORTAL_DATE_FORMAT,
    SESSION_URL,
)
from .models import PassRequest, PortalRecord, SubmissionOutcome
from .scheduler import find_overlapping_records


class AuthError(RuntimeError):
    """Authentication missing or expired."""


class NetworkError(RuntimeError):
    """Temporary network/connectivity failure."""


class PortalParseError(RuntimeError):
    """Portal structure/data could not be parsed reliably."""


_COOKIE_RE = re.compile(r"(cookie|set-cookie|authorization|session-token|csrf-token)\s*[:=][^\n]*", re.IGNORECASE)


def sanitize_error(err: BaseException | str) -> str:
    """Strip cookies, auth headers, and session tokens before logging or displaying errors."""
    text = str(err)
    lines = []
    for line in text.splitlines():
        if _COOKIE_RE.search(line):
            lines.append("[redacted auth header]")
        else:
            lines.append(line)
    # Keep concise to avoid dumping giant call logs
    return "\n".join(lines[:6]).strip()


def _is_network_error(err: BaseException) -> bool:
    msg = str(err).lower()
    return any(
        token in msg
        for token in (
            "enotfound",
            "err_name_not_resolved",
            "err_internet_disconnected",
            "err_network_changed",
            "err_connection_",
            "econnrefused",
            "econnreset",
            "timed out",
            "timeout",
            "network is unreachable",
        )
    )


def parse_portal_datetime(raw: str) -> datetime:
    cleaned = " ".join(raw.strip().split())
    try:
        dt = datetime.strptime(cleaned, PORTAL_DATE_FORMAT)
    except ValueError as exc:
        raise PortalParseError(f"Unrecognized portal date format: {cleaned!r}") from exc
    return dt.replace(tzinfo=IST)


def parse_portal_type(raw: str) -> tuple[str, Optional[str]]:
    lines = [line.strip() for line in raw.splitlines() if line.strip()]
    if not lines:
        raise PortalParseError("Empty pass type cell in portal table.")
    pass_type = lines[0]
    sub_type = lines[1] if len(lines) > 1 else None
    return pass_type, sub_type


def parse_table_rows_data(headers: list[str], rows_cells: list[list[str]]) -> list[PortalRecord]:
    """Pure parser for unit testing and Playwright extraction."""
    normalized_headers = [h.strip() for h in headers]
    if normalized_headers != EXPECTED_TABLE_HEADERS:
        raise PortalParseError(f"Unexpected table headings: {normalized_headers}")

    records: list[PortalRecord] = []
    for idx, cells in enumerate(rows_cells):
        # Empty-state row (single merged cell like "No requests found")
        if len(cells) == 1 and any(
            phrase in cells[0].lower() for phrase in ("no request", "no record", "no pass", "no outpass", "empty")
        ):
            continue
        if len(cells) != 6:
            raise PortalParseError(f"Unexpected table structure at row {idx}: {len(cells)} columns")

        raw_type, raw_dep, raw_ret, raw_status, raw_approvals, _ = cells
        pass_type, sub_type = parse_portal_type(raw_type)
        dep = parse_portal_datetime(raw_dep)
        ret = parse_portal_datetime(raw_ret)
        status = raw_status.strip()
        if not status:
            raise PortalParseError(f"Empty status at row {idx}")
        records.append(
            PortalRecord(
                pass_type=pass_type,
                sub_type=sub_type,
                departure=dep,
                return_dt=ret,
                status=status,
                approvals=raw_approvals.strip(),
            )
        )
    return records


def parse_flight_response(body: str) -> Optional[dict[str, Any]]:
    """Parse Next.js Server Action Flight payload for a JSON object containing 'success'."""
    for line in body.splitlines():
        _, sep, payload = line.partition(":")
        if not sep:
            continue
        try:
            data = json.loads(payload)
        except json.JSONDecodeError:
            continue
        if isinstance(data, dict) and "success" in data:
            return data
    return None


def _extract_current_page_rows(page: Page) -> tuple[list[str], list[list[str]]]:
    table = page.locator("table").first
    try:
        table.wait_for(timeout=15000)
    except PlaywrightTimeoutError as exc:
        raise PortalParseError("Outpass table did not appear on dashboard.") from exc

    headers = table.locator("thead th").all_inner_texts()
    rows = table.locator("tbody tr").all()
    rows_cells = [row.locator("td").all_inner_texts() for row in rows]
    return headers, rows_cells


def fetch_all_records(page: Page, max_pages: int = 20) -> list[PortalRecord]:
    """Fetch and parse all records across paginated dashboard tables, failing safely on errors."""
    all_records: list[PortalRecord] = []
    seen_signatures: set[tuple[str, str, str, str, str]] = set()

    for _ in range(max_pages):
        headers, rows_cells = _extract_current_page_rows(page)
        page_records = parse_table_rows_data(headers, rows_cells)
        added_this_page = 0
        for rec in page_records:
            sig = (
                rec.pass_type,
                rec.sub_type or "",
                rec.departure.isoformat(),
                rec.return_dt.isoformat(),
                rec.status,
            )
            if sig not in seen_signatures:
                seen_signatures.add(sig)
                all_records.append(rec)
                added_this_page += 1

        # Handle pagination if portal ever introduces a Next button
        next_btn = page.locator(
            'nav[aria-label*="pag" i] button:has-text("Next"), '
            'button[aria-label*="next page" i]'
        ).first
        if next_btn.count() == 0:
            break
        if next_btn.is_disabled() or next_btn.get_attribute("aria-disabled") == "true":
            break
        if added_this_page == 0:
            break

        next_btn.click()
        page.wait_for_timeout(400)

    return all_records


def _select_combobox_option(page: Page, label: str, option_text: str) -> None:
    combo = page.get_by_label(label, exact=True)
    if combo.count() == 0:
        # Fallback to positional combobox inside dialog
        combo = page.locator('[role="dialog"]').get_by_role("combobox").first
    combo.click()
    page.get_by_role("option", name=option_text, exact=True).click()


def fill_request_form(page: Page, request: PassRequest) -> None:
    """Open New Request dialog, fill all fields for the selected pass type, and verify values."""
    # Ensure dashboard table is loaded & page is hydrated before clicking New Request
    page.locator("table").first.wait_for(timeout=15000)
    new_req_btn = page.get_by_role("button", name="New Request", exact=True)
    new_req_btn.wait_for(state="visible", timeout=10000)
    new_req_btn.click()

    dialog = page.locator('[role="dialog"]').first
    try:
        dialog.wait_for(state="visible", timeout=5000)
    except PlaywrightTimeoutError:
        # Retry click once in case hydration finished right after first click
        new_req_btn.click()
        dialog.wait_for(state="visible", timeout=10000)

    _select_combobox_option(page, "Pass Type", request.pass_type)

    if request.pass_type == "Holiday Pass":
        if not request.holiday_subtype:
            raise ValueError("Holiday Pass requires a holiday_subtype.")
        _select_combobox_option(page, "Holiday Pass Type", request.holiday_subtype)

    fields = request.to_form_fields()
    return_date_input = page.locator('input[name="returnDate"]')

    for name in ("departureDate", "departureTime", "returnDate", "returnTime", "place", "purpose"):
        locator = page.locator(f'input[name="{name}"]')
        if name == "returnDate":
            # Evening Out Pass auto-fills returnDate and marks it readOnly/disabled.
            is_readonly = locator.evaluate("el => Boolean(el.readOnly || el.disabled)")
            if is_readonly:
                continue
        locator.fill(fields[name])

    # Verify every field matches expected value (including auto-filled returnDate)
    for name, expected in fields.items():
        expect(page.locator(f'input[name="{name}"]')).to_have_value(expected, timeout=5000)

    # Extra sanity check on returnDate for Evening Out Pass
    if request.pass_type == "Evening Out Pass":
        expect(return_date_input).to_have_value(request.departure_date.isoformat(), timeout=5000)


class PortalClient:
    """Managed headless Playwright session with optional hard mutation-blocking for dry-runs."""

    def __init__(self, allow_mutations: bool = False) -> None:
        self.allow_mutations = allow_mutations
        self._pw = None
        self._browser = None
        self.context: Optional[BrowserContext] = None
        self.page: Optional[Page] = None

    def __enter__(self) -> PortalClient:
        if not AUTH_PATH.exists():
            raise AuthError("Authentication file missing. Run login.py to sign in.")

        self._pw = sync_playwright().start()
        try:
            self._browser = self._pw.chromium.launch(headless=True)
            self.context = self._browser.new_context(storage_state=str(AUTH_PATH))

            # Block analytics and block ALL non-GET requests during dry-run.
            def _route_handler(route):
                url = route.request.url
                if "google-analytics.com" in url or "google.com/g/collect" in url:
                    route.abort()
                    return
                if not self.allow_mutations and route.request.method != "GET":
                    route.abort()
                    return
                route.continue_()

            self.context.route("**/*", _route_handler)

            self.verify_session()
            self.page = self.context.new_page()
            self.goto_dashboard()
            return self
        except (AuthError, PortalParseError):
            self.__exit__(None, None, None)
            raise
        except Exception as exc:
            self.__exit__(None, None, None)
            if _is_network_error(exc):
                raise NetworkError(f"Network error accessing portal: {sanitize_error(exc)}") from exc
            raise PortalParseError(f"Portal initialization failed: {sanitize_error(exc)}") from exc

    def __exit__(self, exc_type, exc, tb) -> None:
        try:
            if self._browser:
                self._browser.close()
        finally:
            if self._pw:
                self._pw.stop()

    def verify_session(self) -> None:
        assert self.context is not None
        try:
            resp = self.context.request.get(SESSION_URL, timeout=15000)
        except Exception as exc:
            if _is_network_error(exc):
                raise NetworkError(f"Unable to reach portal session endpoint: {sanitize_error(exc)}") from exc
            raise PortalParseError(f"Session check failed: {sanitize_error(exc)}") from exc

        if not resp.ok:
            raise AuthError(f"Session check returned HTTP {resp.status}. Run login.py.")
        try:
            data = resp.json()
        except Exception as exc:
            raise AuthError("Session check did not return valid JSON. Run login.py.") from exc
        if not isinstance(data, dict) or not data.get("user"):
            raise AuthError("Session expired. Run login.py to renew authentication.")

    def goto_dashboard(self) -> None:
        assert self.page is not None
        try:
            self.page.goto(DASHBOARD_URL, wait_until="networkidle", timeout=30000)
        except Exception as exc:
            if _is_network_error(exc):
                raise NetworkError(f"Unable to load dashboard: {sanitize_error(exc)}") from exc
            raise PortalParseError(f"Dashboard load failed: {sanitize_error(exc)}") from exc

        if "/login" in self.page.url:
            raise AuthError("Redirected to login page. Session expired — run login.py.")

    def get_records(self, reload_first: bool = False) -> list[PortalRecord]:
        assert self.page is not None
        if reload_first:
            self.goto_dashboard()
        return fetch_all_records(self.page)

    def submit_request(
        self,
        request: PassRequest,
        now_fn: Callable[[], datetime],
        before_submit_hook: Optional[Callable[[], None]] = None,
    ) -> SubmissionOutcome:
        """Validate, recheck portal overlaps, fill form, and (if allow_mutations) submit safely."""
        assert self.page is not None
        now = now_fn()
        errors = request.validate(now)
        if errors:
            return SubmissionOutcome(status="aborted", message="; ".join(errors))

        # Recheck overlaps right before submission
        records = self.get_records(reload_first=True)
        conflicts = find_overlapping_records(records, request.departure_dt, request.return_dt, blocking_only=True)
        if conflicts:
            return SubmissionOutcome(
                status="aborted",
                message=f"Overlapping request now exists ({conflicts[0].pass_type}, {conflicts[0].status}).",
            )

        fill_request_form(self.page, request)

        if not self.allow_mutations:
            return SubmissionOutcome(
                status="dry_run",
                message="DRY RUN: Form filled and verified; nothing submitted.",
            )

        # Record submission_pending atomically BEFORE clicking submit
        if before_submit_hook is not None:
            before_submit_hook()

        try:
            with self.page.expect_response(
                lambda r: (
                    r.request.method == "POST"
                    and "/dashboard/request" in r.url
                    and "text/x-component" in r.headers.get("content-type", "")
                ),
                timeout=30000,
            ) as response_info:
                self.page.get_by_role("button", name="Submit Request", exact=True).click()
            response = response_info.value
            body = response.text()
        except Exception as exc:
            return SubmissionOutcome(
                status="needs_review",
                message=f"Submission outcome uncertain: {sanitize_error(exc)}",
            )

        result = parse_flight_response(body)
        if response.ok and result and result.get("success") is True and result.get("id"):
            request_id = str(result["id"])
            # Best-effort reconciliation against dashboard
            reconciled = False
            try:
                updated = self.get_records(reload_first=True)
                matches = find_overlapping_records(
                    updated, request.departure_dt, request.return_dt, blocking_only=True
                )
                reconciled = len(matches) > 0
            except Exception:
                reconciled = False
            return SubmissionOutcome(
                status="submitted",
                request_id=request_id,
                reconciled=reconciled,
                message=f"Outpass created ({request_id}).",
            )

        return SubmissionOutcome(
            status="needs_review",
            message="Server response did not confirm success with a request ID. Check portal manually.",
        )
