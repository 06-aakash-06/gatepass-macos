import Foundation
import SwiftUI

// MARK: - V5 Signature: Chromatic Liquid Glass Digital Ticket & Detachable Stub

enum TicketLifecycle: Equatable {
    case planned
    case awaitingConfirmation
    case verifying         // checking overlaps / filling form / submitting
    case dryRunVerified    // dry-run completed cleanly (never claims submitted!)
    case submittedPending  // acknowledged by portal
    case pendingApproval
    case approved
    case completed
    case cancelled
    case rejected
    case needsReview       // uncertain submission outcome — no auto retry
    case preview           // live form draft
    case failed(String)    // definite pre-submission failure (stub can reattach)

    var label: String {
        switch self {
        case .planned: return "Planned"
        case .awaitingConfirmation: return "Ready to confirm"
        case .verifying: return "Checking portal…"
        case .dryRunVerified: return "Verified (dry run)"
        case .submittedPending: return "Submitted · Pending"
        case .pendingApproval: return "Pending approval"
        case .approved: return "Approved"
        case .completed: return "Completed"
        case .cancelled: return "Cancelled"
        case .rejected: return "Rejected"
        case .needsReview: return "Needs review"
        case .preview: return "Preview · Not submitted"
        case .failed: return "Not submitted"
        }
    }

    var symbol: String {
        switch self {
        case .planned: return "calendar"
        case .awaitingConfirmation: return "ticket"
        case .verifying: return "arrow.trianglehead.2.clockwise"
        case .dryRunVerified: return "checkmark.shield"
        case .submittedPending, .pendingApproval: return "clock"
        case .approved: return "checkmark"
        case .completed: return "checkmark.circle"
        case .cancelled: return "slash.circle"
        case .rejected: return "xmark"
        case .needsReview: return "exclamationmark.triangle"
        case .preview: return "eye"
        case .failed: return "exclamationmark.circle"
        }
    }

    var isInactive: Bool {
        switch self {
        case .completed, .cancelled, .rejected: return true
        default: return false
        }
    }

    var statusColor: Color {
        switch self {
        case .approved, .dryRunVerified: return TransitPalette.statusApproved
        case .pendingApproval, .submittedPending, .needsReview: return TransitPalette.statusPending
        case .failed: return TransitPalette.statusAlert
        case .completed, .cancelled, .rejected, .preview, .planned, .awaitingConfirmation, .verifying:
            return TransitPalette.statusMuted
        }
    }

    static func fromPortal(_ raw: String) -> TicketLifecycle {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "approved": return .approved
        case "pending", "pending approval": return .pendingApproval
        case "completed": return .completed
        case "cancelled", "canceled": return .cancelled
        case "rejected": return .rejected
        case "needs_review", "needs review": return .needsReview
        default: return .pendingApproval
        }
    }
}

struct TransitTicket: Identifiable {
    let id: String
    let category: TicketCategory
    let passType: String
    let subType: String?
    let title: String
    let dateLabel: String
    let departureTime: String
    let departureDate: String
    let returnTime: String
    let returnDate: String
    let destination: String
    let purpose: String?
    let state: TicketLifecycle
    let approvals: String?
    let note: String?
    let isOfficialRecord: Bool

    static func fromPlanned(_ p: PlannedGymSnapshot) -> TransitTicket {
        let dep = parseDateString(p.date) ?? Date()
        return TransitTicket(
            id: "planned-\(p.date)",
            category: .gym,
            passType: p.pass_type,
            subType: nil,
            title: p.purpose.isEmpty ? "Gym" : p.purpose,
            dateLabel: formatEditorialDate(dep),
            departureTime: p.departure_time,
            departureDate: formatShortDate(dep),
            returnTime: p.return_time,
            returnDate: formatShortDate(dep),
            destination: p.place,
            purpose: p.purpose,
            state: .planned,
            approvals: nil,
            note: p.note,
            isOfficialRecord: false
        )
    }

    static func fromGymPrompt(
        targetDate: Date,
        departureTime: String,
        returnTime: String,
        place: String,
        purpose: String,
        conditional: Bool
    ) -> TransitTicket {
        TransitTicket(
            id: "gym-\(formatDateString(targetDate))",
            category: .gym,
            passType: conditional ? "Conditional Friday pass" : "Evening out pass",
            subType: nil,
            title: purpose.isEmpty ? "Gym" : purpose,
            dateLabel: formatEditorialDate(targetDate),
            departureTime: departureTime,
            departureDate: formatShortDate(targetDate),
            returnTime: returnTime,
            returnDate: formatShortDate(targetDate),
            destination: place,
            purpose: purpose,
            state: .awaitingConfirmation,
            approvals: nil,
            note: nil,
            isOfficialRecord: false
        )
    }

    static func fromRecord(_ r: PassRecordSnapshot) -> TransitTicket {
        let dep = parseISODate(r.departure_iso) ?? Date()
        let ret = parseISODate(r.return_iso) ?? dep
        let lower = r.pass_type.lowercased()
        let days = makeISTCalendar().dateComponents([.day], from: dep, to: ret).day ?? 0

        let cat: TicketCategory
        let title: String
        if lower.contains("evening") {
            cat = .gym
            title = "Evening out"
        } else if lower.contains("weekend") {
            cat = .home
            title = "Weekend home"
        } else if lower.contains("holiday") {
            cat = .home
            title = r.sub_type ?? "Holiday"
        } else if days >= 1 {
            cat = .home
            title = "Home"
        } else {
            cat = .outing
            title = "Outing"
        }

        return TransitTicket(
            id: r.id,
            category: cat,
            passType: r.pass_type,
            subType: r.sub_type,
            title: title,
            dateLabel: formatEditorialDate(dep),
            departureTime: formatTime24(dep),
            departureDate: formatShortDate(dep),
            returnTime: formatTime24(ret),
            returnDate: formatShortDate(ret),
            destination: r.sub_type ?? (days >= 1 ? "Multi-day stay" : "Same-day pass"),
            purpose: nil,
            state: TicketLifecycle.fromPortal(r.status),
            approvals: r.approvals.isEmpty ? nil : r.approvals,
            note: nil,
            isOfficialRecord: true
        )
    }

    static func fromDraft(
        passType: String,
        holidaySubtype: String?,
        departureDate: Date,
        departureTime: String,
        returnDate: Date,
        returnTime: String,
        place: String,
        purpose: String
    ) -> TransitTicket {
        let lowerType = passType.lowercased()
        let lowerPurpose = purpose.lowercased()
        let cat: TicketCategory
        if lowerPurpose.contains("gym") {
            cat = .gym
        } else if lowerType.contains("weekend") || lowerType.contains("holiday") || lowerPurpose.contains("home") || lowerType.contains("working") {
            cat = .home
        } else {
            cat = .outing
        }
        let cleanPurpose = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        let title: String
        if cleanPurpose.isEmpty {
            title = cat.defaultHeading()
        } else {
            title = cleanPurpose
        }
        let effectiveRet = passType == "Evening Out Pass" ? departureDate : returnDate
        let cleanDep = departureTime.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRet = returnTime.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPlace = place.trimmingCharacters(in: .whitespacesAndNewlines)
        return TransitTicket(
            id: "draft-\(passType)",
            category: cat,
            passType: passType,
            subType: passType == "Holiday Pass" ? holidaySubtype : nil,
            title: title,
            dateLabel: formatEditorialDate(departureDate),
            departureTime: cleanDep.isEmpty ? "--:--" : cleanDep,
            departureDate: formatShortDate(departureDate),
            returnTime: cleanRet.isEmpty ? "--:--" : cleanRet,
            returnDate: formatShortDate(effectiveRet),
            destination: cleanPlace.isEmpty ? "Destination unset" : cleanPlace,
            purpose: cleanPurpose.isEmpty ? nil : cleanPurpose,
            state: .preview,
            approvals: nil,
            note: "Not submitted",
            isOfficialRecord: false
        )
    }
}

// MARK: - Geometric Half-Ticket Shapes (matched notches on tear line!)

struct TicketBodyShape: InsettableShape {
    var cornerRadius: CGFloat = 14
    var notchRadius: CGFloat = 8
    var hasRightNotch: Bool = true
    var hasLeftNotch: Bool = false
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> TicketBodyShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let rc = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let r = min(cornerRadius, min(rc.width, rc.height) * 0.35)
        let nr = notchRadius
        let ny = rc.midY
        var p = Path()

        p.move(to: CGPoint(x: rc.minX + r, y: rc.minY))
        p.addLine(to: CGPoint(x: rc.maxX - (hasRightNotch ? 0 : r), y: rc.minY))
        if hasRightNotch {
            // Top-right semicircular notch half + clean right edge + bottom-right notch half
            p.addArc(center: CGPoint(x: rc.maxX, y: rc.minY), radius: nr, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: rc.maxX, y: rc.maxY - nr))
            p.addArc(center: CGPoint(x: rc.maxX, y: rc.maxY), radius: nr, startAngle: .degrees(-90), endAngle: .degrees(-180), clockwise: true)
        } else {
            p.addArc(center: CGPoint(x: rc.maxX - r, y: rc.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: rc.maxX, y: rc.maxY - r))
            p.addArc(center: CGPoint(x: rc.maxX - r, y: rc.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        }
        p.addLine(to: CGPoint(x: rc.minX + (hasLeftNotch ? nr : r), y: rc.maxY))
        if hasLeftNotch {
            p.addArc(center: CGPoint(x: rc.minX, y: rc.maxY), radius: nr, startAngle: .degrees(0), endAngle: .degrees(-90), clockwise: true)
            p.addLine(to: CGPoint(x: rc.minX, y: rc.minY + nr))
            p.addArc(center: CGPoint(x: rc.minX, y: rc.minY), radius: nr, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
        } else {
            p.addArc(center: CGPoint(x: rc.minX + r, y: rc.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            p.addLine(to: CGPoint(x: rc.minX, y: ny + nr))
            p.addLine(to: CGPoint(x: rc.minX, y: rc.minY + r))
            p.addArc(center: CGPoint(x: rc.minX + r, y: rc.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        p.closeSubpath()
        return p
    }
}

struct VerticalPerforation: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}

struct HorizontalPerforation: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

// MARK: - Signature Detachable Glass Ticket (Main Body + Detachable Stub)

struct DetachableGlassTicket: View {
    let ticket: TransitTicket
    let stubTitle: String
    let stubAction: String
    let isDryRun: Bool
    var isBusy: Bool = false
    var stubEnabled: Bool = true
    var disabledStubLabel: String = "Fix fields"
    var detachProgress: CGFloat? = nil   // Optional deterministic override (for GIF frame capture!)
    var forceHover: Bool = false         // Optional deterministic hover state (for GIF frame capture!)
    var onConfirm: () -> Void

    @StateObject private var hover = HoverTracker()
    @StateObject private var tear = TearAnimationState()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var activeTint: Color {
        ticket.state.isInactive
            ? (colorScheme == .dark ? TransitPalette.inactiveGlassDark : TransitPalette.inactiveGlassLight)
            : ticket.category.glassTint(for: colorScheme)
    }

    private var activeInk: Color {
        ticket.state.isInactive
            ? (colorScheme == .dark ? TransitPalette.inactiveInkDark : TransitPalette.inactiveInkLight)
            : ticket.category.ink(for: colorScheme)
    }

    /// 0 = attached, 1 = fully detached & faded out
    private var progress: CGFloat {
        if let override = detachProgress { return override }
        return tear.detached ? 1.0 : 0.0
    }

    private var isHovered: Bool {
        stubEnabled && (forceHover || hover.isHovered) && progress < 0.05 && !isBusy
    }

    private var showStub: Bool {
        if detachProgress != nil { return true }
        switch ticket.state {
        case .awaitingConfirmation, .preview, .failed:
            return true
        case .verifying:
            return true
        default:
            return false
        }
    }

    var body: some View {
        let notchR: CGFloat = 8.5
        let bodyShape = TicketBodyShape(
            cornerRadius: 15,
            notchRadius: notchR,
            hasRightNotch: showStub,
            hasLeftNotch: false
        )
        let stubShape = TicketBodyShape(
            cornerRadius: 15,
            notchRadius: notchR,
            hasRightNotch: false,
            hasLeftNotch: true
        )

        HStack(spacing: 0) {
            // LEFT: Main Chromatic Glass Ticket Body
            VStack(alignment: .leading, spacing: 11) {
                // Subtle institutional caption + category icon (no slashes, sentence case)
                HStack(alignment: .center) {
                    Text(headerCaption)
                        .font(TransitType.label(10.5, weight: .medium))
                        .foregroundStyle(activeInk.opacity(0.68))
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: ticket.category.symbolName())
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(activeInk.opacity(0.75))
                }

                // Oversized Hero Purpose / Destination
                Text(ticket.title)
                    .font(TransitType.display(30, weight: .semibold))
                    .tracking(-0.9)
                    .foregroundStyle(activeInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)

                // Large Tabular Departure → Return Times
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ticket.departureTime)
                            .font(TransitType.timeNumeral(29, weight: .light))
                            .tracking(-0.9)
                            .foregroundStyle(activeInk)
                        Text(ticket.departureDate)
                            .font(TransitType.label(10, weight: .medium))
                            .foregroundStyle(activeInk.opacity(0.68))
                    }
                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(activeInk.opacity(0.55))
                        .padding(.bottom, 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ticket.returnTime)
                            .font(TransitType.timeNumeral(29, weight: .light))
                            .tracking(-0.9)
                            .foregroundStyle(activeInk)
                        Text(ticket.returnDate)
                            .font(TransitType.label(10, weight: .medium))
                            .foregroundStyle(activeInk.opacity(0.68))
                    }
                    Spacer(minLength: 0)
                }

                // Destination & real status line (independent semantic status color + icon)
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ticket.destination)
                            .font(TransitType.display(12.5, weight: .medium))
                            .foregroundStyle(activeInk.opacity(0.90))
                            .lineLimit(1)
                        Text(ticket.dateLabel)
                            .font(TransitType.label(9.5, weight: .regular))
                            .foregroundStyle(activeInk.opacity(0.58))
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Image(systemName: ticket.state.symbol)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(ticket.state.label)
                            .font(TransitType.label(10, weight: .semibold))
                    }
                    .foregroundStyle(effectiveStatusInk)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(activeInk.opacity(colorScheme == .dark ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .chromaticGlass(in: bodyShape, tint: activeTint, tintOpacity: colorScheme == .dark ? 0.34 : 0.30)
            .offset(x: progress * 6)
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.80), value: progress)

            // PERFORATED TEAR SEAM + DETACHABLE GLASS STUB
            if showStub {
                ZStack(alignment: .leading) {
                    // Perforation line right along the tear seam
                    VerticalPerforation()
                        .stroke(
                            activeInk.opacity(isHovered ? 0.52 : 0.24),
                            style: StrokeStyle(lineWidth: isHovered ? 1.25 : 0.9, lineCap: .round, dash: [3.2, 4.2])
                        )
                        .frame(width: 1.5)
                        .padding(.vertical, notchR + 3)
                        .opacity(Double(max(0, 1.0 - progress * 1.4)))

                    // Detachable Confirmation Stub
                    Button {
                        guard stubEnabled && !isBusy && progress < 0.1 else { return }
                        if reduceMotion {
                            tear.detached = true
                            onConfirm()
                        } else {
                            withAnimation(.spring(response: 0.52, dampingFraction: 0.72)) {
                                tear.detached = true
                            }
                            onConfirm()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(stubEnabled ? (isDryRun ? "Dry run" : "Confirm") : "Incomplete")
                                .font(TransitType.label(9.5, weight: .medium))
                                .foregroundStyle(activeInk.opacity(stubEnabled ? 0.60 : 0.45))
                            Spacer()
                            Text(stubTitle)
                                .font(TransitType.display(21, weight: .semibold))
                                .tracking(-0.55)
                                .foregroundStyle(activeInk.opacity(stubEnabled ? 1.0 : 0.42))
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            HStack(spacing: 3) {
                                Text(stubEnabled ? stubAction : disabledStubLabel)
                                    .font(TransitType.label(10.5, weight: .semibold))
                                Image(systemName: stubEnabled ? "arrow.up.right" : "exclamationmark.circle")
                                    .font(.system(size: 9.5, weight: .bold))
                            }
                            .foregroundStyle(activeInk.opacity(stubEnabled ? 1.0 : 0.46))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 16)
                        .frame(width: 112, alignment: .leading)
                        .frame(maxHeight: .infinity)
                        .chromaticGlass(
                            in: stubShape,
                            tint: stubEnabled ? activeTint : (colorScheme == .dark ? TransitPalette.inactiveGlassDark : TransitPalette.inactiveGlassLight),
                            tintOpacity: stubEnabled ? (isHovered ? (colorScheme == .dark ? 0.48 : 0.42) : (colorScheme == .dark ? 0.36 : 0.32)) : 0.14,
                            interactive: stubEnabled
                        )
                        .shadow(
                            color: activeInk.opacity(stubEnabled && isHovered ? 0.18 : 0.05),
                            radius: stubEnabled && isHovered ? 10 : 3,
                            x: stubEnabled && isHovered ? 3 : 0,
                            y: stubEnabled && isHovered ? 4 : 2
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!stubEnabled || isBusy || progress > 0.1)
                    .onHover { hover.isHovered = $0 }
                    .accessibilityLabel(stubEnabled ? "\(stubTitle). \(stubAction)" : "\(stubTitle). Disabled: \(disabledStubLabel)")
                    // Physical tear displacement: lift on hover, separate + drop + tilt + fade on confirm!
                    .offset(
                        x: (isHovered ? 3.5 : 0) + progress * 24,
                        y: (isHovered ? -2.0 : 0) + progress * 34
                    )
                    .rotationEffect(
                        .degrees((isHovered ? 1.4 : 0) + Double(progress) * 9.5),
                        anchor: .bottomLeading
                    )
                    .opacity(Double(max(0, 1.0 - progress * 1.15)))
                    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: isHovered)
                }
                .frame(width: 112)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: ticket.state) { _, newState in
            // Smoothly reattach stub on definite pre-submission failure!
            if case .failed = newState {
                withAnimation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.76)) {
                    tear.detached = false
                }
            } else if newState == .awaitingConfirmation || newState == .preview {
                withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.78)) {
                    tear.detached = false
                }
            }
        }
    }

    private var headerCaption: String {
        if let sub = ticket.subType, !sub.isEmpty {
            return "SSN · \(ticket.passType) · \(sub)"
        }
        return "SSN · \(ticket.passType)"
    }

    private var effectiveStatusInk: Color {
        switch ticket.state {
        case .approved, .dryRunVerified:
            return colorScheme == .dark ? Color(red: 0.62, green: 0.96, blue: 0.70) : Color(red: 0.08, green: 0.36, blue: 0.16)
        case .pendingApproval, .submittedPending, .needsReview:
            return colorScheme == .dark ? Color(red: 1.0, green: 0.84, blue: 0.46) : Color(red: 0.48, green: 0.27, blue: 0.0)
        case .failed:
            return TransitPalette.statusAlert
        default:
            return activeInk.opacity(0.88)
        }
    }
}

final class TearAnimationState: ObservableObject {
    @Published var detached = false
}

// MARK: - Wallet Compact / Expandable Chromatic Glass Ticket

struct GlassWalletTicket: View {
    let ticket: TransitTicket
    var compact: Bool = false
    var expandable: Bool = true
    var initiallyExpanded: Bool = false
    var onOpenPortal: (() -> Void)? = nil

    @StateObject private var expand: ExpandState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        ticket: TransitTicket,
        compact: Bool = false,
        expandable: Bool = true,
        initiallyExpanded: Bool = false,
        onOpenPortal: (() -> Void)? = nil
    ) {
        self.ticket = ticket
        self.compact = compact
        self.expandable = expandable
        self.initiallyExpanded = initiallyExpanded
        self.onOpenPortal = onOpenPortal
        self._expand = StateObject(wrappedValue: ExpandState(expanded: initiallyExpanded))
    }

    private var tint: Color {
        ticket.state.isInactive
            ? (colorScheme == .dark ? TransitPalette.inactiveGlassDark : TransitPalette.inactiveGlassLight)
            : ticket.category.glassTint(for: colorScheme)
    }

    private var ink: Color {
        ticket.state.isInactive
            ? (colorScheme == .dark ? TransitPalette.inactiveInkDark : TransitPalette.inactiveInkLight)
            : ticket.category.ink(for: colorScheme)
    }

    private var dateRangeLabel: String {
        if ticket.departureDate == ticket.returnDate {
            return ticket.departureDate
        }
        return "\(ticket.departureDate) to \(ticket.returnDate)"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 12 : 14, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            // Top summary row
            VStack(alignment: .leading, spacing: compact ? 6 : 9) {
                HStack(alignment: .center) {
                    Text(ticket.passType)
                        .font(TransitType.label(10, weight: .medium))
                        .foregroundStyle(ink.opacity(0.68))
                        .lineLimit(1)
                    Spacer()
                    HStack(spacing: 3.5) {
                        Image(systemName: ticket.state.symbol)
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(ticket.state.label)
                            .font(TransitType.label(9.5, weight: .semibold))
                    }
                    .foregroundStyle(ink.opacity(ticket.state.isInactive ? 0.78 : 0.92))
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(ticket.title)
                        .font(TransitType.display(compact ? 19 : 24, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(ink)
                        .strikethrough(ticket.state == .cancelled || ticket.state == .rejected, color: ink.opacity(0.5))
                        .lineLimit(1)
                    Spacer()
                    HStack(spacing: 6) {
                        Text(ticket.departureTime)
                            .font(TransitType.timeNumeral(compact ? 17 : 22, weight: .light))
                            .foregroundStyle(ink)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9.5))
                            .foregroundStyle(ink.opacity(0.5))
                        Text(ticket.returnTime)
                            .font(TransitType.timeNumeral(compact ? 17 : 22, weight: .light))
                            .foregroundStyle(ink)
                    }
                }

                HStack {
                    Text(dateRangeLabel)
                        .font(TransitType.label(9.5, weight: .regular))
                        .foregroundStyle(ink.opacity(0.64))
                    Spacer()
                    if expandable {
                        Image(systemName: expand.isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.45))
                    }
                }
            }
            .padding(.horizontal, compact ? 13 : 16)
            .padding(.vertical, compact ? 11 : 13)

            if expand.isExpanded {
                HorizontalPerforation()
                    .stroke(ink.opacity(0.24), style: StrokeStyle(lineWidth: 0.9, dash: [3, 4]))
                    .frame(height: 1)
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 18) {
                        metaItem("Source", ticket.isOfficialRecord ? "SSN Portal" : "Local plan")
                        metaItem("Category", ticket.destination)
                        if let approvals = ticket.approvals {
                            metaItem("Approvals", approvals)
                        }
                        Spacer(minLength: 0)
                    }
                    if let note = ticket.note {
                        Text(note)
                            .font(.system(size: 10.5))
                            .foregroundStyle(ink.opacity(0.76))
                    }
                    if ticket.isOfficialRecord, let onOpenPortal {
                        HStack {
                            Spacer()
                            Button {
                                onOpenPortal()
                            } label: {
                                HStack(spacing: 3) {
                                    Text("Open portal record")
                                    Image(systemName: "arrow.up.right")
                                }
                                .font(TransitType.label(10.5, weight: .semibold))
                                .foregroundStyle(ink)
                                .underline()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, compact ? 13 : 16)
                .padding(.vertical, 10)
                .transition(.opacity)
            }
        }
        .chromaticGlass(in: shape, tint: tint, tintOpacity: ticket.state.isInactive ? 0.16 : 0.30)
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06), radius: compact ? 5 : 8, x: 0, y: 2)
        .contentShape(shape)
        .onTapGesture {
            guard expandable else { return }
            if reduceMotion { expand.isExpanded.toggle() }
            else { withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { expand.isExpanded.toggle() } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(ticket.title), \(ticket.passType), \(ticket.departureDate == ticket.returnDate ? "\(ticket.departureDate) \(ticket.departureTime) to \(ticket.returnTime)" : "\(ticket.departureDate) \(ticket.departureTime) to \(ticket.returnDate) \(ticket.returnTime)"), \(ticket.state.label)")
    }

    private func metaItem(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(TransitType.label(9, weight: .medium)).foregroundStyle(ink.opacity(0.58))
            Text(value).font(TransitType.label(11, weight: .medium)).foregroundStyle(ink)
        }
    }
}

final class ExpandState: ObservableObject {
    @Published var isExpanded: Bool
    init(expanded: Bool) { self.isExpanded = expanded }
}
