import AppKit
import Foundation
import SwiftUI

// MARK: - 1. Flagship Daily Gym Confirmation (Detachable Glass Ticket Stub)

final class GymPromptModel: ObservableObject {
    @Published var state: TicketLifecycle = .awaitingConfirmation
    @Published var errorMessage: String? = nil
    @Published var isBusy: Bool = false
}

struct GymConfirmationView: View {
    let targetDate: Date
    let departureTime: String
    let returnTime: String
    let place: String
    let purpose: String
    let dryRun: Bool
    let conditional: Bool
    var conflictSummary: String = "Portal check pending — will verify before submitting"
    var onConfirmAction: ((@escaping (TicketLifecycle, String?) -> Void) -> Void)? = nil
    var onDecision: (String) -> Void
    var forcedState: TicketLifecycle? = nil
    var detachProgress: CGFloat? = nil
    var forceHover: Bool = false

    @StateObject private var model = GymPromptModel()

    private var currentState: TicketLifecycle {
        forcedState ?? model.state
    }

    private var ticket: TransitTicket {
        TransitTicket(
            id: "gym-confirm-\(formatDateString(targetDate))",
            category: .gym,
            passType: conditional ? "Conditional Friday pass" : "Evening out pass",
            subType: nil,
            title: purpose.isEmpty ? "Gym" : purpose,
            dateLabel: formatLongDate(targetDate),
            departureTime: departureTime,
            departureDate: formatShortDate(targetDate),
            returnTime: returnTime,
            returnDate: formatShortDate(targetDate),
            destination: place,
            purpose: purpose,
            state: currentState,
            approvals: nil,
            note: nil,
            isOfficialRecord: false
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Minimal Swiss masthead — no numbers, no slashes, no trailing periods
            HStack(alignment: .firstTextBaseline) {
                Text(conditional ? "Friday departure" : "Next departure")
                    .font(TransitType.label(11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if dryRun {
                    Text("Dry run mode")
                        .font(TransitType.label(10.5, weight: .semibold))
                        .foregroundStyle(TransitPalette.statusPending)
                }
            }

            // Dominant chromatic chartreuse glass ticket + detachable stub
            DetachableGlassTicket(
                ticket: ticket,
                stubTitle: dryRun ? "Check\npass" : "Let’s\ngo",
                stubAction: dryRun ? "Verify" : "Confirm",
                isDryRun: dryRun,
                isBusy: model.isBusy || currentState == .verifying,
                detachProgress: detachProgress,
                forceHover: forceHover,
                onConfirm: handleStubConfirm
            )

            // Lifecycle feedback integrated directly beneath the ticket
            statusFooter

            // Secondary quiet actions (deliberately lighter weight than the ticket)
            HStack(spacing: 18) {
                if isFinalState {
                    Spacer()
                    TransitTextButton(title: "Done", weight: .semibold) {
                        onDecision(finalActionName)
                    }
                } else {
                    TransitTextButton(title: "Skip today", systemImage: "forward.end", tint: .secondary) {
                        onDecision("skip")
                    }
                    TransitTextButton(title: "Remind me later", systemImage: "clock", tint: .secondary) {
                        onDecision("later")
                    }
                    .keyboardShortcut(.cancelAction)
                    Spacer()
                }
            }
            .padding(.top, 2)
        }
        .padding(22)
        .frame(width: 472)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }

    @ViewBuilder
    private var statusFooter: some View {
        switch currentState {
        case .verifying:
            HStack(spacing: 6) {
                Image(systemName: "arrow.trianglehead.2.clockwise")
                    .font(.system(size: 10.5))
                Text(dryRun ? "Checking overlaps and verifying form headlessly…" : "Submitting request to SSN portal…")
                    .font(.system(size: 11))
            }
            .foregroundStyle(.secondary)
        case .dryRunVerified:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(TransitPalette.statusApproved)
                Text("Dry-run verified on portal. No request was submitted.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
            }
        case .submittedPending:
            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 11))
                    .foregroundStyle(TransitPalette.statusPending)
                Text("Portal acknowledged request. Awaiting approval.")
                    .font(.system(size: 11, weight: .medium))
            }
        case .needsReview:
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(TransitPalette.statusPending)
                Text("Submission outcome uncertain. Check portal manually — automatic retry disabled.")
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
            }
        case .failed(let msg):
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(TransitPalette.statusAlert)
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(TransitPalette.statusAlert)
                    .lineLimit(2)
            }
        default:
            HStack(spacing: 6) {
                Image(systemName: "shield")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Text(conflictSummary)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var isFinalState: Bool {
        switch currentState {
        case .dryRunVerified, .submittedPending, .needsReview: return true
        default: return false
        }
    }

    private var finalActionName: String {
        switch currentState {
        case .dryRunVerified, .submittedPending: return "submit"
        default: return "later"
        }
    }

    private func handleStubConfirm() {
        model.isBusy = true
        model.state = .verifying
        if let handler = onConfirmAction {
            handler { nextState, err in
                model.isBusy = false
                model.errorMessage = err
                model.state = nextState
            }
        } else {
            // Standalone dialog mode: hand decision back to Python backend immediately
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.56) {
                onDecision("submit")
            }
        }
    }
}

// MARK: - 2. Weekend Planner (Two Expressive Chromatic Glass Tickets)

struct WeekendPlanningView: View {
    let fridayDate: Date
    let dryRun: Bool
    var referenceNow: Date = Date()
    let onDecision: (String) -> Void

    @StateObject private var hoverHome = HoverTracker()
    @StateObject private var hoverStay = HoverTracker()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var mondayDate: Date {
        makeISTCalendar().date(byAdding: .day, value: 3, to: fridayDate) ?? fridayDate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Weekend planner")
                        .font(TransitType.label(11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if dryRun {
                        Text("Dry run")
                            .font(TransitType.label(10.5, weight: .semibold))
                            .foregroundStyle(TransitPalette.statusPending)
                    }
                }
                Text("\(makeDateFormatter("d MMM").string(from: fridayDate)) – \(makeDateFormatter("d MMM").string(from: mondayDate))")
                    .font(TransitType.timeNumeral(34, weight: .light))
                    .tracking(-1.0)
                Text(weekendFallbackNote(for: fridayDate, now: referenceNow))
                    .font(TransitType.label(11.5, weight: .regular))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                weekendTicketChoice(
                    category: .home,
                    title: "Going\nhome",
                    detail: "Opens home ticket builder",
                    icon: "house",
                    hovered: hoverHome.isHovered
                ) {
                    onDecision("going_home")
                }
                .onHover { hoverHome.isHovered = $0 }

                weekendTicketChoice(
                    category: .gym,
                    title: "Staying\nin hostel",
                    detail: "Friday gym remains eligible",
                    icon: "figure.run",
                    hovered: hoverStay.isHovered
                ) {
                    onDecision("staying")
                }
                .onHover { hoverStay.isHovered = $0 }
            }

            HStack {
                Spacer()
                TransitTextButton(title: "Decide later", systemImage: "clock", tint: .secondary) {
                    onDecision("later")
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 472)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }

    private func weekendTicketChoice(
        category: TicketCategory,
        title: String,
        detail: String,
        icon: String,
        hovered: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let tint = category.glassTint(for: colorScheme)
        let ink = category.ink(for: colorScheme)
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(ink)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ink.opacity(hovered ? 0.95 : 0.45))
                }
                Spacer(minLength: 10)
                Text(title)
                    .font(TransitType.display(23, weight: .semibold))
                    .tracking(-0.6)
                    .foregroundStyle(ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                HorizontalPerforation()
                    .stroke(ink.opacity(0.24), style: StrokeStyle(lineWidth: 0.9, dash: [3, 4]))
                    .frame(height: 1)
                Text(detail)
                    .font(TransitType.label(10.5, weight: .medium))
                    .foregroundStyle(ink.opacity(0.78))
                    .lineLimit(2)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 164, alignment: .topLeading)
            .chromaticGlass(in: shape, tint: tint, tintOpacity: hovered ? 0.42 : 0.30, interactive: true)
            .offset(y: hovered ? -2.5 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.74), value: hovered)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Ticket Builder (Two-Column Form + Live Chromatic Glass Ticket)

final class HomeFormViewModel: ObservableObject {
    @Published var passType: String
    @Published var holidaySubtype: String
    @Published var departureDate: Date
    @Published var departureTime: String // Intentionally blank for new home passes!
    @Published var returnDate: Date
    @Published var returnTime: String
    @Published var place: String
    @Published var purpose: String
    @Published var errors: [String] = []
    @Published var pendingConfirmation: HomePassSubmission? = nil
    let dryRun: Bool

    init(
        passType: String = "Working Day Pass",
        holidaySubtype: String = "Study Holiday",
        departureDate: Date,
        departureTime: String = "",
        returnDate: Date,
        returnTime: String = "08:00",
        place: String = "Home",
        purpose: String = "Going home",
        dryRun: Bool = true
    ) {
        self.passType = passType
        self.holidaySubtype = holidaySubtype
        self.departureDate = departureDate
        self.departureTime = departureTime
        self.returnDate = returnDate
        self.returnTime = returnTime
        self.place = place
        self.purpose = purpose
        self.dryRun = dryRun
    }

    func syncEveningDate() {
        if passType == "Evening Out Pass" {
            returnDate = departureDate
        }
    }

    var liveTicket: TransitTicket {
        TransitTicket.fromDraft(
            passType: passType,
            holidaySubtype: holidaySubtype,
            departureDate: departureDate,
            departureTime: departureTime,
            returnDate: returnDate,
            returnTime: returnTime,
            place: place,
            purpose: purpose
        )
    }

    func buildValidatedPayload() -> HomePassSubmission? {
        let errs = validateHomePass(
            passType: passType,
            holidaySubtype: holidaySubtype,
            departureDate: departureDate,
            departureTime: departureTime,
            returnDate: returnDate,
            returnTime: returnTime,
            place: place,
            purpose: purpose
        )
        errors = errs
        guard errs.isEmpty,
              let dHM = parseTimeHM(departureTime),
              let rHM = parseTimeHM(returnTime)
        else { return nil }
        let finalRetDate = passType == "Evening Out Pass" ? departureDate : returnDate
        return HomePassSubmission(
            action: "submit",
            passType: passType,
            holidaySubtype: passType == "Holiday Pass" ? holidaySubtype : nil,
            departureDate: formatDateString(departureDate),
            departureTime: formatHM(dHM),
            returnDate: formatDateString(finalRetDate),
            returnTime: formatHM(rHM),
            place: place.trimmingCharacters(in: .whitespacesAndNewlines),
            purpose: purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}

struct HomePassFormView: View {
    @ObservedObject var vm: HomeFormViewModel
    var isSubmitting: Bool = false
    var onCancel: () -> Void
    var onConfirmed: (HomePassSubmission) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let payload = vm.pendingConfirmation {
                SubmissionConfirmView(
                    payload: payload,
                    dryRun: vm.dryRun,
                    isSubmitting: isSubmitting,
                    onBack: { vm.pendingConfirmation = nil },
                    onConfirm: { onConfirmed(payload) }
                )
            } else {
                builderBody
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84), value: vm.pendingConfirmation != nil)
    }

    private var builderBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Build a pass")
                    .font(TransitType.display(23, weight: .semibold))
                    .tracking(-0.6)
                Spacer()
                if vm.dryRun {
                    Text("Dry run mode")
                        .font(TransitType.label(10.5, weight: .semibold))
                        .foregroundStyle(TransitPalette.statusPending)
                }
            }

            HStack(alignment: .top, spacing: 22) {
                // LEFT: Clean minimal native controls (no boxy card nesting)
                VStack(alignment: .leading, spacing: 12) {
                    inputLine("Pass type") {
                        Picker("", selection: $vm.passType) {
                            ForEach(gpPassTypes, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onChange(of: vm.passType) { _, _ in
                            vm.syncEveningDate()
                            vm.errors = []
                        }
                    }

                    if vm.passType == "Holiday Pass" {
                        inputLine("Holiday sub-type") {
                            Picker("", selection: $vm.holidaySubtype) {
                                ForEach(gpHolidaySubtypes, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Text(portalRuleHint(for: vm.passType))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Divider().opacity(0.45)

                    inputLine("Departure (IST)") {
                        HStack(spacing: 8) {
                            DatePicker("", selection: $vm.departureDate, displayedComponents: .date)
                                .labelsHidden()
                                .onChange(of: vm.departureDate) { _, _ in vm.syncEveningDate() }
                            TextField("HH:MM", text: $vm.departureTime)
                                .textFieldStyle(.plain)
                                .font(TransitType.timeNumeral(13, weight: .regular))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(width: 78)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }

                    inputLine("Return (IST)") {
                        HStack(spacing: 8) {
                            DatePicker("", selection: $vm.returnDate, displayedComponents: .date)
                                .labelsHidden()
                                .disabled(vm.passType == "Evening Out Pass")
                            TextField("HH:MM", text: $vm.returnTime)
                                .textFieldStyle(.plain)
                                .font(TransitType.timeNumeral(13, weight: .regular))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(width: 78)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }

                    inputLine("Destination") {
                        TextField("Home", text: $vm.place)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5.5)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                    inputLine("Purpose") {
                        TextField("Going home", text: $vm.purpose)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5.5)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                .frame(width: 248)

                // RIGHT: Live Chromatic Glass Ticket with integrated Review stub
                VStack(alignment: .leading, spacing: 8) {
                    Text("Live ticket preview")
                        .font(TransitType.label(10.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    DetachableGlassTicket(
                        ticket: vm.liveTicket,
                        stubTitle: "Review",
                        stubAction: "Next",
                        isDryRun: vm.dryRun,
                        onConfirm: {
                            if let payload = vm.buildValidatedPayload() {
                                vm.pendingConfirmation = payload
                            }
                        }
                    )

                    Text("Enter departure time manually. Preview never implies approval.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !vm.errors.isEmpty {
                        VStack(alignment: .leading, spacing: 2.5) {
                            ForEach(vm.errors, id: \.self) { err in
                                Text("• \(err)")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(TransitPalette.statusAlert)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .frame(width: 416)
            }

            HStack {
                TransitTextButton(title: "Cancel", tint: .secondary, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Text("24-hour Asia/Kolkata")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(22)
        .frame(width: 730)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }

    private func inputLine<C: View>(_ label: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(TransitType.label(10.5, weight: .medium))
                .foregroundStyle(.secondary)
            content()
        }
    }
}

// MARK: - 4. Final Submission Confirmation (with Detachable Stub)

struct SubmissionConfirmView: View {
    let payload: HomePassSubmission
    let dryRun: Bool
    var isSubmitting: Bool = false
    let onBack: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        let dep = parseDateString(payload.departureDate) ?? Date()
        let ret = parseDateString(payload.returnDate) ?? dep
        let preview = TransitTicket.fromDraft(
            passType: payload.passType,
            holidaySubtype: payload.holidaySubtype,
            departureDate: dep,
            departureTime: payload.departureTime,
            returnDate: ret,
            returnTime: payload.returnTime,
            place: payload.place,
            purpose: payload.purpose
        )

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(dryRun ? "Final dry-run check" : "Confirm submission")
                    .font(TransitType.display(22, weight: .semibold))
                    .tracking(-0.55)
                Spacer()
                Text(dryRun ? "Dry run" : "Live")
                    .font(TransitType.label(10.5, weight: .semibold))
                    .foregroundStyle(dryRun ? TransitPalette.statusPending : TransitPalette.statusAlert)
            }

            DetachableGlassTicket(
                ticket: preview,
                stubTitle: dryRun ? "Verify\nticket" : "Send\nrequest",
                stubAction: dryRun ? "Check" : "Submit",
                isDryRun: dryRun,
                isBusy: isSubmitting,
                onConfirm: {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.56) {
                        onConfirm()
                    }
                }
            )

            Text(dryRun
                 ? "Checks overlaps and fills the portal form headlessly. Nothing will be submitted."
                 : "Overlaps will be re-checked right before submitting this request to SSN.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                TransitTextButton(title: "Back to edit", systemImage: "chevron.left", tint: .secondary, action: onBack)
                    .disabled(isSubmitting)
                Spacer()
            }
        }
        .padding(22)
        .frame(width: 472)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }
}

// MARK: - 5. Feedback & Auth Expiry Windows (Glass Transit aesthetic)

struct FeedbackView: View {
    let kind: String
    let title: String
    let message: String
    let onClose: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var tint: Color {
        switch kind {
        case "success": return TransitPalette.gymGlassLight
        case "error": return TransitPalette.homeGlassLight
        case "warning": return Color(red: 0.96, green: 0.82, blue: 0.54)
        default: return TransitPalette.outingGlassLight
        }
    }

    private var icon: String {
        switch kind {
        case "success": return "checkmark.circle"
        case "error": return "xmark.circle"
        case "warning": return "exclamationmark.triangle"
        default: return "info.circle"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .light))
                Text(title)
                    .font(TransitType.display(20, weight: .semibold))
                    .tracking(-0.5)
                Text(message)
                    .font(.system(size: 12))
                    .opacity(0.84)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.92) : Color(red: 0.14, green: 0.14, blue: 0.16))
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .chromaticGlass(in: shape, tint: tint, tintOpacity: colorScheme == .dark ? 0.22 : 0.34)

            HStack {
                Spacer()
                TransitTextButton(title: "Done", weight: .semibold, action: onClose)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 390)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }
}

struct AuthExpiredView: View {
    let message: String
    let onAction: (String) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let ink = colorScheme == .dark ? TransitPalette.homeInkDark : TransitPalette.homeInkLight
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Authentication")
                        .font(TransitType.label(10.5, weight: .medium))
                        .foregroundStyle(ink.opacity(0.68))
                    Spacer()
                    Image(systemName: "key")
                        .font(.system(size: 13))
                        .foregroundStyle(ink)
                }
                Text("Sign in again")
                    .font(TransitType.display(24, weight: .semibold))
                    .tracking(-0.6)
                    .foregroundStyle(ink)
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(ink.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .chromaticGlass(in: shape, tint: TicketCategory.home.glassTint(for: colorScheme), tintOpacity: 0.34)

            HStack {
                TransitTextButton(title: "Dismiss", tint: .secondary) {
                    onAction("dismiss")
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                TransitTextButton(title: "Renew Microsoft sign-in", systemImage: "arrow.up.right", tint: ink, weight: .semibold) {
                    onAction("login")
                }
            }
        }
        .padding(18)
        .frame(width: 390)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }
}

// MARK: - 6. Wallet & Pass History (Editorial Underline Tabs + Layered Glass Tickets)

final class WalletFilterModel: ObservableObject {
    @Published var filter: String
    init(filter: String) { self.filter = filter }
}

struct PassesAndLogsView: View {
    let snapshot: DashboardSnapshot
    var expandFirstTicket: Bool = false
    let onRefresh: () -> Void
    let onOpenPortal: () -> Void
    let onClose: () -> Void

    @StateObject private var model: WalletFilterModel
    private let filters = ["All", "Upcoming", "Pending", "Completed", "Inactive", "Activity"]

    init(
        snapshot: DashboardSnapshot,
        initialFilter: String = "All",
        expandFirstTicket: Bool = false,
        onRefresh: @escaping () -> Void,
        onOpenPortal: @escaping () -> Void = {},
        onClose: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.expandFirstTicket = expandFirstTicket
        self.onRefresh = onRefresh
        self.onOpenPortal = onOpenPortal
        self.onClose = onClose
        self._model = StateObject(wrappedValue: WalletFilterModel(filter: initialFilter))
    }

    private var filteredTickets: [TransitTicket] {
        let all = snapshot.recent_passes.map { TransitTicket.fromRecord($0) }
        switch model.filter {
        case "Upcoming": return snapshot.upcoming_passes.map { TransitTicket.fromRecord($0) }
        case "Pending": return all.filter { $0.state == .pendingApproval || $0.state == .needsReview }
        case "Completed": return all.filter { $0.state == .completed }
        case "Inactive": return all.filter { $0.state == .cancelled || $0.state == .rejected }
        default: return all
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Wallet")
                        .font(TransitType.display(26, weight: .semibold))
                        .tracking(-0.7)
                    Text("\(snapshot.sync.record_count) portal records · synced \(relativeSyncString(from: snapshot.sync.synced_at))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                TransitIconButton(systemImage: "arrow.clockwise", help: "Refresh portal (⌘R)", action: onRefresh)
            }

            // Editorial text tabs with underline indicator (NO pills!)
            HStack(spacing: 15) {
                ForEach(filters, id: \.self) { f in
                    let active = model.filter == f
                    Button {
                        model.filter = f
                    } label: {
                        VStack(spacing: 5) {
                            Text(f)
                                .font(TransitType.label(11.5, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? .primary : .secondary)
                                .lineLimit(1)
                                .fixedSize()
                            Rectangle()
                                .fill(active ? Color.primary : Color.clear)
                                .frame(height: 1.5)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.75)
            }

            ScrollView {
                if model.filter == "Activity" {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        if snapshot.recent_logs.isEmpty {
                            emptyWallet("No recent log entries.")
                        } else {
                            ForEach(snapshot.recent_logs) { line in
                                Text(line.text)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(line.level == "error" ? TransitPalette.statusAlert : .secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 3)
                                Divider().opacity(0.3)
                            }
                        }
                    }
                } else {
                    let tickets = filteredTickets
                    if tickets.isEmpty {
                        emptyWallet("No tickets in this view.")
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(Array(tickets.enumerated()), id: \.element.id) { idx, t in
                                let isUpcoming = !t.state.isInactive && (t.state == .approved || t.state == .pendingApproval)
                                GlassWalletTicket(
                                    ticket: t,
                                    compact: !isUpcoming,
                                    expandable: true,
                                    initiallyExpanded: expandFirstTicket && idx == 0,
                                    onOpenPortal: onOpenPortal
                                )
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .frame(height: 390)

            HStack {
                Text("Select any ticket to inspect details")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
                TransitTextButton(title: "Close", weight: .semibold, action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 500)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }

    private func emptyWallet(_ message: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "ticket")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}

// MARK: - 7. Settings (Typography & Separators — Zero Grey Card Clutter)

final class SettingsViewModel: ObservableObject {
    @Published var draft: GatepassSettingsDTO
    @Published var launchAtLogin: Bool = BackendBridge.launchAtLoginEnabled
    @Published var statusMessage: String? = nil
    @Published var isError: Bool = false

    init(draft: GatepassSettingsDTO) { self.draft = draft }
}

struct SettingsView: View {
    @StateObject private var vm: SettingsViewModel
    let snapshot: DashboardSnapshot
    let onSave: (GatepassSettingsDTO, @escaping (Result<GatepassSettingsDTO, BridgeError>) -> Void) -> Void
    let onClose: () -> Void

    init(
        draft: GatepassSettingsDTO,
        snapshot: DashboardSnapshot,
        onSave: @escaping (GatepassSettingsDTO, @escaping (Result<GatepassSettingsDTO, BridgeError>) -> Void) -> Void,
        onClose: @escaping () -> Void
    ) {
        self._vm = StateObject(wrappedValue: SettingsViewModel(draft: draft))
        self.snapshot = snapshot
        self.onSave = onSave
        self.onClose = onClose
    }

    var body: some View {
        let auth = authFreshness(snapshot.auth, sync: snapshot.sync)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Settings")
                    .font(TransitType.display(26, weight: .semibold))
                    .tracking(-0.7)
                Spacer()
                Text(snapshot.automation.scheduler_mode == "live" ? "Live execution" : "Dry-run mode")
                    .font(TransitType.label(11, weight: .semibold))
                    .foregroundStyle(snapshot.automation.scheduler_mode == "live" ? TransitPalette.statusAlert : TransitPalette.statusPending)
            }

            // Explicit status summary: scheduler vs paused vs mode vs auth freshness
            VStack(spacing: 6) {
                statusRow("Authentication", "\(auth.label) — \(auth.detail)", auth.color)
                statusRow("Last sync", "\(relativeSyncString(from: snapshot.sync.synced_at)) · \(snapshot.sync.record_count) records", snapshot.sync.stale ? TransitPalette.statusPending : TransitPalette.statusMuted)
                statusRow("Scheduler", snapshot.automation.scheduler_loaded ? "Running (every 15 min)" : "Stopped (LaunchAgent unloaded)", snapshot.automation.scheduler_loaded ? TransitPalette.statusApproved : TransitPalette.statusMuted)
                statusRow("Prompts", vm.draft.automation_paused ? "Paused" : "Enabled", vm.draft.automation_paused ? TransitPalette.statusPending : TransitPalette.statusApproved)
                statusRow("Weekend decision", "\(weekendLabel(snapshot.weekend.decision)) · \(snapshot.weekend.source)", TransitPalette.statusMuted)
            }

            Divider().opacity(0.45)

            // Gym schedule
            sectionBlock("Gym schedule") {
                HStack(spacing: 10) {
                    compactField("Depart", $vm.draft.gym_departure_time, width: 66)
                    compactField("Return", $vm.draft.gym_return_time, width: 66)
                    compactField("Destination", $vm.draft.gym_place, width: nil)
                    compactField("Purpose", $vm.draft.gym_purpose, width: 84)
                }
                HStack(spacing: 10) {
                    ForEach(0..<5, id: \.self) { idx in
                        let active = vm.draft.gym_days.contains(idx)
                        Button(gpWeekdayNames[idx]) {
                            if active { vm.draft.gym_days.removeAll { $0 == idx } }
                            else { vm.draft.gym_days.append(idx); vm.draft.gym_days.sort() }
                        }
                        .buttonStyle(.plain)
                        .font(TransitType.label(11.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? .primary : .secondary)
                        .padding(.bottom, 2)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(active ? TransitPalette.gymInkLight : Color.clear)
                                .frame(height: 1.5)
                        }
                    }
                    Spacer()
                    Text("Sat & Sun manual")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }

            Divider().opacity(0.45)

            // Weekend & retry
            sectionBlock("Weekend planning") {
                HStack(alignment: .center, spacing: 14) {
                    Picker("Ask on", selection: $vm.draft.weekend_prompt_day) {
                        Text("Monday").tag(0)
                        Text("Tuesday").tag(1)
                        Text("Wednesday").tag(2)
                        Text("Thursday").tag(3)
                    }
                    .frame(width: 170)
                    HStack(spacing: 6) {
                        Text("At").font(.system(size: 11)).foregroundStyle(.secondary)
                        TextField("20:00", text: $vm.draft.weekend_prompt_time)
                            .textFieldStyle(.plain)
                            .font(TransitType.timeNumeral(12, weight: .regular))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .frame(width: 62)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    Stepper("Retry \(vm.draft.retry_interval_minutes)m", value: $vm.draft.retry_interval_minutes, in: 15...240, step: 15)
                        .font(.system(size: 11.5).monospacedDigit())
                    Spacer()
                }
            }

            Divider().opacity(0.45)

            // Home defaults
            sectionBlock("Home pass defaults") {
                HStack(alignment: .center, spacing: 12) {
                    Picker("Type", selection: $vm.draft.default_home_pass_type) {
                        ForEach(gpPassTypes, id: \.self) { Text($0).tag($0) }
                    }
                    .frame(width: 185)
                    HStack(spacing: 5) {
                        Text("Return").font(.system(size: 11)).foregroundStyle(.secondary)
                        TextField("08:00", text: $vm.draft.default_home_return_time)
                            .textFieldStyle(.plain)
                            .font(TransitType.timeNumeral(12, weight: .regular))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .frame(width: 62)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    TextField("Home", text: $vm.draft.default_home_place)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }

            Divider().opacity(0.45)

            // Native toggles
            VStack(alignment: .leading, spacing: 7) {
                Toggle("Pause automation prompts", isOn: $vm.draft.automation_paused)
                    .font(.system(size: 12))
                Toggle("Enable macOS notifications", isOn: $vm.draft.notifications_enabled)
                    .font(.system(size: 12))
                Toggle("Launch Gatepass at login", isOn: $vm.launchAtLogin)
                    .font(.system(size: 12))
                    .onChange(of: vm.launchAtLogin) { _, enabled in
                        if let err = BackendBridge.setLaunchAtLogin(enabled) {
                            vm.statusMessage = "Login item note: \(err)"
                            vm.isError = true
                        }
                    }
            }

            if let msg = vm.statusMessage {
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(vm.isError ? TransitPalette.statusAlert : TransitPalette.statusApproved)
            }

            HStack {
                TransitTextButton(title: "Close", tint: .secondary, action: onClose)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                TransitTextButton(title: "Save settings", systemImage: "checkmark", weight: .semibold) {
                    onSave(vm.draft) { result in
                        switch result {
                        case .success:
                            vm.statusMessage = "Settings saved to settings.json."
                            vm.isError = false
                        case .failure(let err):
                            vm.statusMessage = err.message
                            vm.isError = true
                        }
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 500)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
    }

    private func statusRow(_ label: String, _ value: String, _ dotColor: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .leading)
            Circle().fill(dotColor).frame(width: 5.5, height: 5.5)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
            Spacer()
        }
    }

    private func sectionBlock<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(TransitType.label(11.5, weight: .semibold))
                .foregroundStyle(.primary)
            content()
        }
    }

    private func compactField(_ label: String, _ text: Binding<String>, width: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
            let field = TextField("", text: text)
                .textFieldStyle(.plain)
                .font(TransitType.timeNumeral(12, weight: .regular))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            if let width { field.frame(width: width) } else { field }
        }
    }

    private func weekendLabel(_ d: String) -> String {
        switch d {
        case "going_home": return "Going home"
        case "staying": return "Staying in hostel"
        default: return "Undecided"
        }
    }
}
