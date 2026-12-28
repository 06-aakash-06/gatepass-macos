import AppKit
import Foundation
import SwiftUI

// MARK: - V5 Glass Transit Design System
// Genuine chromatic Liquid Glass × Expressive Swiss Typography × Physical Tickets

enum TransitPalette {
    // Ticket Category Semantic Identities
    // Gym: yellow-green / pale chartreuse / soft botanical green + deep forest ink (#294B17)
    static let gymGlassLight = Color(red: 0.78, green: 0.92, blue: 0.44)
    static let gymGlassDark = Color(red: 0.46, green: 0.68, blue: 0.24)
    static let gymInkLight = Color(red: 0.161, green: 0.294, blue: 0.090) // #294B17
    static let gymInkDark = Color(red: 0.88, green: 0.97, blue: 0.72)

    // Home: warm peach / apricot / muted rose + deep burgundy plum (#702C40)
    static let homeGlassLight = Color(red: 0.97, green: 0.74, blue: 0.66)
    static let homeGlassDark = Color(red: 0.72, green: 0.40, blue: 0.44)
    static let homeInkLight = Color(red: 0.439, green: 0.173, blue: 0.251) // #702C40
    static let homeInkDark = Color(red: 1.00, green: 0.87, blue: 0.84)

    // Other Outings: lavender / periwinkle / soft optical blue + deep indigo (#343477)
    static let outingGlassLight = Color(red: 0.72, green: 0.75, blue: 0.96)
    static let outingGlassDark = Color(red: 0.36, green: 0.40, blue: 0.72)
    static let outingInkLight = Color(red: 0.204, green: 0.204, blue: 0.467) // #343477
    static let outingInkDark = Color(red: 0.86, green: 0.88, blue: 1.00)

    // Inactive / Cancelled / Rejected: desaturated smoke glass + graphite ink
    static let inactiveGlassLight = Color(red: 0.80, green: 0.81, blue: 0.82)
    static let inactiveGlassDark = Color(red: 0.30, green: 0.31, blue: 0.33)
    static let inactiveInkLight = Color(red: 0.30, green: 0.31, blue: 0.33)
    static let inactiveInkDark = Color(red: 0.76, green: 0.77, blue: 0.79)

    // Status accent colors (independent from ticket category color)
    static let statusApproved = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.44, green: 0.88, blue: 0.58, alpha: 1)
            : NSColor(red: 0.08, green: 0.42, blue: 0.22, alpha: 1)
    })
    static let statusPending = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.98, green: 0.76, blue: 0.34, alpha: 1)
            : NSColor(red: 0.58, green: 0.34, blue: 0.02, alpha: 1)
    })
    static let statusAlert = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.98, green: 0.48, blue: 0.48, alpha: 1)
            : NSColor(red: 0.62, green: 0.14, blue: 0.18, alpha: 1)
    })
    static let statusMuted = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.66, alpha: 1)
            : NSColor(white: 0.38, alpha: 1)
    })
}

enum TicketCategory: String, CaseIterable {
    case gym
    case home
    case outing

    func glassTint(for scheme: ColorScheme) -> Color {
        switch self {
        case .gym: return scheme == .dark ? TransitPalette.gymGlassDark : TransitPalette.gymGlassLight
        case .home: return scheme == .dark ? TransitPalette.homeGlassDark : TransitPalette.homeGlassLight
        case .outing: return scheme == .dark ? TransitPalette.outingGlassDark : TransitPalette.outingGlassLight
        }
    }

    func ink(for scheme: ColorScheme) -> Color {
        switch self {
        case .gym: return scheme == .dark ? TransitPalette.gymInkDark : TransitPalette.gymInkLight
        case .home: return scheme == .dark ? TransitPalette.homeInkDark : TransitPalette.homeInkLight
        case .outing: return scheme == .dark ? TransitPalette.outingInkDark : TransitPalette.outingInkLight
        }
    }

    func symbolName() -> String {
        switch self {
        case .gym: return "dumbbell"
        case .home: return "house"
        case .outing: return "arrow.up.right"
        }
    }

    func defaultHeading() -> String {
        switch self {
        case .gym: return "Gym"
        case .home: return "Home"
        case .outing: return "Outing"
        }
    }
}

// MARK: - Swiss Editorial Typography (Helvetica Neue + SF Pro controls)

enum TransitType {
    static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        let name: String
        switch weight {
        case .ultraLight, .thin: name = "HelveticaNeue-UltraLight"
        case .light: name = "HelveticaNeue-Light"
        case .semibold, .bold, .heavy, .black: name = "HelveticaNeue-Medium"
        default: name = "Helvetica Neue"
        }
        return .custom(name, size: size)
    }

    static func timeNumeral(_ size: CGFloat, weight: Font.Weight = .light) -> Font {
        display(size, weight: weight).monospacedDigit()
    }

    static func label(_ size: CGFloat = 10.5, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - Genuine Native AppKit Window Translucency

struct WindowBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    @Environment(\.offscreenGlassPreview) private var offscreenPreview

    func makeNSView(context: Context) -> NSView {
        if offscreenPreview {
            let v = NSView()
            v.wantsLayer = true
            v.layer?.backgroundColor = NSColor.clear.cgColor
            return v
        }
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let v = nsView as? NSVisualEffectView {
            v.material = material
            v.blendingMode = blendingMode
        }
    }
}

/// Environment flag used ONLY during offscreen PNG/GIF verification so we substitute
/// real GPU-composited `NSGlassEffectView` / `NSVisualEffectView` (which cannot run in
/// `cacheDisplay` without WindowServer) with an accurate optical-glass preview.
/// Live app windows ALWAYS run genuine macOS 26+ `Glass.regular.tint(_:)` + `NSVisualEffectView`!
private struct OffscreenGlassPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var offscreenGlassPreview: Bool {
        get { self[OffscreenGlassPreviewKey.self] }
        set { self[OffscreenGlassPreviewKey.self] = newValue }
    }
}

/// Chromatic Liquid Glass surface for tickets, stubs and floating transit panes.
/// Always layers the glass effect in `.background` so typography stays razor-sharp!
struct ChromaticGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color
    let tintOpacity: Double
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.offscreenGlassPreview) private var offscreenPreview
    @Environment(\.colorScheme) private var colorScheme

    private var edgeHighlight: Color {
        colorScheme == .dark ? Color.white.opacity(0.32) : Color.white.opacity(0.90)
    }

    private var edgeShadow: Color {
        colorScheme == .dark ? Color.black.opacity(0.26) : tint.opacity(0.30)
    }

    @ViewBuilder
    private var glassBacking: some View {
        if reduceTransparency {
            shape.fill(tint.opacity(colorScheme == .dark ? 0.42 : 0.52))
        } else if offscreenPreview {
            // Optical frosted preview strictly for headless cacheDisplay verification
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(
                    LinearGradient(
                        colors: [
                            tint.opacity(colorScheme == .dark ? tintOpacity * 1.45 : tintOpacity * 1.65),
                            tint.opacity(colorScheme == .dark ? tintOpacity * 0.95 : tintOpacity * 1.15),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.14 : 0.44),
                            Color.white.opacity(0.0),
                        ],
                        startPoint: .top,
                        endPoint: .center
                    )
                )
            }
        } else if #available(macOS 26.0, *) {
            // Live macOS 26+ genuine Liquid Glass!
            ZStack {
                Color.clear
                    .glassEffect(resolvedGlass(), in: shape)
                shape.fill(
                    LinearGradient(
                        colors: [
                            tint.opacity(colorScheme == .dark ? tintOpacity * 0.95 : tintOpacity),
                            tint.opacity(colorScheme == .dark ? tintOpacity * 0.55 : tintOpacity * 0.62),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(tint.opacity(tintOpacity))
            }
        }
    }

    func body(content: Content) -> some View {
        content
            .background(glassBacking)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [edgeHighlight, edgeShadow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.95
                )
            )
    }

    @available(macOS 26.0, *)
    private func resolvedGlass() -> Glass {
        let base = Glass.regular.tint(tint.opacity(colorScheme == .dark ? 0.46 : 0.50))
        return interactive ? base.interactive() : base
    }
}

extension View {
    func chromaticGlass<S: InsettableShape>(
        in shape: S,
        tint: Color,
        tintOpacity: Double = 0.28,
        interactive: Bool = false
    ) -> some View {
        modifier(ChromaticGlassModifier(shape: shape, tint: tint, tintOpacity: tintOpacity, interactive: interactive))
    }
}

struct TransitGlassGroup<Content: View>: View {
    var spacing: CGFloat = 6
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

// MARK: - Editorial Controls (No pill buttons, no generic pink buttons)

struct TransitTextButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = .primary
    var weight: Font.Weight = .medium
    var underlineOnHover: Bool = true
    let action: () -> Void

    @StateObject private var hover = HoverTracker()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 10.5, weight: .medium))
                }
                Text(title)
                    .font(TransitType.label(11.5, weight: weight))
                    .underline(underlineOnHover && hover.isHovered)
            }
            .foregroundStyle(hover.isHovered ? tint : tint.opacity(0.84))
            .contentShape(Rectangle())
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
    }
}

struct TransitIconButton: View {
    let systemImage: String
    let help: String
    var tint: Color = .secondary
    let action: () -> Void

    @StateObject private var hover = HoverTracker()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(hover.isHovered ? .primary : tint)
                .frame(width: 24, height: 24)
                .background(hover.isHovered ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .onHover { hover.isHovered = $0 }
    }
}

final class HoverTracker: ObservableObject {
    @Published var isHovered = false
}

/// Restrained monochrome template menu bar icon (notched ticket silhouette).
func makeMenuBarTemplateIcon() -> NSImage {
    let size = NSSize(width: 19, height: 16)
    let img = NSImage(size: size, flipped: false) { rect in
        let tw: CGFloat = 15.5
        let th: CGFloat = 10.2
        let tx = (rect.width - tw) / 2.0
        let ty = (rect.height - th) / 2.0
        let r: CGFloat = 1.9
        let nr: CGFloat = 1.45
        let splitX = tx + tw * 0.68

        let path = NSBezierPath()
        path.move(to: NSPoint(x: tx + r, y: ty))
        path.line(to: NSPoint(x: splitX - nr, y: ty))
        path.appendArc(withCenter: NSPoint(x: splitX, y: ty), radius: nr, startAngle: 180, endAngle: 0, clockwise: true)
        path.line(to: NSPoint(x: tx + tw - r, y: ty))
        path.appendArc(withCenter: NSPoint(x: tx + tw - r, y: ty + r), radius: r, startAngle: 270, endAngle: 0, clockwise: false)
        path.line(to: NSPoint(x: tx + tw, y: ty + th - r))
        path.appendArc(withCenter: NSPoint(x: tx + tw - r, y: ty + th - r), radius: r, startAngle: 0, endAngle: 90, clockwise: false)
        path.line(to: NSPoint(x: splitX + nr, y: ty + th))
        path.appendArc(withCenter: NSPoint(x: splitX, y: ty + th), radius: nr, startAngle: 0, endAngle: 180, clockwise: true)
        path.line(to: NSPoint(x: tx + r, y: ty + th))
        path.appendArc(withCenter: NSPoint(x: tx + r, y: ty + th - r), radius: r, startAngle: 90, endAngle: 180, clockwise: false)
        path.line(to: NSPoint(x: tx, y: ty + r))
        path.appendArc(withCenter: NSPoint(x: tx + r, y: ty + r), radius: r, startAngle: 180, endAngle: 270, clockwise: false)
        path.close()

        NSColor.labelColor.setStroke()
        path.lineWidth = 1.25
        path.stroke()

        // Crisp perforation tick inside ticket
        let perf = NSBezierPath()
        perf.move(to: NSPoint(x: splitX, y: ty + nr + 0.9))
        perf.line(to: NSPoint(x: splitX, y: ty + th - nr - 0.9))
        perf.setLineDash([1.3, 1.5], count: 2, phase: 0)
        perf.lineWidth = 1.0
        perf.stroke()

        return true
    }
    img.isTemplate = true
    return img
}

// MARK: - Wordmark (restrained lowercase)

struct TransitWordmark: View {
    var size: CGFloat = 14

    var body: some View {
        Text("gatepass")
            .font(TransitType.display(size, weight: .semibold))
            .tracking(-0.4)
            .foregroundStyle(.primary)
    }
}

// MARK: - IST Helpers & Validation (preserved from V4)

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

func formatEditorialDate(_ date: Date) -> String {
    makeDateFormatter("d MMM yyyy").string(from: date)
}

func formatShortDate(_ date: Date) -> String {
    makeDateFormatter("EEE, d MMM").string(from: date)
}

func formatWeekday(_ date: Date) -> String {
    makeDateFormatter("EEEE").string(from: date)
}

func formatDayMonth(_ date: Date) -> String {
    makeDateFormatter("d MMMM").string(from: date)
}

func formatTime24(_ date: Date) -> String {
    makeDateFormatter("HH:mm").string(from: date)
}

func formatLongDate(_ date: Date) -> String {
    makeDateFormatter("EEEE, d MMMM yyyy").string(from: date)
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
    if secs < 45 { return "just now" }
    if secs < 3600 { return "\(secs / 60)m ago" }
    if secs < 86400 { return "\(secs / 3600)h ago" }
    return "\(secs / 86400)d ago"
}

func authFreshness(_ auth: AuthSnapshot?, sync: SyncSnapshot?) -> (label: String, detail: String, color: Color, isFresh: Bool) {
    guard let auth else { return ("Unknown", "No local status", TransitPalette.statusMuted, false) }
    switch auth.state {
    case "missing":
        return ("Sign-in missing", "Run login.py to authenticate", TransitPalette.statusAlert, false)
    case "expired":
        return ("Session expired", "Renew Microsoft sign-in", TransitPalette.statusAlert, false)
    case "unverified":
        return ("Unverified", "auth.json present, not yet checked", TransitPalette.statusPending, false)
    case "authenticated":
        if let iso = auth.last_checked, let dt = parseISODate(iso) {
            let mins = Date().timeIntervalSince(dt) / 60.0
            if mins <= 15 && sync?.last_error == nil {
                return ("Verified", "Checked \(Int(max(1, mins)))m ago", TransitPalette.statusApproved, true)
            }
            return ("Cached sign-in", "Last verified \(relativeSyncString(from: iso))", TransitPalette.statusMuted, false)
        }
        return ("Cached sign-in", "From cached session", TransitPalette.statusMuted, false)
    default:
        return ("Unknown", "Refresh portal to check", TransitPalette.statusMuted, false)
    }
}

func weekendFallbackNote(for friday: Date, now: Date = Date()) -> String {
    let cal = makeISTCalendar()
    if cal.isDate(now, inSameDayAs: friday) {
        return "Decides today's gym eligibility"
    }
    if let thursday = cal.date(byAdding: .day, value: -1, to: friday), cal.isDate(now, inSameDayAs: thursday) {
        return "Offers Friday gym for \(formatShortDate(friday))"
    }
    return "Sets Friday gym plan for \(formatShortDate(friday))"
}

func portalRuleHint(for passType: String) -> String {
    switch passType {
    case "Working Day Pass":
        return "Requires mentor approval. Monthly attendance quota applies. At least 12 hours ahead."
    case "Weekend Pass":
        return "Depart Fri 15:40 or later, Sat, or Sun. Return before Mon 08:00. At least 12 hours ahead."
    case "Holiday Pass":
        return "Choose a holiday sub-type. 12 hours minimum, 7 days maximum in advance."
    case "Evening Out Pass":
        return "Same day only (return date synced). Between 15:40 and 21:30. At least 4 hours ahead."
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
        errors.append("Destination is required.")
    }
    if purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Purpose is required.")
    }
    let depHM = parseTimeHM(departureTime)
    let retHM = parseTimeHM(returnTime)
    if departureTime.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Enter a departure time manually (24-hour HH:MM).")
    } else if depHM == nil {
        errors.append("Departure time must be valid 24-hour HH:MM.")
    }
    if returnTime.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Return time is required (24-hour HH:MM).")
    } else if retHM == nil {
        errors.append("Return time must be valid 24-hour HH:MM.")
    }

    guard let dHM = depHM, let rHM = retHM,
          let depDT = combineDateAndTime(date: departureDate, hm: dHM),
          let retDT = combineDateAndTime(date: passType == "Evening Out Pass" ? departureDate : returnDate, hm: rHM)
    else { return errors }

    if retDT <= depDT {
        errors.append("Return date and time must be after departure.")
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
            errors.append("Evening Out Pass requires at least 4 hours advance notice.")
        }
    case "Working Day Pass":
        if advanceHours < 12.0 {
            errors.append("Working Day Pass requires at least 12 hours advance notice.")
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
            errors.append("Return must be before Monday 08:00.")
        }
        if advanceHours < 12.0 {
            errors.append("Weekend Pass requires at least 12 hours advance notice.")
        }
    case "Holiday Pass":
        if !gpHolidaySubtypes.contains(holidaySubtype) {
            errors.append("Choose a valid Holiday Pass sub-type.")
        }
        if advanceHours < 12.0 {
            errors.append("Holiday Pass requires at least 12 hours advance notice.")
        }
        if advanceHours > 7.0 * 24.0 {
            errors.append("Holiday Pass cannot be requested more than 7 days ahead.")
        }
    default:
        errors.append("Unsupported pass type.")
    }
    return errors
}

// MARK: - Preserved IPC Data Models (exact contract with gatepass/ipc.py)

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

// MARK: - Internally Consistent Preview Fixtures (ONLY for --render-screenshots / GIF demo)

extension DashboardSnapshot {
    static func previewSample() -> DashboardSnapshot {
        // Consistent with gatepass/ipc.py: a pending Fri-Mon Working Day Pass
        // sets weekend.decision = "going_home" with source "portal (Working Day Pass)".
        DashboardSnapshot(
            generated_at: "2026-12-28T11:30:00+05:30",
            auth: AuthSnapshot(state: "authenticated", file_exists: true, last_checked: "2026-12-28T11:24:00+05:30"),
            sync: SyncSnapshot(synced_at: "2026-12-28T11:24:00+05:30", record_count: 68, stale: false, last_error: nil),
            automation: AutomationSnapshot(paused: false, scheduler_loaded: false, scheduler_mode: "dry_run", plist_exists: true),
            weekend: WeekendSnapshot(
                friday: "2027-01-01",
                friday_display: "Fri, 1 Jan",
                monday_display: "Mon, 4 Jan",
                decision: "going_home",
                source: "portal (Working Day Pass)"
            ),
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
                    departure_display: "Fri, 1 Jan · 14:00",
                    return_display: "Mon, 4 Jan · 08:00",
                    status: "Pending",
                    approvals: "Awaiting mentor",
                    is_blocking: true
                ),
            ],
            recent_passes: [
                PassRecordSnapshot(
                    pass_type: "Working Day Pass",
                    sub_type: nil,
                    departure_iso: "2027-01-01T14:00:00+05:30",
                    return_iso: "2027-01-04T08:00:00+05:30",
                    departure_display: "Fri, 1 Jan · 14:00",
                    return_display: "Mon, 4 Jan · 08:00",
                    status: "Pending",
                    approvals: "Awaiting mentor",
                    is_blocking: true
                ),
                PassRecordSnapshot(
                    pass_type: "Evening Out Pass",
                    sub_type: nil,
                    departure_iso: "2026-12-28T15:40:00+05:30",
                    return_iso: "2026-12-28T21:29:00+05:30",
                    departure_display: "Mon, 28 Dec · 15:40",
                    return_display: "Mon, 28 Dec · 21:29",
                    status: "Cancelled",
                    approvals: "Cancelled",
                    is_blocking: false
                ),
                PassRecordSnapshot(
                    pass_type: "Working Day Pass",
                    sub_type: nil,
                    departure_iso: "2026-12-24T14:00:00+05:30",
                    return_iso: "2026-12-28T08:00:00+05:30",
                    departure_display: "Thu, 24 Dec · 14:00",
                    return_display: "Mon, 28 Dec · 08:00",
                    status: "Approved",
                    approvals: "Mentor, Warden",
                    is_blocking: true
                ),
                PassRecordSnapshot(
                    pass_type: "Holiday Pass",
                    sub_type: "Declared Holiday",
                    departure_iso: "2026-11-27T08:00:00+05:30",
                    return_iso: "2026-12-14T18:00:00+05:30",
                    departure_display: "Fri, 27 Nov · 08:00",
                    return_display: "Mon, 14 Dec · 18:00",
                    status: "Completed",
                    approvals: "Warden",
                    is_blocking: true
                ),
                PassRecordSnapshot(
                    pass_type: "Weekend Pass",
                    sub_type: nil,
                    departure_iso: "2026-11-13T16:30:00+05:30",
                    return_iso: "2026-11-16T07:30:00+05:30",
                    departure_display: "Fri, 13 Nov · 16:30",
                    return_display: "Mon, 16 Nov · 07:30",
                    status: "Rejected",
                    approvals: "Rejected by mentor",
                    is_blocking: false
                ),
                PassRecordSnapshot(
                    pass_type: "Working Day Pass",
                    sub_type: nil,
                    departure_iso: "2026-11-10T16:00:00+05:30",
                    return_iso: "2026-11-10T20:30:00+05:30",
                    departure_display: "Tue, 10 Nov · 16:00",
                    return_display: "Tue, 10 Nov · 20:30",
                    status: "Completed",
                    approvals: "Mentor",
                    is_blocking: true
                ),
            ],
            pending_reviews: [],
            settings: GatepassSettingsDTO(),
            recent_logs: [
                LogLineItem(level: "info", text: "[2026-12-28 11:24:00 IST] Mode: DRY RUN"),
                LogLineItem(level: "info", text: "Records checked: 68"),
                LogLineItem(level: "info", text: "No action: Gym 2026-12-28 explicitly skipped."),
            ]
        )
    }
}
