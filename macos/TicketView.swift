import Foundation
import SwiftUI

// MARK: - Signature Component: Apple Wallet × Swiss Digital Gatepass Ticket

enum TicketKind {
    case gym
    case home
    case outing

    var accent: Color {
        switch self {
        case .gym: return GPTheme.crimson
        case .home: return GPTheme.homeBlue
        case .outing: return GPTheme.outingGraphite
        }
    }

    var symbol: String {
        switch self {
        case .gym: return "dumbbell"
        case .home: return "house"
        case .outing: return "arrow.up.right"
        }
    }

    var defaultTitle: String {
        switch self {
        case .gym: return "Gym."
        case .home: return "Home."
        case .outing: return "Outing."
        }
    }
}

enum TicketStatusKind: String {
    case planned = "PLANNED"
    case awaitingConfirmation = "AWAITING CONFIRM"
    case submitting = "SUBMITTING"
    case pendingApproval = "PENDING"
    case approved = "APPROVED"
    case completed = "COMPLETED"
    case cancelled = "CANCELLED"
    case rejected = "REJECTED"
    case uncertain = "NEEDS REVIEW"
    case preview = "PREVIEW"

    var label: String { rawValue }

    var symbol: String {
        switch self {
        case .planned: return "calendar"
        case .awaitingConfirmation: return "hand.tap"
        case .submitting: return "arrow.trianglehead.2.clockwise"
        case .pendingApproval: return "clock"
        case .approved: return "checkmark"
        case .completed: return "checkmark.circle"
        case .cancelled: return "slash.circle"
        case .rejected: return "xmark"
        case .uncertain: return "exclamationmark.triangle"
        case .preview: return "eye"
        }
    }

    var isDesaturated: Bool {
        self == .completed || self == .cancelled || self == .rejected
    }

    var isDashed: Bool {
        self == .planned || self == .awaitingConfirmation || self == .preview
    }

    func tint(kindAccent: Color) -> Color {
        switch self {
        case .approved: return GPTheme.success
        case .pendingApproval, .uncertain: return GPTheme.warning
        case .cancelled, .rejected: return GPTheme.mercury
        case .completed: return GPTheme.mercury
        case .planned, .awaitingConfirmation, .submitting: return kindAccent
        case .preview: return GPTheme.mercury
        }
    }

    static func fromPortal(_ raw: String) -> TicketStatusKind {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "approved": return .approved
        case "pending", "pending approval": return .pendingApproval
        case "completed": return .completed
        case "cancelled", "canceled": return .cancelled
        case "rejected": return .rejected
        case "needs_review", "needs review": return .uncertain
        default: return .pendingApproval
        }
    }
}

struct TicketData: Identifiable {
    let id: String
    let kind: TicketKind
    let passType: String
    let subType: String?
    let heroTitle: String
    let primaryDateLabel: String
    let departureTime: String
    let departureDateLabel: String
    let returnTime: String
    let returnDateLabel: String
    let destination: String
    let purpose: String?
    let status: TicketStatusKind
    let rawPortalStatus: String?
    let approvals: String?
    let note: String?
    let isOfficialRecord: Bool

    static func fromPlanned(_ p: PlannedGymSnapshot) -> TicketData {
        let depDate = parseDateString(p.date) ?? Date()
        return TicketData(
            id: "planned-\(p.date)",
            kind: .gym,
            passType: p.pass_type,
            subType: nil,
            heroTitle: p.purpose.isEmpty ? "Gym." : "\(p.purpose).",
            primaryDateLabel: formatSwissFullDate(depDate),
            departureTime: p.departure_time,
            departureDateLabel: formatSwissShortDate(depDate),
            returnTime: p.return_time,
            returnDateLabel: formatSwissShortDate(depDate),
            destination: p.place,
            purpose: p.purpose,
            status: .planned,
            rawPortalStatus: nil,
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
    ) -> TicketData {
        TicketData(
            id: "confirm-\(formatDateString(targetDate))",
            kind: .gym,
            passType: "Evening Out Pass",
            subType: conditional ? "Conditional Friday" : nil,
            heroTitle: purpose.isEmpty ? "Gym." : "\(purpose).",
            primaryDateLabel: formatSwissFullDate(targetDate),
            departureTime: departureTime,
            departureDateLabel: formatSwissShortDate(targetDate),
            returnTime: returnTime,
            returnDateLabel: formatSwissShortDate(targetDate),
            destination: place,
            purpose: purpose,
            status: .awaitingConfirmation,
            rawPortalStatus: nil,
            approvals: nil,
            note: "Not yet submitted to SSN portal",
            isOfficialRecord: false
        )
    }

    static func fromRecord(_ r: PassRecordSnapshot) -> TicketData {
        let dep = parseISODate(r.departure_iso) ?? Date()
        let ret = parseISODate(r.return_iso) ?? dep
        let lowerType = r.pass_type.lowercased()
        let kind: TicketKind
        if lowerType.contains("evening") {
            kind = .gym
        } else if lowerType.contains("weekend") || lowerType.contains("holiday") || lowerType.contains("working day") {
            kind = .home
        } else {
            kind = .outing
        }
        let hero: String
        if kind == .gym {
            hero = "Evening Out."
        } else if lowerType.contains("holiday") {
            hero = "Holiday."
        } else if lowerType.contains("weekend") {
            hero = "Weekend."
        } else {
            let days = makeISTCalendar().dateComponents([.day], from: dep, to: ret).day ?? 0
            hero = days >= 1 ? "Home." : "Outing."
        }
        return TicketData(
            id: r.id,
            kind: kind,
            passType: r.pass_type,
            subType: r.sub_type,
            heroTitle: hero,
            primaryDateLabel: formatSwissFullDate(dep),
            departureTime: formatTime24(dep),
            departureDateLabel: formatSwissShortDate(dep),
            returnTime: formatTime24(ret),
            returnDateLabel: formatSwissShortDate(ret),
            destination: r.sub_type ?? (kind == .gym ? "Evening Pass" : "Multi-day Pass"),
            purpose: nil,
            status: TicketStatusKind.fromPortal(r.status),
            rawPortalStatus: r.status,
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
    ) -> TicketData {
        let kind: TicketKind
        let lower = passType.lowercased()
        let lowerPurpose = purpose.lowercased()
        if lowerPurpose.contains("gym") {
            kind = .gym
        } else if lower.contains("working") || lower.contains("weekend") || lower.contains("holiday") || lowerPurpose.contains("home") {
            kind = .home
        } else {
            kind = .outing
        }
        let cleanPurpose = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        let hero = cleanPurpose.isEmpty
            ? kind.defaultTitle
            : (cleanPurpose.count <= 14 ? "\(cleanPurpose)." : kind.defaultTitle)
        let effectiveRet = passType == "Evening Out Pass" ? departureDate : returnDate
        let cleanDep = departureTime.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRet = returnTime.trimmingCharacters(in: .whitespacesAndNewlines)
        return TicketData(
            id: "draft-preview",
            kind: kind,
            passType: passType,
            subType: passType == "Holiday Pass" ? holidaySubtype : nil,
            heroTitle: hero,
            primaryDateLabel: formatSwissFullDate(departureDate),
            departureTime: cleanDep.isEmpty ? "--:--" : cleanDep,
            departureDateLabel: formatSwissShortDate(departureDate),
            returnTime: cleanRet.isEmpty ? "--:--" : cleanRet,
            returnDateLabel: formatSwissShortDate(effectiveRet),
            destination: place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "—" : place,
            purpose: cleanPurpose.isEmpty ? nil : cleanPurpose,
            status: .preview,
            rawPortalStatus: nil,
            approvals: nil,
            note: "Live draft — not submitted",
            isOfficialRecord: false
        )
    }
}

// MARK: - Geometric Notched Ticket Shape & Perforation

struct TicketShape: Shape {
    var cornerRadius: CGFloat = 12
    var notchRadius: CGFloat = 6.5
    var notchOffsetFromBottom: CGFloat = 54

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, min(rect.width, rect.height) / 4)
        let ny = max(r + notchRadius + 6, rect.maxY - notchOffsetFromBottom)
        let nr = notchRadius
        var p = Path()

        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        // Right side notch
        p.addLine(to: CGPoint(x: rect.maxX, y: ny - nr))
        p.addArc(center: CGPoint(x: rect.maxX, y: ny), radius: nr, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        // Left side notch
        p.addLine(to: CGPoint(x: rect.minX, y: ny + nr))
        p.addArc(center: CGPoint(x: rect.minX, y: ny), radius: nr, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct PerforatedRule: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

// MARK: - Digital Gatepass Ticket View

struct GatepassTicketView: View {
    let data: TicketData
    var compact: Bool = false
    var expandable: Bool = true
    var initiallyExpanded: Bool = false
    var onOpenPortal: (() -> Void)? = nil

    @StateObject private var expandBox: ExpandState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    init(
        data: TicketData,
        compact: Bool = false,
        expandable: Bool = true,
        initiallyExpanded: Bool = false,
        onOpenPortal: (() -> Void)? = nil
    ) {
        self.data = data
        self.compact = compact
        self.expandable = expandable
        self.initiallyExpanded = initiallyExpanded
        self.onOpenPortal = onOpenPortal
        self._expandBox = StateObject(wrappedValue: ExpandState(expanded: initiallyExpanded))
    }

    private var accentColor: Color {
        data.status.isDesaturated ? GPTheme.mercury : data.kind.accent
    }

    private var statusColor: Color {
        data.status.tint(kindAccent: data.kind.accent)
    }

    private var notchBottomOffset: CGFloat {
        expandBox.isExpanded ? 54 : (compact ? 46 : 52)
    }

    var body: some View {
        let shape = TicketShape(cornerRadius: 12, notchRadius: 6, notchOffsetFromBottom: notchBottomOffset)
        VStack(alignment: .leading, spacing: 0) {
            // Top semantic color bar (restrained Swiss edge)
            Rectangle()
                .fill(accentColor.opacity(data.status.isDesaturated ? 0.45 : 0.95))
                .frame(height: 3.0)
                .padding(.horizontal, 10)

            // Main Ticket Body
            VStack(alignment: .leading, spacing: compact ? 8 : 11) {
                // Header row: Institutional label + Pass Type + Symbol
                HStack(alignment: .center) {
                    Text(headerLine)
                        .gpSectionMeta()
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: data.kind.symbol)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(accentColor.opacity(0.85))
                }

                // Editorial Hero Title + Date
                HStack(alignment: .firstTextBaseline) {
                    Text(data.heroTitle)
                        .font(GPTypo.display(compact ? 22 : 27, weight: .semibold))
                        .tracking(-0.7)
                        .foregroundStyle(data.status.isDesaturated ? .secondary : .primary)
                        .strikethrough(data.status == .cancelled || data.status == .rejected, color: GPTheme.mercury.opacity(0.7))
                    Spacer()
                    Text(data.primaryDateLabel)
                        .font(GPTypo.meta(9.5))
                        .tracking(0.6)
                        .foregroundStyle(GPTheme.mercury)
                        .monospacedDigit()
                }

                // Oversized Departure → Return Times
                HStack(alignment: .center, spacing: 0) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("DEPARTURE").gpSectionMeta()
                        Text(data.departureTime)
                            .font(GPTypo.numeral(compact ? 25 : 31, weight: .light))
                            .tracking(-0.9)
                            .foregroundStyle(data.departureTime == "--:--" ? GPTheme.mercury.opacity(0.55) : (data.status.isDesaturated ? .secondary : .primary))
                        Text(data.departureDateLabel)
                            .font(.system(size: 9.5, weight: .medium))
                            .tracking(0.4)
                            .foregroundStyle(GPTheme.mercury)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.right")
                        .font(.system(size: compact ? 11 : 13, weight: .regular))
                        .foregroundStyle(accentColor.opacity(0.75))
                        .padding(.top, 10)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 1.5) {
                        Text("RETURN").gpSectionMeta()
                        Text(data.returnTime)
                            .font(GPTypo.numeral(compact ? 25 : 31, weight: .light))
                            .tracking(-0.9)
                            .foregroundStyle(data.returnTime == "--:--" ? GPTheme.mercury.opacity(0.55) : (data.status.isDesaturated ? .secondary : .primary))
                        Text(data.returnDateLabel)
                            .font(.system(size: 9.5, weight: .medium))
                            .tracking(0.4)
                            .foregroundStyle(GPTheme.mercury)
                            .monospacedDigit()
                    }
                }

                // Expanded detail section (reveals only real backend metadata)
                if expandBox.isExpanded {
                    VStack(alignment: .leading, spacing: 7) {
                        Rectangle()
                            .fill(GPTheme.hairlineSoft)
                            .frame(height: 0.75)
                        HStack(alignment: .top, spacing: 16) {
                            detailCell("RECORD SOURCE", data.isOfficialRecord ? "SSN Portal" : "Local Draft / Plan")
                            if let approvals = data.approvals {
                                detailCell("APPROVALS", approvals)
                            }
                            if let purpose = data.purpose {
                                detailCell("PURPOSE", purpose)
                            }
                            Spacer(minLength: 0)
                        }
                        if let note = data.note, !note.isEmpty {
                            Text(note)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        if data.isOfficialRecord, let onOpenPortal {
                            HStack {
                                Spacer()
                                Button {
                                    onOpenPortal()
                                } label: {
                                    Label("View on SSN Portal", systemImage: "arrow.up.right")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(accentColor)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 2)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.horizontal, compact ? 14 : 16)
            .padding(.top, compact ? 11 : 13)
            .padding(.bottom, compact ? 11 : 13)

            // Perforated Divider aligned with Ticket Edge Notches
            PerforatedRule()
                .stroke(
                    GPTheme.mercury.opacity(0.32),
                    style: StrokeStyle(lineWidth: 0.9, lineCap: .round, dash: [3, 4])
                )
                .frame(height: 1)
                .padding(.horizontal, 12)

            // Lower Stub: Destination + Explicit Status (text + icon, never color alone)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(data.isOfficialRecord ? "TYPE DETAIL" : "DESTINATION").gpSectionMeta()
                    Text(data.destination)
                        .font(GPTypo.display(compact ? 11.5 : 12.5, weight: .medium))
                        .foregroundStyle(data.status.isDesaturated ? .secondary : .primary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("STATUS").gpSectionMeta()
                    HStack(spacing: 3.5) {
                        Image(systemName: data.status.symbol)
                            .renderingMode(.template)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(statusColor)
                        Text(data.status.label)
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.55)
                            .foregroundColor(statusColor)
                    }
                }
            }
            .padding(.horizontal, compact ? 14 : 16)
            .frame(height: compact ? 45 : 51)
        }
        .background(data.status.isDesaturated ? GPTheme.ticketSurfaceMuted : GPTheme.ticketSurface)
        .clipShape(shape)
        .overlay(
            shape.stroke(
                data.status.isDashed ? accentColor.opacity(0.45) : GPTheme.hairline,
                style: data.status.isDashed
                    ? StrokeStyle(lineWidth: 1.0, dash: [4, 3])
                    : StrokeStyle(lineWidth: 0.75)
            )
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.075),
            radius: compact ? 6 : 10,
            x: 0,
            y: compact ? 2 : 4
        )
        .contentShape(shape)
        .onTapGesture {
            guard expandable else { return }
            if reduceMotion {
                expandBox.isExpanded.toggle()
            } else {
                withAnimation(.easeInOut(duration: 0.18)) {
                    expandBox.isExpanded.toggle()
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(data.heroTitle) \(data.passType), departing \(data.departureDateLabel) at \(data.departureTime), returning \(data.returnDateLabel) at \(data.returnTime), status \(data.status.label)")
    }

    private var headerLine: String {
        if let sub = data.subType, !sub.isEmpty {
            return "SSN / \(data.passType.uppercased()) · \(sub.uppercased())"
        }
        return "SSN / \(data.passType.uppercased())"
    }

    private func detailCell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1.5) {
            Text(label).gpSectionMeta()
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
        }
    }
}

final class ExpandState: ObservableObject {
    @Published var isExpanded: Bool
    init(expanded: Bool) { self.isExpanded = expanded }
}
