from __future__ import annotations

import unittest

from gatepass.config import EXPECTED_TABLE_HEADERS
from gatepass.portal import (
    PortalParseError,
    parse_flight_response,
    parse_portal_datetime,
    parse_portal_type,
    parse_table_rows_data,
    sanitize_error,
)


class TestPortalParsing(unittest.TestCase):
    def test_parse_table_rows_including_holiday_subtype(self) -> None:
        rows = [
            ["Evening Out Pass", "28 Dec 2026, 03:40 PM", "28 Dec 2026, 09:29 PM", "Cancelled", "Hostel", ""],
            ["Holiday Pass\nDeclared Holiday", "01 Jan 2027, 09:00 AM", "04 Jan 2027, 08:00 AM", "Approved", "Mentor", ""],
        ]
        recs = parse_table_rows_data(EXPECTED_TABLE_HEADERS, rows)
        self.assertEqual(len(recs), 2)
        self.assertEqual(recs[0].pass_type, "Evening Out Pass")
        self.assertIsNone(recs[0].sub_type)
        self.assertEqual(recs[1].pass_type, "Holiday Pass")
        self.assertEqual(recs[1].sub_type, "Declared Holiday")
        self.assertEqual(recs[1].departure.year, 2027)

    def test_empty_state_row_allowed(self) -> None:
        recs = parse_table_rows_data(EXPECTED_TABLE_HEADERS, [["No requests found."]])
        self.assertEqual(recs, [])

    def test_bad_headers_and_bad_rows_fail_safely(self) -> None:
        with self.assertRaises(PortalParseError):
            parse_table_rows_data(["Wrong"], [])
        with self.assertRaises(PortalParseError):
            parse_table_rows_data(EXPECTED_TABLE_HEADERS, [["a", "b"]])
        with self.assertRaises(PortalParseError):
            parse_portal_datetime("not a date")
        with self.assertRaises(PortalParseError):
            parse_portal_type("   ")

    def test_parse_flight_response(self) -> None:
        sample = '0:{"a":"$@1","f":"","b":"abc","q":"","i":false}\n1:{"success":true,"id":"req_123"}\n'
        parsed = parse_flight_response(sample)
        self.assertEqual(parsed, {"success": True, "id": "req_123"})

        fail_sample = '0:{"a":"$@1"}\n1:{"error":"Validation failed"}\n'
        self.assertIsNone(parse_flight_response(fail_sample))

    def test_sanitize_error_redacts_cookies(self) -> None:
        raw = "Network error\n  - cookie: authjs.session-token=secret-value\n  - accept: */*"
        cleaned = sanitize_error(raw)
        self.assertNotIn("secret-value", cleaned)
        self.assertIn("[redacted auth header]", cleaned)


if __name__ == "__main__":
    unittest.main()
