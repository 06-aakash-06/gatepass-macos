import AppKit
import Foundation
import SwiftUI

// MARK: - Design System (Raycast-inspired, restrained deep crimson)

enum GPTheme {
    /// Adaptive deep crimson accent (rich burgundy in Light, warm luminous crimson in Dark)
    static let crimson = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(red: 0.84, green: 0.27, blue: 0.37, alpha: 1.0)
            : NSColor(red: 0.56, green: 0.11, blue: 0.19, alpha: 1.0)
    })

    static let crimsonSoft = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(red: 0.84, green: 0.27, blue: 0.37, alpha: 0.18)
            : NSColor(red: 0.56, green: 0.11, blue: 0.19, alpha: 0.10)
    })

    static let hairline = Color.primary.opacity(0.08)
    static let cardFill = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.055)
            : NSColor.black.withAlphaComponent(0.032)
    })
    static let cardFillElevated = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.085)
            : NSColor.white.withAlphaComponent(0.86)
    })

    static let success = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(red: 0.30, green: 0.78, blue: 0.50, alpha: 1.0)
            : NSColor(red: 0.12, green: 0.52, blue: 0.31, alpha: 1.0)
    })

    static let warning = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(red: 0.95, green: 0.68, blue: 0.24, alpha: 1.0)
            : NSColor(red: 0.72, green: 0.44, blue: 0.04, alpha: 1.0)
    })
}

// MARK: - Reusable Components

struct GPBadge: View {
    let text: String
    var color: Color = GPTheme.crimson
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon = systemImage {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
            }
            Text(text)
                .font(.system(size: 9.5, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(0.14))
        .overlay(
            Capsule().strokeBorder(color.opacity(0.22), lineWidth: 0.5)
        )
        .clipShape(Capsule())
    }
}

struct GPCard<Content: View>: View {
    var elevated: Bool = false
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(elevated ? GPTheme.cardFillElevated : GPTheme.cardFill)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(GPTheme.hairline, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

final class HoverBox: ObservableObject {
    @Published var isHovered: Bool = false
}

struct GPActionRow: View {
    let title: String
    let icon: String
    var shortcut: String? = nil
    var tint: Color = .primary
    var isDestructive: Bool = false
    let action: () -> Void

    @StateObject private var hover = HoverBox()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isDestructive ? GPTheme.crimson : (hover.isHovered ? GPTheme.crimson : .secondary))
                    .frame(width: 16, alignment: .center)
                Text(title)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(isDestructive ? GPTheme.crimson : tint)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(hover.isHovered ? Color.primary.opacity(0.07) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
    }
}

struct GPPrimaryButtonStyle: ButtonStyle {
    var color: Color = GPTheme.crimson

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6.5)
            .background(color.opacity(configuration.isPressed ? 0.82 : 1.0))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct GPSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background(Color.primary.opacity(configuration.isPressed ? 0.12 : 0.065))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(GPTheme.hairline, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct GPHeaderBrand: View {
    let title: String
    let subtitle: String
    var badgeText: String? = nil
    var badgeColor: Color = GPTheme.warning
    var iconName: String = "door.left.hand.open"

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [GPTheme.crimson.opacity(0.95), GPTheme.crimson.opacity(0.72)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 30, height: 30)
                Image(systemName: iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let badgeText {
                GPBadge(text: badgeText, color: badgeColor)
            }
        }
    }
}

// MARK: - IST Helpers & Validation

let istTimeZone = TimeZone(identifier: "Asia/Kolkata")!
let gpPassTypes = ["Working Day Pass", "Weekend Pass", "Holiday Pass", "Evening Out Pass"]
let gpHolidaySubtypes = ["Study Holiday", "Semester Break", "Declared Holiday"]
let gpWeekdayNames = ["Mon", "Tue", "Wed", "Thu", "Fri"]

func makeISTCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = istTimeZone
    return cal
}

func makeDateFormatter(_ format: String) -> DateFormatter {
    let fmt = DateFormatter()
    fmt.calendar = makeISTCalendar()
    fmt.timeZone = istTimeZone
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = format
    return fmt
}

func parseDateString(_ str: String) -> Date? {
    makeDateFormatter("yyyy-MM-dd").date(from: str)
}

func formatDateString(_ date: Date) -> String {
    makeDateFormatter("yyyy-MM-dd").string(from: date)
}

func formatHumanDate(_ date: Date) -> String {
    makeDateFormatter("EEE, dd MMM yyyy").string(from: date)
}

func formatLongDate(_ date: Date) -> String {
    makeDateFormatter("EEEE, dd MMMM yyyy").string(from: date)
}

func parseTimeHM(_ str: String) -> (Int, Int)? {
    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = trimmed.split(separator: ":")
    guard parts.count == 2,
          parts[0].count >= 1, parts[0].count <= 2,
          parts[1].count == 2,
          let hour = Int(parts[0]),
          let minute = Int(parts[1]),
          (0...23).contains(hour),
          (0...59).contains(minute)
    else { return nil }
    return (hour, minute)
}

func formatHM(_ hm: (Int, Int)) -> String {
    String(format: "%02d:%02d", hm.0, hm.1)
}

func format12Hour(_ hmString: String) -> String {
    guard let (h, m) = parseTimeHM(hmString) else { return hmString }
    let suffix = h >= 12 ? "PM" : "AM"
    let hr12 = h % 12 == 0 ? 12 : h % 12
    return String(format: "%d:%02d %@", hr12, m, suffix)
}

func combineDateAndTime(date: Date, hm: (Int, Int)) -> Date? {
    let cal = makeISTCalendar()
    var comps = cal.dateComponents([.year, .month, .day], from: date)
    comps.hour = hm.0
    comps.minute = hm.1
    comps.second = 0
    return cal.date(from: comps)
}

func relativeSyncString(from iso: String?) -> String {
    guard let iso, !iso.isEmpty else { return "Never synced" }
    let f1 = ISO8601DateFormatter()
    f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let f2 = ISO8601DateFormatter()
    f2.formatOptions = [.withInternetDateTime]
    guard let date = f1.date(from: iso) ?? f2.date(from: iso) else { return "Synced" }
    let secs = max(0, Int(Date().timeIntervalSince(date)))
    if secs < 45 { return "Just now" }
    if secs < 3600 { return "\(secs / 60)m ago" }
    if secs < 86400 { return "\(secs / 3600)h ago" }
    return "\(secs / 86400)d ago"
}

func portalRuleHint(for passType: String) -> String {
    switch passType {
    case "Working Day Pass":
        return "Requires mentor approval. Subject to monthly attendance quota. Min 12h advance."
    case "Weekend Pass":
        return "Departure: Fri 15:40+, Sat, or Sun. Return: before Mon 08:00. Min 12h advance."
    case "Holiday Pass":
        return "Select holiday sub-type. Min 12h advance. Max 7 days in advance."
    case "Evening Out Pass":
        return "Same day only (return date auto-synced). 15:40–21:30 window. Min 4h advance."
    default:
        return ""
    }
}

func validateHomePass(
    passType: String,
    holidaySubtype: String,
    departureDate: Date,
    departureTime: String,
    returnDate: Date,
    returnTime: String,
    place: String,
    purpose: String,
    now: Date = Date()
) -> [String] {
    var errors: [String] = []
    let cal = makeISTCalendar()

    if place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Destination / Place is required.")
    }
    if purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Purpose is required.")
    }
    let depHM = parseTimeHM(departureTime)
    let retHM = parseTimeHM(returnTime)
    if departureTime.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Departure time is required (24-hour HH:MM, e.g. 14:30).")
    } else if depHM == nil {
        errors.append("Departure time must be valid 24-hour HH:MM.")
    }
    if returnTime.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Return time is required (24-hour HH:MM, e.g. 08:00).")
    } else if retHM == nil {
        errors.append("Return time must be valid 24-hour HH:MM.")
    }

    guard let dHM = depHM, let rHM = retHM,
          let depDT = combineDateAndTime(date: departureDate, hm: dHM),
          let retDT = combineDateAndTime(date: passType == "Evening Out Pass" ? departureDate : returnDate, hm: rHM)
    else { return errors }

    if retDT <= depDT {
        errors.append("Return date/time must be after departure date/time.")
    }

    let depMinutes = dHM.0 * 60 + dHM.1
    let retMinutes = rHM.0 * 60 + rHM.1
    let advanceHours = depDT.timeIntervalSince(now) / 3600.0

    switch passType {
    case "Evening Out Pass":
        if formatDateString(departureDate) != formatDateString(returnDate) {
            errors.append("Evening Out Pass must start and return on the same day.")
        }
        if depMinutes < (15 * 60 + 40) || depMinutes > (21 * 60 + 30) {
            errors.append("Departure must be between 15:40 and 21:30.")
        }
        if retMinutes < (15 * 60 + 40) || retMinutes > (21 * 60 + 30) {
            errors.append("Return must be between 15:40 and 21:30.")
        }
        if advanceHours < 4.0 {
            errors.append("Evening Out Pass requires at least 4h advance notice.")
        }
    case "Working Day Pass":
        if advanceHours < 12.0 {
            errors.append("Working Day Pass requires at least 12h advance notice.")
        }
    case "Weekend Pass":
        let wd = cal.component(.weekday, from: departureDate)
        if wd == 6 && depMinutes < (15 * 60 + 40) {
            errors.append("Friday departure must be at or after 15:40.")
        } else if wd != 6 && wd != 7 && wd != 1 {
            errors.append("Departure must be Friday (15:40+), Saturday, or Sunday.")
        }
        let daysUntilMonday = (wd == 6 ? 3 : (wd == 7 ? 2 : (wd == 1 ? 1 : (9 - wd) % 7)))
        if let mondayDate = cal.date(byAdding: .day, value: daysUntilMonday, to: departureDate),
           let monCutoff = combineDateAndTime(date: mondayDate, hm: (8, 0)),
           retDT >= monCutoff {
            errors.append("Return must be before Monday 08:00 AM.")
        }
        if advanceHours < 12.0 {
            errors.append("Weekend Pass requires at least 12h advance notice.")
        }
    case "Holiday Pass":
        if !gpHolidaySubtypes.contains(holidaySubtype) {
            errors.append("Select a valid Holiday Pass sub-type.")
        }
        if advanceHours < 12.0 {
            errors.append("Holiday Pass requires at least 12h advance notice.")
        }
        if advanceHours > 7.0 * 24.0 {
            errors.append("Holiday Pass cannot be requested more than 7 days ahead.")
        }
    default:
        errors.append("Unsupported pass type.")
    }
    return errors
}

// MARK: - IPC Data Models (mirror gatepass/ipc.py)

struct AuthSnapshot: Codable {
    let state: String // authenticated | expired | missing | unverified
    let file_exists: Bool
    let last_checked: String?
}

struct SyncSnapshot: Codable {
    let synced_at: String?
    let record_count: Int
    let stale: Bool
    let last_error: String?
}

struct AutomationSnapshot: Codable {
    let paused: Bool
    let scheduler_loaded: Bool
    let scheduler_mode: String
    let plist_exists: Bool
}

struct WeekendSnapshot: Codable {
    let friday: String
    let friday_display: String
    let monday_display: String
    let decision: String // going_home | staying | unknown
    let source: String
}

struct PlannedGymSnapshot: Codable {
    let date: String
    let date_display: String
    let pass_type: String
    let departure_time: String
    let return_time: String
    let departure_display: String
    let return_display: String
    let place: String
    let purpose: String
    let conditional: Bool
    let note: String
    let is_planned: Bool
}

struct PassRecordSnapshot: Codable, Identifiable {
    var id: String { "\(pass_type)-\(departure_iso)-\(return_iso)-\(status)" }
    let pass_type: String
    let sub_type: String?
    let departure_iso: String
    let return_iso: String
    let departure_display: String
    let return_display: String
    let status: String
    let approvals: String
    let is_blocking: Bool
}

struct PendingReviewItem: Codable, Identifiable {
    var id: String { date }
    let date: String
    let status: String?
    let error: String?
}

struct LogLineItem: Codable, Identifiable {
    let id = UUID()
    let level: String
    let text: String

    enum CodingKeys: String, CodingKey {
        case level, text
    }
}

struct GatepassSettingsDTO: Codable, Equatable {
    var gym_departure_time: String = "15:40"
    var gym_return_time: String = "21:29"
    var gym_place: String = "Kelambakkam"
    var gym_purpose: String = "Gym"
    var gym_days: [Int] = [0, 1, 2, 3]
    var weekend_prompt_day: Int = 2
    var weekend_prompt_time: String = "20:00"
    var retry_interval_minutes: Int = 60
    var default_home_pass_type: String = "Working Day Pass"
    var default_home_return_time: String = "08:00"
    var default_home_place: String = "Home"
    var default_home_purpose: String = "Going home"
    var notifications_enabled: Bool = true
    var automation_paused: Bool = false
}

struct DashboardSnapshot: Codable {
    let generated_at: String
    let auth: AuthSnapshot
    let sync: SyncSnapshot
    let automation: AutomationSnapshot
    let weekend: WeekendSnapshot
    let next_planned: PlannedGymSnapshot?
    let upcoming_passes: [PassRecordSnapshot]
    let recent_passes: [PassRecordSnapshot]
    let pending_reviews: [PendingReviewItem]
    let settings: GatepassSettingsDTO
    let recent_logs: [LogLineItem]
}

struct HomePassSubmission: Codable {
    let action: String
    let passType: String
    let holidaySubtype: String?
    let departureDate: String
    let departureTime: String
    let returnDate: String
    let returnTime: String
    let place: String
    let purpose: String
}

struct BackendResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

// MARK: - Sample Snapshots (for --render-screenshots previews ONLY)

extension DashboardSnapshot {
    static func previewSample() -> DashboardSnapshot {
        DashboardSnapshot(
            generated_at: "2026-12-28T10:50:00+05:30",
            auth: AuthSnapshot(state: "authenticated", file_exists: true, last_checked: "2026-12-28T10:42:47+05:30"),
            sync: SyncSnapshot(synced_at: "2026-12-28T10:42:47+05:30", record_count: 68, stale: false, last_error: nil),
            automation: AutomationSnapshot(paused: false, scheduler_loaded: false, scheduler_mode: "dry_run", plist_exists: true),
            weekend: WeekendSnapshot(friday: "2027-01-01", friday_display: "Fri, 01 Jan", monday_display: "Mon, 04 Jan", decision: "unknown", source: "not decided"),
            next_planned: PlannedGymSnapshot(
                date: "2026-12-29",
                date_display: "Tuesday, 29 Dec",
                pass_type: "Evening Out Pass",
                departure_time: "15:40",
                return_time: "21:29",
                departure_display: "03:40 PM",
                return_display: "09:29 PM",
                place: "Kelambakkam",
                purpose: "Gym",
                conditional: false,
                note: "Regular gym schedule",
                is_planned: true
            ),
            upcoming_passes: [
                PassRecordSnapshot(
                    pass_type: "Working Day Pass",
                    sub_type: nil,
                    departure_iso: "2026-12-24T14:00:00+05:30",
                    return_iso: "2026-12-28T08:00:00+05:30",
                    departure_display: "Thu, 24 Dec · 02:00 PM",
                    return_display: "Mon, 28 Dec · 08:00 AM",
                    status: "Approved",
                    approvals: "Mentor · Warden",
                    is_blocking: true
                ),
            ],
            recent_passes: [
                PassRecordSnapshot(
                    pass_type: "Evening Out Pass",
                    sub_type: nil,
                    departure_iso: "2026-12-28T15:40:00+05:30",
                    return_iso: "2026-12-28T21:29:00+05:30",
                    departure_display: "Mon, 28 Dec · 03:40 PM",
                    return_display: "Mon, 28 Dec · 09:29 PM",
                    status: "Cancelled",
                    approvals: "Hostel",
                    is_blocking: false
                ),
                PassRecordSnapshot(
                    pass_type: "Working Day Pass",
                    sub_type: nil,
                    departure_iso: "2026-12-24T14:00:00+05:30",
                    return_iso: "2026-12-28T08:00:00+05:30",
                    departure_display: "Thu, 24 Dec · 02:00 PM",
                    return_display: "Mon, 28 Dec · 08:00 AM",
                    status: "Approved",
                    approvals: "Mentor · Warden",
                    is_blocking: true
                ),
                PassRecordSnapshot(
                    pass_type: "Holiday Pass",
                    sub_type: "Declared Holiday",
                    departure_iso: "2026-11-27T08:00:00+05:30",
                    return_iso: "2026-12-14T18:00:00+05:30",
                    departure_display: "Fri, 27 Nov · 08:00 AM",
                    return_display: "Mon, 14 Dec · 06:00 PM",
                    status: "Approved",
                    approvals: "Warden",
                    is_blocking: true
                ),
            ],
            pending_reviews: [],
            settings: GatepassSettingsDTO(),
            recent_logs: [
                LogLineItem(level: "info", text: "[2026-12-28 10:42:47 IST] Mode: DRY RUN"),
                LogLineItem(level: "info", text: "Records checked: 68"),
                LogLineItem(level: "info", text: "No action: Gym 2026-12-28 explicitly skipped."),
            ]
        )
    }
}
