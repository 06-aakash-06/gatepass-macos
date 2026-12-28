import AppKit
import Foundation
import SwiftUI

// MARK: - 1. Gym Confirmation Window (Ticket-centric, deliberate submission)

struct GymConfirmationView: View {
    let targetDate: Date
    let departureTime: String
    let returnTime: String
    let place: String
    let purpose: String
    let dryRun: Bool
    let conditional: Bool
    var conflictSummary: String = "No overlapping passes found in cached records"
    let onDecision: (String) -> Void

    var body: some View {
        let ticket = TicketData.fromGymPrompt(
            targetDate: targetDate,
            departureTime: departureTime,
            returnTime: returnTime,
            place: place,
            purpose: purpose,
            conditional: conditional
        )

        VStack(alignment: .leading, spacing: 14) {
            // Swiss editorial header
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(conditional ? "01 / CONDITIONAL FRIDAY GYM" : "01 / GYM CONFIRMATION")
                        .gpSectionMeta()
                    Text("Confirm departure.")
                        .font(GPTypo.display(20, weight: .semibold))
                        .tracking(-0.5)
                }
                Spacer()
                GPBadge(
                    text: dryRun ? "DRY RUN" : "LIVE SUBMIT",
                    color: dryRun ? GPTheme.warning : GPTheme.crimson
                )
            }

            // Central Digital Gatepass Ticket
            GatepassTicketView(data: ticket, compact: false, expandable: false)

            // Conflict & safety status row
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(GPTheme.mercury)
                Text(conflictSummary)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer()
            }

            // Deliberate Liquid Glass action bar (NO defaultAction shortcut on Submit!)
            GPGlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    Button("Skip") { onDecision("skip") }
                        .buttonStyle(GPGlassButtonStyle())
                    Button("Later") { onDecision("later") }
                        .buttonStyle(GPGlassButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(dryRun ? "Verify Request" : "Submit Outpass") {
                        onDecision("submit")
                    }
                    .buttonStyle(GPPrimaryButtonStyle())
                }
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 400)
        .background(GPTheme.windowCanvas)
    }
}

// MARK: - 2. Weekend Planning Window (Swiss Editorial)

final class WeekendHoverModel: ObservableObject {
    @Published var hoveredChoice: String? = nil
}

struct WeekendPlanningView: View {
    let fridayDate: Date
    let dryRun: Bool
    let onDecision: (String) -> Void

    @StateObject private var hover = WeekendHoverModel()

    private var mondayDate: Date {
        makeISTCalendar().date(byAdding: .day, value: 3, to: fridayDate) ?? fridayDate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("01 / WEEKEND PLAN").gpSectionMeta()
                Spacer()
                GPBadge(
                    text: dryRun ? "DRY RUN" : "UPCOMING",
                    color: dryRun ? GPTheme.warning : GPTheme.homeBlue
                )
            }

            // Prominent editorial date range
            VStack(alignment: .leading, spacing: 3) {
                Text("\(makeDateFormatter("dd MMM").string(from: fridayDate)) — \(makeDateFormatter("dd MMM").string(from: mondayDate))")
                    .font(GPTypo.numeral(30, weight: .light))
                    .tracking(-0.8)
                Text("Going home this weekend? Decides whether Friday gym is prompted.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Two visually differentiated tactile choice cards
            HStack(spacing: 10) {
                choiceTile(
                    id: "going_home",
                    index: "A",
                    title: "Going Home.",
                    subtitle: "Build home pass ticket & suppress Friday gym",
                    icon: "house",
                    accent: GPTheme.homeBlue
                )
                choiceTile(
                    id: "staying",
                    index: "B",
                    title: "Staying.",
                    subtitle: "Stay in hostel & offer Friday gym tomorrow night",
                    icon: "building.2",
                    accent: GPTheme.crimson
                )
            }

            HStack {
                Text("Separate from Thursday gym prompt")
                    .font(.system(size: 10.5))
                    .foregroundStyle(GPTheme.mercury)
                Spacer()
                Button("Later") { onDecision("later") }
                    .buttonStyle(GPGlassButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 452)
        .background(GPTheme.windowCanvas)
    }

    private func choiceTile(id: String, index: String, title: String, subtitle: String, icon: String, accent: Color) -> some View {
        let hovered = hover.hoveredChoice == id
        return Button {
            onDecision(id)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Rectangle()
                    .fill(accent.opacity(hovered ? 1.0 : 0.72))
                    .frame(height: 3)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(index).gpSectionMeta()
                        Spacer()
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(accent)
                    }
                    Spacer(minLength: 4)
                    Text(title)
                        .font(GPTypo.display(20, weight: .semibold))
                        .tracking(-0.5)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .padding(13)
            }
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(GPTheme.ticketSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(hovered ? accent.opacity(0.65) : GPTheme.hairline, lineWidth: hovered ? 1.25 : 0.75)
            )
            .animation(.easeOut(duration: 0.14), value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hover.hoveredChoice = $0 ? id : (hover.hoveredChoice == id ? nil : hover.hoveredChoice) }
    }
}

// MARK: - 3. Custom Outpass Builder (Live Digital Ticket Preview)

final class HomeFormViewModel: ObservableObject {
    @Published var passType: String
    @Published var holidaySubtype: String
    @Published var departureDate: Date
    @Published var departureTime: String // Blank by default!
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

    var liveTicketData: TicketData {
        TicketData.fromDraft(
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
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: vm.pendingConfirmation != nil)
    }

    private var builderBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("01 / TICKET BUILDER").gpSectionMeta()
                    Text("New outpass.")
                        .font(GPTypo.display(21, weight: .semibold))
                        .tracking(-0.55)
                }
                Spacer()
                GPBadge(
                    text: vm.dryRun ? "DRY RUN" : "LIVE",
                    color: vm.dryRun ? GPTheme.warning : GPTheme.crimson
                )
            }

            // Two-column compact builder: controls left, LIVE ticket preview right
            HStack(alignment: .top, spacing: 16) {
                // Editable native controls
                VStack(alignment: .leading, spacing: 10) {
                    fieldRow("PASS TYPE") {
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
                        fieldRow("SUB-TYPE") {
                            Picker("", selection: $vm.holidaySubtype) {
                                ForEach(gpHolidaySubtypes, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Text(portalRuleHint(for: vm.passType))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Divider().opacity(0.5)

                    fieldRow("DEPARTURE (IST)") {
                        HStack(spacing: 8) {
                            DatePicker("", selection: $vm.departureDate, displayedComponents: .date)
                                .labelsHidden()
                                .onChange(of: vm.departureDate) { _, _ in vm.syncEveningDate() }
                            TextField("HH:MM", text: $vm.departureTime)
                                .textFieldStyle(.roundedBorder)
                                .font(GPTypo.numeral(12, weight: .regular))
                                .frame(width: 82)
                        }
                    }

                    fieldRow("RETURN (IST)") {
                        HStack(spacing: 8) {
                            DatePicker("", selection: $vm.returnDate, displayedComponents: .date)
                                .labelsHidden()
                                .disabled(vm.passType == "Evening Out Pass")
                            TextField("HH:MM", text: $vm.returnTime)
                                .textFieldStyle(.roundedBorder)
                                .font(GPTypo.numeral(12, weight: .regular))
                                .frame(width: 82)
                        }
                    }

                    fieldRow("DESTINATION") {
                        TextField("e.g. Home", text: $vm.place)
                            .textFieldStyle(.roundedBorder)
                    }

                    fieldRow("PURPOSE") {
                        TextField("e.g. Going home", text: $vm.purpose)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                .frame(width: 262)

                // Live Digital Ticket Preview (explicitly non-approved!)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("LIVE PREVIEW").gpSectionMeta()
                        Spacer()
                        Text("NOT SUBMITTED")
                            .font(.system(size: 8.5, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(GPTheme.mercury)
                    }
                    GatepassTicketView(data: vm.liveTicketData, compact: false, expandable: false)
                    Text("Preview updates live as you type. Does not imply portal approval.")
                        .font(.system(size: 10))
                        .foregroundStyle(GPTheme.mercury)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 300)
            }

            if !vm.errors.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(vm.errors, id: \.self) { err in
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle").font(.system(size: 10))
                            Text(err).font(.system(size: 10.5))
                        }
                        .foregroundStyle(GPTheme.crimson)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GPTheme.crimsonSoft)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // Floating Glass Action Bar
            GPGlassGroup(spacing: 8) {
                HStack {
                    Text("24-hour Asia/Kolkata")
                        .font(.system(size: 10.5))
                        .foregroundStyle(GPTheme.mercury)
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .buttonStyle(GPGlassButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Button(vm.dryRun ? "Review (Dry Run)" : "Continue…") {
                        if let payload = vm.buildValidatedPayload() {
                            vm.pendingConfirmation = payload
                        }
                    }
                    .buttonStyle(GPPrimaryButtonStyle())
                }
            }
        }
        .padding(20)
        .frame(width: 618)
        .background(GPTheme.windowCanvas)
    }

    private func fieldRow<C: View>(_ label: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 3.5) {
            Text(label).gpSectionMeta()
            content()
        }
    }
}

// MARK: - 4. Submission Confirmation View

struct SubmissionConfirmView: View {
    let payload: HomePassSubmission
    let dryRun: Bool
    var isSubmitting: Bool = false
    let onBack: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        let dep = parseDateString(payload.departureDate) ?? Date()
        let ret = parseDateString(payload.returnDate) ?? dep
        let preview = TicketData.fromDraft(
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
                VStack(alignment: .leading, spacing: 2) {
                    Text("02 / CONFIRM REQUEST").gpSectionMeta()
                    Text(dryRun ? "Verify ticket." : "Submit ticket.")
                        .font(GPTypo.display(21, weight: .semibold))
                        .tracking(-0.55)
                }
                Spacer()
                GPBadge(
                    text: dryRun ? "DRY RUN" : "LIVE",
                    color: dryRun ? GPTheme.warning : GPTheme.crimson
                )
            }

            GatepassTicketView(data: preview, compact: false, expandable: false)

            HStack(spacing: 6) {
                Image(systemName: dryRun ? "shield.checkered" : "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(dryRun ? GPTheme.warning : GPTheme.crimson)
                Text(dryRun
                     ? "Overlaps checked & form verified headlessly — nothing will be submitted."
                     : "Overlaps will be re-checked immediately before submitting to SSN.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GPGlassGroup(spacing: 8) {
                HStack {
                    Button("Back to Edit", action: onBack)
                        .buttonStyle(GPGlassButtonStyle())
                        .disabled(isSubmitting)
                    Spacer()
                    Button(isSubmitting ? "Working…" : (dryRun ? "Verify on Portal" : "Submit Request"), action: onConfirm)
                        .buttonStyle(GPPrimaryButtonStyle())
                        .disabled(isSubmitting)
                }
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(GPTheme.windowCanvas)
    }
}

// MARK: - 5. Feedback Dialog

struct FeedbackView: View {
    let kind: String // success | error | warning | info
    let title: String
    let message: String
    let onClose: () -> Void

    private var iconName: String {
        switch kind {
        case "success": return "checkmark.circle"
        case "error": return "xmark.octagon"
        case "warning": return "exclamationmark.triangle"
        default: return "info.circle"
        }
    }

    private var tint: Color {
        switch kind {
        case "success": return GPTheme.success
        case "error": return GPTheme.crimson
        case "warning": return GPTheme.warning
        default: return GPTheme.mercury
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: iconName)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(kind.uppercased()).gpSectionMeta()
                    Text(title)
                        .font(GPTypo.display(18, weight: .semibold))
                        .tracking(-0.4)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack {
                Spacer()
                Button("Done", action: onClose)
                    .buttonStyle(GPPrimaryButtonStyle(color: kind == "success" ? GPTheme.success : GPTheme.crimson))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 390)
        .background(GPTheme.windowCanvas)
    }
}

// MARK: - 6. Auth Expired Dialog

struct AuthExpiredView: View {
    let message: String
    let onAction: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("AUTHENTICATION").gpSectionMeta()
                Spacer()
                GPBadge(text: "EXPIRED", color: GPTheme.crimson, systemImage: "key")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Sign in again.")
                    .font(GPTypo.display(22, weight: .semibold))
                    .tracking(-0.6)
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GPGlassGroup(spacing: 8) {
                HStack {
                    Button("Dismiss") { onAction("dismiss") }
                        .buttonStyle(GPGlassButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Renew Sign-In") { onAction("login") }
                        .buttonStyle(GPPrimaryButtonStyle())
                }
            }
        }
        .padding(20)
        .frame(width: 390)
        .background(GPTheme.windowCanvas)
    }
}

// MARK: - 7. Settings Window (Native macOS, Clear Status & Dry-Run vs Live)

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
        let authInfo = authDisplayStatus(snapshot.auth, sync: snapshot.sync)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GATEPASS / PREFERENCES").gpSectionMeta()
                    Text("Settings.")
                        .font(GPTypo.display(22, weight: .semibold))
                        .tracking(-0.6)
                }
                Spacer()
                GPBadge(
                    text: snapshot.automation.scheduler_mode == "live" ? "LIVE MODE" : "DRY-RUN MODE",
                    color: snapshot.automation.scheduler_mode == "live" ? GPTheme.crimson : GPTheme.warning
                )
            }

            // Live system status strip (auth cached vs fresh, sync, weekend, agent)
            HStack(spacing: 8) {
                statusBox("AUTH", authInfo.label, authInfo.detail, authInfo.color)
                statusBox(
                    "LAST SYNC",
                    relativeSyncString(from: snapshot.sync.synced_at),
                    "\(snapshot.sync.record_count) records",
                    snapshot.sync.stale ? GPTheme.warning : GPTheme.mercury
                )
                statusBox(
                    "WEEKEND",
                    snapshot.weekend.decision == "going_home" ? "Going Home" : (snapshot.weekend.decision == "staying" ? "Hostel" : "Unset"),
                    snapshot.weekend.friday_display,
                    snapshot.weekend.decision == "going_home" ? GPTheme.homeBlue : GPTheme.mercury
                )
            }

            // Gym section
            sectionCard("REGULAR GYM SCHEDULE") {
                HStack(spacing: 8) {
                    labeledField("Depart", $vm.draft.gym_departure_time, width: 68)
                    labeledField("Return", $vm.draft.gym_return_time, width: 68)
                    labeledField("Destination", $vm.draft.gym_place, width: nil)
                    labeledField("Purpose", $vm.draft.gym_purpose, width: 88)
                }
                HStack(spacing: 6) {
                    Text("Days").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 34, alignment: .leading)
                    ForEach(0..<5, id: \.self) { idx in
                        let active = vm.draft.gym_days.contains(idx)
                        Button(gpWeekdayNames[idx]) {
                            if active { vm.draft.gym_days.removeAll { $0 == idx } }
                            else { vm.draft.gym_days.append(idx); vm.draft.gym_days.sort() }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(active ? .white : .secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(active ? GPTheme.crimson : Color.primary.opacity(0.06))
                        .clipShape(Capsule())
                    }
                    Spacer()
                    Text("Sat/Sun manual").font(.system(size: 10)).foregroundStyle(GPTheme.mercury)
                }
            }

            // Weekend & Retry
            sectionCard("WEEKEND & PROMPT RETRY") {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Ask Day").font(.system(size: 10.5)).foregroundStyle(.secondary)
                        Picker("", selection: $vm.draft.weekend_prompt_day) {
                            Text("Monday").tag(0)
                            Text("Tuesday").tag(1)
                            Text("Wednesday").tag(2)
                            Text("Thursday").tag(3)
                        }
                        .labelsHidden()
                        .frame(width: 118)
                    }
                    labeledField("Time (IST)", $vm.draft.weekend_prompt_time, width: 74)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Retry Interval").font(.system(size: 10.5)).foregroundStyle(.secondary)
                        Stepper("\(vm.draft.retry_interval_minutes) min", value: $vm.draft.retry_interval_minutes, in: 15...240, step: 15)
                            .font(.system(size: 11.5).monospacedDigit())
                    }
                    Spacer()
                }
            }

            // Home defaults
            sectionCard("HOME PASS DEFAULTS") {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pass Type").font(.system(size: 10.5)).foregroundStyle(.secondary)
                        Picker("", selection: $vm.draft.default_home_pass_type) {
                            ForEach(gpPassTypes, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                    labeledField("Return", $vm.draft.default_home_return_time, width: 68)
                    labeledField("Place", $vm.draft.default_home_place, width: nil)
                    labeledField("Purpose", $vm.draft.default_home_purpose, width: 102)
                }
            }

            // Automation toggles
            sectionCard("AUTOMATION & SYSTEM") {
                HStack {
                    Toggle("Pause automation prompts", isOn: $vm.draft.automation_paused).font(.system(size: 12))
                    Spacer()
                    GPBadge(
                        text: snapshot.automation.scheduler_loaded ? "AGENT ACTIVE" : "AGENT STOPPED",
                        color: snapshot.automation.scheduler_loaded ? GPTheme.success : GPTheme.mercury
                    )
                }
                HStack(spacing: 18) {
                    Toggle("Notifications", isOn: $vm.draft.notifications_enabled).font(.system(size: 12))
                    Toggle("Launch Gatepass at login", isOn: $vm.launchAtLogin)
                        .font(.system(size: 12))
                        .onChange(of: vm.launchAtLogin) { _, enabled in
                            if let err = BackendBridge.setLaunchAtLogin(enabled) {
                                vm.statusMessage = "Login item note: \(err)"
                                vm.isError = true
                            }
                        }
                    Spacer()
                }
            }

            if let msg = vm.statusMessage {
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(vm.isError ? GPTheme.crimson : GPTheme.success)
            }

            GPGlassGroup(spacing: 8) {
                HStack {
                    Button("Close", action: onClose)
                        .buttonStyle(GPGlassButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Save Settings") {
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
                    .buttonStyle(GPPrimaryButtonStyle())
                }
            }
        }
        .padding(20)
        .frame(width: 512)
        .background(GPTheme.windowCanvas)
    }

    private func statusBox(_ title: String, _ value: String, _ sub: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).gpSectionMeta()
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 5.5, height: 5.5)
                Text(value).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            Text(sub).font(.system(size: 9.5)).foregroundStyle(GPTheme.mercury).lineLimit(1)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GPTheme.ticketSurface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(GPTheme.hairline, lineWidth: 0.6))
    }

    private func sectionCard<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).gpSectionMeta()
            VStack(alignment: .leading, spacing: 8) {
                content()
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GPTheme.ticketSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(GPTheme.hairline, lineWidth: 0.7))
        }
    }

    private func labeledField(_ label: String, _ text: Binding<String>, width: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 10.5)).foregroundStyle(.secondary)
            if let width {
                TextField("", text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(GPTypo.numeral(11.5, weight: .regular))
                    .frame(width: width)
            } else {
                TextField("", text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5))
            }
        }
    }
}

// MARK: - 8. Wallet Pass Collection & Activity View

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

    private var filteredTickets: [TicketData] {
        let all = snapshot.recent_passes.map { TicketData.fromRecord($0) }
        switch model.filter {
        case "Upcoming":
            return snapshot.upcoming_passes.map { TicketData.fromRecord($0) }
        case "Pending":
            return all.filter { $0.status == .pendingApproval || $0.status == .uncertain }
        case "Completed":
            return all.filter { $0.status == .completed }
        case "Inactive":
            return all.filter { $0.status == .cancelled || $0.status == .rejected }
        default:
            return all
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SSN / WALLET").gpSectionMeta()
                    Text("Your passes.")
                        .font(GPTypo.display(22, weight: .semibold))
                        .tracking(-0.6)
                }
                Spacer()
                Text("\(snapshot.sync.record_count) records · \(relativeSyncString(from: snapshot.sync.synced_at))")
                    .font(.system(size: 10.5))
                    .foregroundStyle(GPTheme.mercury)
            }

            // Native Liquid Glass filter bar
            GPGlassGroup(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(filters, id: \.self) { f in
                        let selected = model.filter == f
                        Button(f) {
                            model.filter = f
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? .white : GPTheme.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(selected ? GPTheme.crimson : Color.clear)
                        .clipShape(Capsule())
                    }
                }
                .padding(3)
                .gpGlassSurface(in: Capsule(), interactive: false)
            }

            ScrollView {
                if model.filter == "Activity" {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        if snapshot.recent_logs.isEmpty {
                            emptyState("No recent log entries.")
                        } else {
                            ForEach(snapshot.recent_logs) { line in
                                Text(line.text)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(line.level == "error" ? GPTheme.crimson : .secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(line.level == "error" ? GPTheme.crimsonSoft : GPTheme.ticketSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                        }
                    }
                } else {
                    let tickets = filteredTickets
                    if tickets.isEmpty {
                        emptyState("No passes in this category.")
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(tickets.enumerated()), id: \.element.id) { idx, t in
                                GatepassTicketView(
                                    data: t,
                                    compact: true,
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
            .frame(height: 365)

            GPGlassGroup(spacing: 8) {
                HStack {
                    Button("Refresh Portal", action: onRefresh)
                        .buttonStyle(GPGlassButtonStyle())
                        .keyboardShortcut("r", modifiers: .command)
                    Text("Click any ticket to inspect details")
                        .font(.system(size: 10))
                        .foregroundStyle(GPTheme.mercury)
                    Spacer()
                    Button("Close", action: onClose)
                        .buttonStyle(GPPrimaryButtonStyle())
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(20)
        .frame(width: 472)
        .background(GPTheme.windowCanvas)
    }

    private func emptyState(_ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "ticket")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(GPTheme.mercury)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}
