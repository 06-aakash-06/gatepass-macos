import AppKit
import Foundation
import SwiftUI

// MARK: - 1. Daily Gym Confirmation Dialog

struct GymConfirmationView: View {
    let targetDate: Date
    let departureTime: String
    let returnTime: String
    let place: String
    let purpose: String
    let dryRun: Bool
    let conditional: Bool
    let onDecision: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GPHeaderBrand(
                title: conditional ? "Friday Gym Outpass" : "Gym Outpass",
                subtitle: formatLongDate(targetDate),
                badgeText: dryRun ? "DRY RUN" : (conditional ? "CONDITIONAL" : nil),
                badgeColor: dryRun ? GPTheme.warning : GPTheme.crimson,
                iconName: "figure.run"
            )

            GPCard(elevated: true) {
                VStack(spacing: 12) {
                    // Prominent time timeline
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("DEPARTURE")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.tertiary)
                            Text(format12Hour(departureTime))
                                .font(.system(size: 20, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            Circle().fill(GPTheme.crimson.opacity(0.6)).frame(width: 5, height: 5)
                            Rectangle().fill(GPTheme.hairline).frame(width: 48, height: 1.5)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(GPTheme.crimson)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("RETURN")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.tertiary)
                            Text(format12Hour(returnTime))
                                .font(.system(size: 20, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                    }

                    Divider().opacity(0.6)

                    HStack(spacing: 16) {
                        Label {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Destination").font(.system(size: 10)).foregroundStyle(.tertiary)
                                Text(place).font(.system(size: 12.5, weight: .medium))
                            }
                        } icon: {
                            Image(systemName: "mappin.and.ellipse").foregroundStyle(GPTheme.crimson)
                        }
                        Spacer()
                        Label {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Purpose").font(.system(size: 10)).foregroundStyle(.tertiary)
                                Text(purpose).font(.system(size: 12.5, weight: .medium))
                            }
                        } icon: {
                            Image(systemName: "dumbbell.fill").foregroundStyle(GPTheme.crimson)
                        }
                        Spacer()
                    }

                    HStack {
                        GPBadge(text: "Evening Out Pass", color: .secondary, systemImage: "clock")
                        Spacer()
                        Text("Same day · IST")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            if dryRun {
                HStack(spacing: 6) {
                    Image(systemName: "shield.checkered").font(.system(size: 11)).foregroundStyle(GPTheme.warning)
                    Text("Dry-run mode: form will be verified on the portal without submitting.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Button("Skip Date") { onDecision("skip") }
                    .buttonStyle(GPSecondaryButtonStyle())
                Spacer()
                Button("Later (60m)") { onDecision("later") }
                    .buttonStyle(GPSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(dryRun ? "Verify Request" : "Submit Outpass") { onDecision("submit") }
                    .buttonStyle(GPPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 400)
        .background(.regularMaterial)
    }
}

// MARK: - 2. Wednesday Weekend Planning Dialog

final class WeekendHoverModel: ObservableObject {
    @Published var hoveredChoice: String? = nil
}

struct WeekendPlanningView: View {
    let fridayDate: Date
    let dryRun: Bool
    let onDecision: (String) -> Void

    @StateObject private var hover = WeekendHoverModel()

    var mondayDate: Date {
        makeISTCalendar().date(byAdding: .day, value: 3, to: fridayDate) ?? fridayDate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GPHeaderBrand(
                title: "Weekend Planning",
                subtitle: "\(formatHumanDate(fridayDate)) – \(formatHumanDate(mondayDate))",
                badgeText: dryRun ? "DRY RUN" : "UPCOMING",
                badgeColor: dryRun ? GPTheme.warning : GPTheme.crimson,
                iconName: "calendar"
            )

            Text("Are you heading home this weekend? This determines whether a Friday gym prompt is scheduled.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                choiceCard(
                    id: "going_home",
                    title: "Going Home",
                    subtitle: "Open custom pass form & suppress Friday gym",
                    icon: "house.fill",
                    accent: GPTheme.crimson
                )
                choiceCard(
                    id: "staying",
                    title: "Staying in Hostel",
                    subtitle: "Offer Friday gym outpass tomorrow night",
                    icon: "building.2.fill",
                    accent: GPTheme.success
                )
            }

            HStack {
                Text("Separate from Thursday gym request")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Remind Me Later") { onDecision("later") }
                    .buttonStyle(GPSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 440)
        .background(.regularMaterial)
    }

    private func choiceCard(id: String, title: String, subtitle: String, icon: String, accent: Color) -> some View {
        let hovered = hover.hoveredChoice == id
        return Button {
            onDecision(id)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.opacity(hovered ? 0.22 : 0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(hovered ? accent.opacity(0.08) : GPTheme.cardFillElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(hovered ? accent.opacity(0.55) : GPTheme.hairline, lineWidth: hovered ? 1.25 : 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .scaleEffect(hovered ? 1.01 : 1.0)
            .animation(.easeOut(duration: 0.14), value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hover.hoveredChoice = $0 ? id : (hover.hoveredChoice == id ? nil : hover.hoveredChoice) }
    }
}

// MARK: - 3. Custom Home Pass Form + 4. Submission Confirmation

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
                formBody
            }
        }
        .animation(.easeInOut(duration: 0.16), value: vm.pendingConfirmation != nil)
    }

    private var formBody: some View {
        VStack(alignment: .leading, spacing: 13) {
            GPHeaderBrand(
                title: "Custom Outpass",
                subtitle: "Create a home or custom portal request (IST)",
                badgeText: vm.dryRun ? "DRY RUN" : "LIVE",
                badgeColor: vm.dryRun ? GPTheme.warning : GPTheme.crimson,
                iconName: "doc.badge.plus"
            )

            GPCard {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Pass Type")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                            .gridColumnAlignment(.trailing)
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
                        GridRow {
                            Text("Sub-type")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                            Picker("", selection: $vm.holidaySubtype) {
                                ForEach(gpHolidaySubtypes, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    GridRow {
                        Text("")
                        Text(portalRuleHint(for: vm.passType))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    GridRow {
                        Text("Departure")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            DatePicker("", selection: $vm.departureDate, displayedComponents: .date)
                                .labelsHidden()
                                .onChange(of: vm.departureDate) { _, _ in vm.syncEveningDate() }
                            TextField("HH:MM", text: $vm.departureTime)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5).monospacedDigit())
                                .frame(width: 96)
                        }
                    }

                    GridRow {
                        Text("Return")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            DatePicker("", selection: $vm.returnDate, displayedComponents: .date)
                                .labelsHidden()
                                .disabled(vm.passType == "Evening Out Pass")
                            TextField("HH:MM", text: $vm.returnTime)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12.5).monospacedDigit())
                                .frame(width: 96)
                        }
                    }

                    GridRow {
                        Text("Destination")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        TextField("e.g. Home", text: $vm.place)
                            .textFieldStyle(.roundedBorder)
                    }

                    GridRow {
                        Text("Purpose")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        TextField("e.g. Going home", text: $vm.purpose)
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }

            if !vm.errors.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(vm.errors, id: \.self) { err in
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 10))
                            Text(err).font(.system(size: 11))
                        }
                        .foregroundStyle(GPTheme.crimson)
                    }
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GPTheme.crimsonSoft)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack {
                Text("24-hour Asia/Kolkata (IST)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(GPSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(vm.dryRun ? "Review (Dry Run)" : "Continue…") {
                    if let payload = vm.buildValidatedPayload() {
                        vm.pendingConfirmation = payload
                    }
                }
                .buttonStyle(GPPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 452)
        .background(.regularMaterial)
    }
}

struct SubmissionConfirmView: View {
    let payload: HomePassSubmission
    let dryRun: Bool
    var isSubmitting: Bool = false
    let onBack: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GPHeaderBrand(
                title: dryRun ? "Confirm Dry-Run Check" : "Confirm Submission",
                subtitle: "Review details before contacting the portal",
                badgeText: dryRun ? "DRY RUN" : "LIVE",
                badgeColor: dryRun ? GPTheme.warning : GPTheme.crimson,
                iconName: "checkmark.shield.fill"
            )

            GPCard(elevated: true) {
                VStack(alignment: .leading, spacing: 8) {
                    confirmRow("Pass Type", payload.holidaySubtype.map { "\(payload.passType) · \($0)" } ?? payload.passType)
                    Divider().opacity(0.5)
                    confirmRow("Departure", "\(payload.departureDate)  \(payload.departureTime) IST")
                    confirmRow("Return", "\(payload.returnDate)  \(payload.returnTime) IST")
                    Divider().opacity(0.5)
                    confirmRow("Destination", payload.place)
                    confirmRow("Purpose", payload.purpose)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: dryRun ? "info.circle" : "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(dryRun ? GPTheme.warning : GPTheme.crimson)
                Text(dryRun
                     ? "Overlaps will be checked and the form filled in headless mode — nothing will be submitted."
                     : "Overlaps will be re-checked right before submitting this request to SSN.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button("Back to Edit", action: onBack)
                    .buttonStyle(GPSecondaryButtonStyle())
                    .disabled(isSubmitting)
                Spacer()
                Button(isSubmitting ? "Working…" : (dryRun ? "Verify on Portal" : "Submit Request"), action: onConfirm)
                    .buttonStyle(GPPrimaryButtonStyle())
                    .disabled(isSubmitting)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 430)
        .background(.regularMaterial)
    }

    private func confirmRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .frame(width: 82, alignment: .leading)
            Text(value)
                .font(.system(size: 12.5, weight: .medium))
                .monospacedDigit()
            Spacer()
        }
    }
}

// MARK: - 5. Success / Failure Feedback Dialog

struct FeedbackView: View {
    let kind: String // success | error | warning | info
    let title: String
    let message: String
    let onClose: () -> Void

    private var iconName: String {
        switch kind {
        case "success": return "checkmark.circle.fill"
        case "error": return "xmark.octagon.fill"
        case "warning": return "exclamationmark.triangle.fill"
        default: return "info.circle.fill"
        }
    }

    private var tint: Color {
        switch kind {
        case "success": return GPTheme.success
        case "error": return GPTheme.crimson
        case "warning": return GPTheme.warning
        default: return GPTheme.crimson
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle().fill(tint.opacity(0.14)).frame(width: 38, height: 38)
                    Image(systemName: iconName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 14, weight: .semibold))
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
                    .buttonStyle(GPPrimaryButtonStyle(color: tint))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 380)
        .background(.regularMaterial)
    }
}

// MARK: - 6. Authentication Expiry Dialog

struct AuthExpiredView: View {
    let message: String
    let onAction: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GPHeaderBrand(
                title: "Authentication Required",
                subtitle: "Microsoft Entra ID session expired",
                badgeText: "EXPIRED",
                badgeColor: GPTheme.crimson,
                iconName: "key.fill"
            )
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Dismiss") { onAction("dismiss") }
                    .buttonStyle(GPSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Renew Sign-In") { onAction("login") }
                    .buttonStyle(GPPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 390)
        .background(.regularMaterial)
    }
}

// MARK: - 7. Settings Window

final class SettingsViewModel: ObservableObject {
    @Published var draft: GatepassSettingsDTO
    @Published var launchAtLogin: Bool = BackendBridge.launchAtLoginEnabled
    @Published var statusMessage: String? = nil
    @Published var isError: Bool = false

    init(draft: GatepassSettingsDTO) {
        self.draft = draft
    }
}

struct SettingsView: View {
    @StateObject private var vm: SettingsViewModel
    let schedulerMode: String
    let schedulerLoaded: Bool
    let onSave: (GatepassSettingsDTO, @escaping (Result<GatepassSettingsDTO, BridgeError>) -> Void) -> Void
    let onClose: () -> Void

    init(
        draft: GatepassSettingsDTO,
        schedulerMode: String,
        schedulerLoaded: Bool,
        onSave: @escaping (GatepassSettingsDTO, @escaping (Result<GatepassSettingsDTO, BridgeError>) -> Void) -> Void,
        onClose: @escaping () -> Void
    ) {
        self._vm = StateObject(wrappedValue: SettingsViewModel(draft: draft))
        self.schedulerMode = schedulerMode
        self.schedulerLoaded = schedulerLoaded
        self.onSave = onSave
        self.onClose = onClose
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GPHeaderBrand(
                title: "Gatepass Settings",
                subtitle: "Defaults match V2 configuration (saved to settings.json)",
                badgeText: schedulerMode == "live" ? "LIVE" : "DRY RUN",
                badgeColor: schedulerMode == "live" ? GPTheme.crimson : GPTheme.warning,
                iconName: "gearshape.fill"
            )

            VStack(spacing: 10) {
                    // Gym defaults
                    GPCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Regular Gym Schedule").font(.system(size: 12, weight: .semibold))
                            HStack(spacing: 8) {
                                labeledField("Depart", $vm.draft.gym_departure_time, width: 72)
                                labeledField("Return", $vm.draft.gym_return_time, width: 72)
                                labeledField("Place", $vm.draft.gym_place, width: nil)
                                labeledField("Purpose", $vm.draft.gym_purpose, width: 92)
                            }
                            HStack(spacing: 6) {
                                Text("Days").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
                                ForEach(0..<5, id: \.self) { idx in
                                    let active = vm.draft.gym_days.contains(idx)
                                    Button(gpWeekdayNames[idx]) {
                                        if active {
                                            vm.draft.gym_days.removeAll { $0 == idx }
                                        } else {
                                            vm.draft.gym_days.append(idx)
                                            vm.draft.gym_days.sort()
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(active ? .white : .secondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(active ? GPTheme.crimson : Color.primary.opacity(0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                                Spacer()
                                Text("Sat/Sun manual")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    // Weekend & Retry
                    GPCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Weekend Planning & Prompt Retry").font(.system(size: 12, weight: .semibold))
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
                                    .frame(width: 120)
                                }
                                labeledField("Time (IST)", $vm.draft.weekend_prompt_time, width: 76)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Retry (min)").font(.system(size: 10.5)).foregroundStyle(.secondary)
                                    Stepper("\(vm.draft.retry_interval_minutes) min", value: $vm.draft.retry_interval_minutes, in: 15...240, step: 15)
                                        .font(.system(size: 11.5).monospacedDigit())
                                }
                                Spacer()
                            }
                        }
                    }

                    // Home pass defaults
                    GPCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Home Pass Defaults").font(.system(size: 12, weight: .semibold))
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Pass Type").font(.system(size: 10.5)).foregroundStyle(.secondary)
                                    Picker("", selection: $vm.draft.default_home_pass_type) {
                                        ForEach(gpPassTypes, id: \.self) { Text($0).tag($0) }
                                    }
                                    .labelsHidden()
                                    .frame(width: 155)
                                }
                                labeledField("Return", $vm.draft.default_home_return_time, width: 72)
                                labeledField("Place", $vm.draft.default_home_place, width: nil)
                                labeledField("Purpose", $vm.draft.default_home_purpose, width: 105)
                            }
                        }
                    }

                    // Automation & System
                    GPCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Toggle("Pause automation prompts", isOn: $vm.draft.automation_paused)
                                    .font(.system(size: 12))
                                Spacer()
                                GPBadge(
                                    text: schedulerLoaded ? "Agent Loaded" : "Agent Stopped",
                                    color: schedulerLoaded ? GPTheme.success : .secondary
                                )
                            }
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
                    }
                }

            if let statusMessage = vm.statusMessage {
                Text(statusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(vm.isError ? GPTheme.crimson : GPTheme.success)
            }

            HStack {
                Button("Close", action: onClose)
                    .buttonStyle(GPSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save Settings") {
                    onSave(vm.draft) { result in
                        switch result {
                        case .success:
                            vm.statusMessage = "Settings saved."
                            vm.isError = false
                        case .failure(let err):
                            vm.statusMessage = err.message
                            vm.isError = true
                        }
                    }
                }
                .buttonStyle(GPPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 500)
        .background(.regularMaterial)
    }

    private func labeledField(_ label: String, _ text: Binding<String>, width: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 10.5)).foregroundStyle(.secondary)
            if let width {
                TextField("", text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12).monospacedDigit())
                    .frame(width: width)
            } else {
                TextField("", text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
            }
        }
    }
}

// MARK: - 8. Existing Passes & Activity Window

final class PassesTabModel: ObservableObject {
    @Published var selectedTab: Int
    init(selectedTab: Int) { self.selectedTab = selectedTab }
}

struct PassesAndLogsView: View {
    let snapshot: DashboardSnapshot
    @StateObject private var tabModel: PassesTabModel
    let onRefresh: () -> Void
    let onClose: () -> Void

    init(snapshot: DashboardSnapshot, selectedTab: Int = 0, onRefresh: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.snapshot = snapshot
        self._tabModel = StateObject(wrappedValue: PassesTabModel(selectedTab: selectedTab))
        self.onRefresh = onRefresh
        self.onClose = onClose
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GPHeaderBrand(
                title: "Passes & Activity",
                subtitle: "\(snapshot.sync.record_count) portal records · Synced \(relativeSyncString(from: snapshot.sync.synced_at))",
                badgeText: snapshot.sync.stale ? "STALE" : "SYNCED",
                badgeColor: snapshot.sync.stale ? GPTheme.warning : GPTheme.success,
                iconName: "list.bullet.rectangle"
            )

            Picker("", selection: $tabModel.selectedTab) {
                Text("Recent Passes").tag(0)
                Text("Activity & Errors").tag(1)
            }
            .pickerStyle(.segmented)

            ScrollView {
                if tabModel.selectedTab == 0 {
                    VStack(spacing: 6) {
                        if snapshot.recent_passes.isEmpty {
                            Text("No cached passes yet. Click Refresh to sync from portal.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(snapshot.recent_passes) { pass in
                                GPCard {
                                    HStack(alignment: .center, spacing: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(pass.sub_type.map { "\(pass.pass_type) · \($0)" } ?? pass.pass_type)
                                                    .font(.system(size: 12.5, weight: .semibold))
                                            }
                                            Text("\(pass.departure_display)  →  \(pass.return_display)")
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundStyle(.secondary)
                                            if !pass.approvals.isEmpty {
                                                Text("Approvals: \(pass.approvals)")
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }
                                        Spacer()
                                        GPBadge(text: pass.status, color: statusColor(pass.status))
                                    }
                                }
                            }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        if snapshot.recent_logs.isEmpty {
                            Text("No recent log entries.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(snapshot.recent_logs) { line in
                                Text(line.text)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(line.level == "error" ? GPTheme.crimson : .secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(line.level == "error" ? GPTheme.crimsonSoft : GPTheme.cardFill)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                        }
                    }
                }
            }
            .frame(height: 310)

            HStack {
                Button("Refresh Portal", action: onRefresh)
                    .buttonStyle(GPSecondaryButtonStyle())
                    .keyboardShortcut("r", modifiers: .command)
                Spacer()
                Button("Close", action: onClose)
                    .buttonStyle(GPPrimaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 510)
        .background(.regularMaterial)
    }

    private func statusColor(_ status: String) -> Color {
        switch status.lowercased() {
        case "approved", "completed": return GPTheme.success
        case "pending": return GPTheme.warning
        case "cancelled", "rejected": return .secondary
        default: return GPTheme.warning
        }
    }
}
