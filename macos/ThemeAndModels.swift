import AppKit
import Foundation
import SwiftUI

// MARK: - V4 Design System: Liquid Glass × Swiss Typography × Digital Tickets

enum GPTheme {
    // Foundational Brand Palette
    // Crimson #B51D40 | Carbon #141416 | Mercury #88888E | Paper #F3F3F0
    static let crimsonHex = NSColor(red: 0.710, green: 0.114, blue: 0.251, alpha: 1.0) // #B51D40
    static let crimsonDark = NSColor(red: 0.875, green: 0.265, blue: 0.390, alpha: 1.0)
    static let carbonHex = NSColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 1.0)  // #141416
    static let mercuryHex = NSColor(red: 0.533, green: 0.533, blue: 0.557, alpha: 1.0) // #88888E
    static let paperHex = NSColor(red: 0.953, green: 0.953, blue: 0.941, alpha: 1.0)   // #F3F3F0

    static let crimson = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? crimsonDark : crimsonHex
    })
    static let crimsonSoft = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? crimsonDark.withAlphaComponent(0.18)
            : crimsonHex.withAlphaComponent(0.10)
    })

    static let carbon = Color(nsColor: carbonHex)
    static let mercury = Color(nsColor: mercuryHex)
    static let paper = Color(nsColor: paperHex)

    // Semantic Ticket Colors
    static let homeBlue = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.37, green: 0.56, blue: 0.78, alpha: 1.0) // Muted midnight blue (dark)
            : NSColor(red: 0.14, green: 0.25, blue: 0.40, alpha: 1.0) // Muted midnight blue (light)
    })
    static let outingGraphite = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.62, green: 0.62, blue: 0.65, alpha: 1.0)
            : NSColor(red: 0.24, green: 0.24, blue: 0.27, alpha: 1.0)
    })

    // Tactile Ticket Surface (intentionally opaque paper/carbon, NOT glass!)
    static let ticketSurface = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.125, green: 0.125, blue: 0.135, alpha: 1.0)
            : NSColor(red: 0.992, green: 0.992, blue: 0.986, alpha: 1.0)
    })
    static let ticketSurfaceMuted = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.105, green: 0.105, blue: 0.112, alpha: 1.0)
            : NSColor(red: 0.953, green: 0.953, blue: 0.941, alpha: 1.0) // #F3F3F0
    })
    static let windowCanvas = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 1.0) // #141416 Carbon
            : NSColor(red: 0.953, green: 0.953, blue: 0.941, alpha: 1.0) // #F3F3F0 Paper
    })

    static let ink = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.94, alpha: 1.0)
            : carbonHex
    })
    static let inkSecondary = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.68, alpha: 1.0)
            : NSColor(red: 0.36, green: 0.36, blue: 0.39, alpha: 1.0)
    })

    static let hairline = Color.primary.opacity(0.10)
    static let hairlineSoft = Color.primary.opacity(0.06)

    static let success = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.34, green: 0.76, blue: 0.52, alpha: 1.0)
            : NSColor(red: 0.11, green: 0.49, blue: 0.30, alpha: 1.0)
    })
    static let warning = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.92, green: 0.66, blue: 0.25, alpha: 1.0)
            : NSColor(red: 0.68, green: 0.42, blue: 0.04, alpha: 1.0)
    })
}

// MARK: - Swiss Editorial Typography (Helvetica Neue + SF Pro controls)

enum GPTypo {
    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        let name: String
        switch weight {
        case .light, .ultraLight, .thin: name = "HelveticaNeue-Light"
        case .semibold, .bold, .heavy, .black: name = "HelveticaNeue-Medium"
        default: name = "Helvetica Neue"
        }
        return .custom(name, size: size)
    }

    static func numeral(_ size: CGFloat, weight: Font.Weight = .light) -> Font {
        display(size, weight: weight).monospacedDigit()
    }

    static func meta(_ size: CGFloat = 9.0) -> Font {
        .system(size: size, weight: .semibold)
    }

    static func control(_ size: CGFloat = 12.5, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - Native Liquid Glass Helpers (macOS 26+ with graceful Material fallbacks)

struct GPGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    let tint: Color?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private var edgeFill: Color {
        if let tint { return tint.opacity(0.12) }
        return colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.72)
    }

    private var rimColor: Color {
        if let tint { return tint.opacity(0.32) }
        return colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.11)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(tint?.opacity(0.12) ?? GPTheme.ticketSurface, in: shape)
                .overlay(shape.strokeBorder(rimColor, lineWidth: 0.8))
        } else if #available(macOS 26.0, *) {
            content
                .background(edgeFill, in: shape)
                .glassEffect(resolvedGlass(), in: shape)
                .overlay(shape.strokeBorder(rimColor, lineWidth: 0.7))
        } else {
            content
                .background(edgeFill, in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(rimColor, lineWidth: 0.7))
        }
    }

    @available(macOS 26.0, *)
    private func resolvedGlass() -> Glass {
        let base = interactive ? Glass.regular.interactive() : Glass.regular
        if let tint {
            return base.tint(tint)
        }
        return base
    }
}

extension View {
    func gpGlassSurface<S: InsettableShape>(in shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(GPGlassSurfaceModifier(shape: shape, interactive: interactive, tint: tint))
    }

    func gpSectionMeta() -> some View {
        self
            .font(GPTypo.meta(9.0))
            .tracking(0.95)
            .textCase(.uppercase)
            .foregroundStyle(GPTheme.mercury)
    }
}

/// Native GlassEffectContainer wrapper on macOS 26+, transparent passthrough on older macOS.
struct GPGlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

/// Monochrome template menu bar icon (ticket + gate arch silhouette) rendered cleanly at @2x.
func makeMenuBarTemplateIcon() -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let img = NSImage(size: size, flipped: false) { rect in
        let tw: CGFloat = 11.5
        let th: CGFloat = 14.5
        let tx = (rect.width - tw) / 2.0
        let ty = (rect.height - th) / 2.0
        let nr: CGFloat = 1.65
        let ny = ty + th * 0.36
        let r: CGFloat = 2.1

        let path = NSBezierPath()
        path.move(to: NSPoint(x: tx + r, y: ty))
        path.line(to: NSPoint(x: tx + tw - r, y: ty))
        path.appendArc(withCenter: NSPoint(x: tx + tw - r, y: ty + r), radius: r, startAngle: 270, endAngle: 0, clockwise: false)
        path.line(to: NSPoint(x: tx + tw, y: ny - nr))
        path.appendArc(withCenter: NSPoint(x: tx + tw, y: ny), radius: nr, startAngle: 270, endAngle: 90, clockwise: true)
        path.line(to: NSPoint(x: tx + tw, y: ty + th - r))
        path.appendArc(withCenter: NSPoint(x: tx + tw - r, y: ty + th - r), radius: r, startAngle: 0, endAngle: 90, clockwise: false)
        path.line(to: NSPoint(x: tx + r, y: ty + th))
        path.appendArc(withCenter: NSPoint(x: tx + r, y: ty + th - r), radius: r, startAngle: 90, endAngle: 180, clockwise: false)
        path.line(to: NSPoint(x: tx, y: ny + nr))
        path.appendArc(withCenter: NSPoint(x: tx, y: ny), radius: nr, startAngle: 90, endAngle: 270, clockwise: true)
        path.line(to: NSPoint(x: tx, y: ty + r))
        path.appendArc(withCenter: NSPoint(x: tx + r, y: ty + r), radius: r, startAngle: 180, endAngle: 270, clockwise: false)
        path.close()

        NSColor.labelColor.setStroke()
        path.lineWidth = 1.35
        path.stroke()

        // Inner minimalist doorway arch
        let aw: CGFloat = 4.6
        let ab: CGFloat = ny + 1.9
        let ar = aw / 2.0
        let arch = NSBezierPath()
        arch.move(to: NSPoint(x: rect.midX - ar, y: ab))
        arch.line(to: NSPoint(x: rect.midX - ar, y: ab + 2.8))
        arch.appendArc(withCenter: NSPoint(x: rect.midX, y: ab + 2.8), radius: ar, startAngle: 180, endAngle: 0, clockwise: true)
        arch.line(to: NSPoint(x: rect.midX + ar, y: ab))
        arch.close()
        NSColor.labelColor.setFill()
        arch.fill()

        return true
    }
    img.isTemplate = true
    return img
}

// MARK: - Brand Wordmark & Reusable Controls

struct GPWordmark: View {
    var size: CGFloat = 15
    var showSubtitle: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            HStack(spacing: 0) {
                Text("gatepass")
                    .font(GPTypo.display(size, weight: .semibold))
                    .tracking(-0.45)
                    .foregroundStyle(.primary)
                Text(".")
                    .font(GPTypo.display(size, weight: .semibold))
                    .foregroundStyle(GPTheme.crimson)
            }
            if showSubtitle {
                Text("/ SSN")
                    .gpSectionMeta()
            }
        }
    }
}

struct GPBadge: View {
    let text: String
    var color: Color = GPTheme.crimson
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 3.5) {
            if let icon = systemImage {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
            }
            Text(text.uppercased())
                .font(.system(size: 8.5, weight: .semibold))
                .tracking(0.55)
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 3)
        .background(color.opacity(0.12))
        .overlay(Capsule().strokeBorder(color.opacity(0.24), lineWidth: 0.6))
        .clipShape(Capsule())
    }
}

struct GPPrimaryButtonStyle: ButtonStyle {
    var color: Color = GPTheme.crimson
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let base = configuration.label
            .font(GPTypo.control(12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(color.opacity(configuration.isPressed ? 0.80 : 1.0))
            .clipShape(Capsule())
        if reduceMotion {
            base
        } else {
            base
                .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

struct GPGlassButtonStyle: ButtonStyle {
    var isDestructive: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        let textColor: Color = isDestructive ? GPTheme.crimson : (colorScheme == .dark ? Color.white.opacity(0.92) : GPTheme.carbon)
        let label = configuration.label
            .font(GPTypo.control(12, weight: .medium))
            .foregroundColor(textColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .gpGlassSurface(in: Capsule(), interactive: true, tint: isDestructive ? GPTheme.crimson : nil)
        if reduceMotion {
            label
        } else {
            label
                .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

// Keep secondary alias for compatibility
typealias GPSecondaryButtonStyle = GPGlassButtonStyle

final class HoverBox: ObservableObject {
    @Published var isHovered: Bool = false
}

struct GPActionRow: View {
    let title: String
    let icon: String
    var shortcut: String? = nil
    var isDestructive: Bool = false
    let action: () -> Void

    @StateObject private var hover = HoverBox()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isDestructive ? GPTheme.crimson : (hover.isHovered ? GPTheme.crimson : GPTheme.mercury))
                    .frame(width: 15, alignment: .center)
                Text(title)
                    .font(GPTypo.control(12, weight: .regular))
                    .foregroundStyle(isDestructive ? GPTheme.crimson : .primary)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(GPTheme.mercury)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(hover.isHovered ? Color.primary.opacity(0.065) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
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

func parseISODate(_ str: String) -> Date? {
    let f1 = ISO8601DateFormatter()
    f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let f2 = ISO8601DateFormatter()
    f2.formatOptions = [.withInternetDateTime]
    return f1.date(from: str) ?? f2.date(from: str)
}

func formatDateString(_ date: Date) -> String {
    makeDateFormatter("yyyy-MM-dd").string(from: date)
}

func formatHumanDate(_ date: Date) -> String {
    makeDateFormatter("EEE, dd MMM yyyy").string(from: date)
}

func formatSwissShortDate(_ date: Date) -> String {
    makeDateFormatter("EEE / dd MMM").string(from: date).uppercased()
}

func formatSwissFullDate(_ date: Date) -> String {
    makeDateFormatter("dd MMM yyyy").string(from: date).uppercased()
}

func formatSwissDotDate(_ date: Date) -> String {
    makeDateFormatter("dd.MM.yyyy").string(from: date)
}

func formatWeekdayTitle(_ date: Date) -> String {
    makeDateFormatter("EEEE").string(from: date) + "."
}

func formatTime24(_ date: Date) -> String {
    makeDateFormatter("HH:mm").string(from: date)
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

func combineDateAndTime(date: Date, hm: (Int, Int)) -> Date? {
    let cal = makeISTCalendar()
    var comps = cal.dateComponents([.year, .month, .day], from: date)
    comps.hour = hm.0
    comps.minute = hm.1
    comps.second = 0
    return cal.date(from: comps)
}

func relativeSyncString(from iso: String?) -> String {
    guard let iso, let date = parseISODate(iso) else { return "Never synced" }
    let secs = max(0, Int(Date().timeIntervalSince(date)))
    if secs < 45 { return "Just now" }
    if secs < 3600 { return "\(secs / 60)m ago" }
    if secs < 86400 { return "\(secs / 3600)h ago" }
    return "\(secs / 86400)d ago"
}

/// Explicitly distinguish freshly verified auth from cached auth status.
func authDisplayStatus(_ auth: AuthSnapshot?, sync: SyncSnapshot?) -> (label: String, detail: String, color: Color) {
    guard let auth else { return ("Unknown", "No local status", GPTheme.mercury) }
    switch auth.state {
    case "missing":
        return ("Missing", "Run login.py to sign in", GPTheme.crimson)
    case "expired":
        return ("Expired", "Session rejected by portal", GPTheme.crimson)
    case "unverified":
        return ("Unverified", "auth.json present, not yet checked", GPTheme.warning)
    case "authenticated":
        if let iso = auth.last_checked, let dt = parseISODate(iso) {
            let ageMinutes = Date().timeIntervalSince(dt) / 60.0
            if ageMinutes <= 15 && sync?.last_error == nil {
                return ("Verified", "Fresh portal check (\(Int(max(1, ageMinutes)))m ago)", GPTheme.success)
            }
            return ("Cached OK", "Last verified \(relativeSyncString(from: iso))", GPTheme.mercury)
        }
        return ("Cached OK", "Cached session state", GPTheme.mercury)
    default:
        return ("Unknown", "Check portal sync", GPTheme.mercury)
    }
}

func portalRuleHint(for passType: String) -> String {
    switch passType {
    case "Working Day Pass":
        return "Mentor approval required. Monthly attendance quota applies. Min 12h advance."
    case "Weekend Pass":
        return "Depart Fri 15:40+, Sat, or Sun. Return before Mon 08:00. Min 12h advance."
    case "Holiday Pass":
        return "Select holiday sub-type. Min 12h advance. Max 7 days ahead."
    case "Evening Out Pass":
        return "Same day only (return date synced). 15:40–21:30 window. Min 4h advance."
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

// MARK: - IPC Data Models (unchanged contract mirroring gatepass/ipc.py)

struct AuthSnapshot: Codable {
    let state: String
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
    let decision: String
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

// MARK: - Preview Sample Data (used ONLY by --render-screenshots)

extension DashboardSnapshot {
    static func previewSample() -> DashboardSnapshot {
        DashboardSnapshot(
            generated_at: "2026-12-28T11:10:00+05:30",
            auth: AuthSnapshot(state: "authenticated", file_exists: true, last_checked: "2026-12-28T10:59:00+05:30"),
            sync: SyncSnapshot(synced_at: "2026-12-28T10:59:00+05:30", record_count: 68, stale: false, last_error: nil),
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
                    departure_iso: "2027-01-01T14:00:00+05:30",
                    return_iso: "2027-01-04T08:00:00+05:30",
                    departure_display: "Fri, 01 Jan · 02:00 PM",
                    return_display: "Mon, 04 Jan · 08:00 AM",
                    status: "Pending",
                    approvals: "Awaiting Mentor",
                    is_blocking: true
                ),
            ],
            recent_passes: [
                PassRecordSnapshot(
                    pass_type: "Working Day Pass",
                    sub_type: nil,
                    departure_iso: "2027-01-01T14:00:00+05:30",
                    return_iso: "2027-01-04T08:00:00+05:30",
                    departure_display: "Fri, 01 Jan · 02:00 PM",
                    return_display: "Mon, 04 Jan · 08:00 AM",
                    status: "Pending",
                    approvals: "Awaiting Mentor",
                    is_blocking: true
                ),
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
                    status: "Completed",
                    approvals: "Warden",
                    is_blocking: true
                ),
                PassRecordSnapshot(
                    pass_type: "Weekend Pass",
                    sub_type: nil,
                    departure_iso: "2026-11-13T16:30:00+05:30",
                    return_iso: "2026-11-16T07:30:00+05:30",
                    departure_display: "Fri, 13 Nov · 04:30 PM",
                    return_display: "Mon, 16 Nov · 07:30 AM",
                    status: "Rejected",
                    approvals: "Mentor rejected",
                    is_blocking: false
                ),
            ],
            pending_reviews: [],
            settings: GatepassSettingsDTO(),
            recent_logs: [
                LogLineItem(level: "info", text: "[2026-12-28 10:59:12 IST] Mode: DRY RUN"),
                LogLineItem(level: "info", text: "Records checked: 68"),
                LogLineItem(level: "info", text: "No action: Gym 2026-12-28 explicitly skipped."),
            ]
        )
    }
}
