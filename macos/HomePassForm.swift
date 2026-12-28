import AppKit
import Foundation
import SwiftUI

struct FormConfig {
    var passType: String = "Working Day Pass"
    var holidaySubtype: String = "Study Holiday"
    var departureDate: Date
    var departureTime: String = "" // Intentionally blank; user enters manually
    var returnDate: Date
    var returnTime: String = "08:00"
    var place: String = "Home"
    var purpose: String = "Going home"
    var dryRun: Bool = false
    var renderPreviewPath: String? = nil
}

struct FormOutput: Codable {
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

let istTimeZone = TimeZone(identifier: "Asia/Kolkata")!
let passTypes = ["Working Day Pass", "Weekend Pass", "Holiday Pass", "Evening Out Pass"]
let holidaySubtypes = ["Study Holiday", "Semester Break", "Declared Holiday"]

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
    else {
        return nil
    }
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

func portalRuleHint(for passType: String) -> String {
    switch passType {
    case "Working Day Pass":
        return "Requires mentor approval. Subject to monthly quota based on attendance. Min 12h advance."
    case "Weekend Pass":
        return "Departure: Fri after 15:40, Sat, or Sun. Return: before Mon 08:00. Min 12h advance."
    case "Holiday Pass":
        return "Select holiday sub-type. Min 12h advance. Max 7 days in advance."
    case "Evening Out Pass":
        return "Same day only (return date auto-synced). Both times between 15:40 and 21:30. Min 4h advance."
    default:
        return ""
    }
}

func validateForm(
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

    let trimmedPlace = place.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedPurpose = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmedPlace.isEmpty { errors.append("Destination / Place is required.") }
    if trimmedPurpose.isEmpty { errors.append("Purpose is required.") }

    let depHM = parseTimeHM(departureTime)
    let retHM = parseTimeHM(returnTime)
    if departureTime.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Departure time is required (24-hour HH:MM, e.g. 14:30).")
    } else if depHM == nil {
        errors.append("Departure time must be valid 24-hour HH:MM (e.g. 14:30).")
    }
    if returnTime.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        errors.append("Return time is required (24-hour HH:MM, e.g. 08:00).")
    } else if retHM == nil {
        errors.append("Return time must be valid 24-hour HH:MM (e.g. 08:00).")
    }

    guard let dHM = depHM, let rHM = retHM,
          let depDT = combineDateAndTime(date: departureDate, hm: dHM),
          let retDT = combineDateAndTime(date: passType == "Evening Out Pass" ? departureDate : returnDate, hm: rHM)
    else {
        return errors
    }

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
            errors.append("Evening Out Pass departure must be between 15:40 and 21:30.")
        }
        if retMinutes < (15 * 60 + 40) || retMinutes > (21 * 60 + 30) {
            errors.append("Evening Out Pass return must be between 15:40 and 21:30.")
        }
        if advanceHours < 4.0 {
            errors.append("Evening Out Pass requires at least 4 hours advance notice.")
        }

    case "Working Day Pass":
        if advanceHours < 12.0 {
            errors.append("Working Day Pass requires at least 12 hours advance notice.")
        }

    case "Weekend Pass":
        // Calendar weekday: 1=Sun, 2=Mon, ..., 6=Fri, 7=Sat
        let wd = cal.component(.weekday, from: departureDate)
        if wd == 6 {
            if depMinutes < (15 * 60 + 40) {
                errors.append("Weekend Pass Friday departure must be at or after 15:40.")
            }
        } else if wd != 7 && wd != 1 {
            errors.append("Weekend Pass departure must be Friday (15:40+), Saturday, or Sunday.")
        }
        let daysUntilMonday: Int = (wd == 6 ? 3 : (wd == 7 ? 2 : (wd == 1 ? 1 : (9 - wd) % 7)))
        if let mondayDate = cal.date(byAdding: .day, value: daysUntilMonday, to: departureDate),
           let monCutoff = combineDateAndTime(date: mondayDate, hm: (8, 0)),
           retDT >= monCutoff {
            errors.append("Weekend Pass return must be before Monday 08:00 AM.")
        }
        if advanceHours < 12.0 {
            errors.append("Weekend Pass requires at least 12 hours advance notice.")
        }

    case "Holiday Pass":
        if !holidaySubtypes.contains(holidaySubtype) {
            errors.append("Select a valid Holiday Pass sub-type.")
        }
        if advanceHours < 12.0 {
            errors.append("Holiday Pass requires at least 12 hours advance notice.")
        }
        if advanceHours > 7.0 * 24.0 {
            errors.append("Holiday Pass cannot be requested more than 7 days in advance.")
        }

    default:
        errors.append("Unsupported pass type.")
    }

    return errors
}

final class FormState: ObservableObject {
    @Published var passType: String
    @Published var holidaySubtype: String
    @Published var departureDate: Date
    @Published var departureTime: String
    @Published var returnDate: Date
    @Published var returnTime: String
    @Published var place: String
    @Published var purpose: String
    @Published var errors: [String] = []
    let dryRun: Bool

    init(config: FormConfig) {
        self.passType = config.passType
        self.holidaySubtype = config.holidaySubtype
        self.departureDate = config.departureDate
        self.departureTime = config.departureTime
        self.returnDate = config.returnDate
        self.returnTime = config.returnTime
        self.place = config.place
        self.purpose = config.purpose
        self.dryRun = config.dryRun
    }

    func syncEveningReturnDate() {
        if passType == "Evening Out Pass" {
            returnDate = departureDate
        }
    }
}

struct HomePassFormView: View {
    @ObservedObject var state: FormState
    var onCancel: () -> Void
    var onSubmitConfirmed: (FormOutput) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Custom Home Pass")
                        .font(.system(size: 17, weight: .semibold))
                    Text("SSN Hostel Gatepass Request (IST)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if state.dryRun {
                    Text("DRY RUN")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.14))
                        .clipShape(Capsule())
                }
            }

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Pass Type")
                        .gridColumnAlignment(.trailing)
                        .foregroundStyle(.secondary)
                    Picker("", selection: $state.passType) {
                        ForEach(passTypes, id: \.self) { type in
                            Text(type).tag(type)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onChange(of: state.passType) { _, _ in
                        state.syncEveningReturnDate()
                        state.errors = []
                    }
                }

                if state.passType == "Holiday Pass" {
                    GridRow {
                        Text("Sub-type")
                            .foregroundStyle(.secondary)
                        Picker("", selection: $state.holidaySubtype) {
                            ForEach(holidaySubtypes, id: \.self) { sub in
                                Text(sub).tag(sub)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                GridRow {
                    Text("")
                    Text(portalRuleHint(for: state.passType))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }

                GridRow {
                    Text("Departure")
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        DatePicker("", selection: $state.departureDate, displayedComponents: .date)
                            .labelsHidden()
                            .onChange(of: state.departureDate) { _, _ in
                                state.syncEveningReturnDate()
                            }
                        TextField("HH:MM (24h)", text: $state.departureTime)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 110)
                    }
                }

                GridRow {
                    Text("Return")
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        DatePicker("", selection: $state.returnDate, displayedComponents: .date)
                            .labelsHidden()
                            .disabled(state.passType == "Evening Out Pass")
                        TextField("HH:MM (24h)", text: $state.returnTime)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 110)
                    }
                }

                GridRow {
                    Text("Destination")
                        .foregroundStyle(.secondary)
                    TextField("e.g. Home", text: $state.place)
                        .textFieldStyle(.roundedBorder)
                }

                GridRow {
                    Text("Purpose")
                        .foregroundStyle(.secondary)
                    TextField("e.g. Going home", text: $state.purpose)
                        .textFieldStyle(.roundedBorder)
                }
            }

            if !state.errors.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(state.errors, id: \.self) { err in
                        Text("• \(err)")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            Divider()

            HStack {
                Text("Times use 24-hour Asia/Kolkata (IST).")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Cancel") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)

                Button(state.dryRun ? "Review (Dry Run)" : "Continue…") {
                    attemptSubmit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 455)
    }

    private func attemptSubmit() {
        let errs = validateForm(
            passType: state.passType,
            holidaySubtype: state.holidaySubtype,
            departureDate: state.departureDate,
            departureTime: state.departureTime,
            returnDate: state.returnDate,
            returnTime: state.returnTime,
            place: state.place,
            purpose: state.purpose
        )
        state.errors = errs
        guard errs.isEmpty,
              let depHM = parseTimeHM(state.departureTime),
              let retHM = parseTimeHM(state.returnTime)
        else { return }

        let finalReturnDate = state.passType == "Evening Out Pass" ? state.departureDate : state.returnDate
        let output = FormOutput(
            action: "submit",
            passType: state.passType,
            holidaySubtype: state.passType == "Holiday Pass" ? state.holidaySubtype : nil,
            departureDate: formatDateString(state.departureDate),
            departureTime: formatHM(depHM),
            returnDate: formatDateString(finalReturnDate),
            returnTime: formatHM(retHM),
            place: state.place.trimmingCharacters(in: .whitespacesAndNewlines),
            purpose: state.purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = state.dryRun ? "Confirm Dry-Run Home Pass" : "Confirm Home Pass Submission"
        var lines = [
            "Pass Type: \(output.passType)",
        ]
        if let sub = output.holidaySubtype {
            lines.append("Sub-type: \(sub)")
        }
        lines.append("Departure: \(formatHumanDate(state.departureDate)) at \(output.departureTime)")
        lines.append("Return: \(formatHumanDate(finalReturnDate)) at \(output.returnTime)")
        lines.append("Destination: \(output.place)")
        lines.append("Purpose: \(output.purpose)")
        lines.append("")
        lines.append(state.dryRun
            ? "DRY RUN: Will validate on portal without submitting."
            : "This will submit a real outpass request after checking for overlaps.")
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: state.dryRun ? "Verify (Dry Run)" : "Submit Request")
        alert.addButton(withTitle: "Back to Edit")

        let resp = alert.runModal()
        if resp == .alertFirstButtonReturn {
            onSubmitConfirmed(output)
        }
    }
}

func parseArgs() -> FormConfig {
    let cal = makeISTCalendar()
    let now = Date()
    let weekday = cal.component(.weekday, from: now) // 1=Sun .. 6=Fri .. 7=Sat
    let daysToFriday = weekday <= 6 ? (6 - weekday) : 6
    let defaultFriday = cal.date(byAdding: .day, value: daysToFriday, to: now) ?? now
    let defaultMonday = cal.date(byAdding: .day, value: 3, to: defaultFriday) ?? defaultFriday

    var config = FormConfig(departureDate: defaultFriday, returnDate: defaultMonday)
    let args = Array(CommandLine.arguments.dropFirst())
    var i = 0
    while i < args.count {
        let arg = args[i]
        switch arg {
        case "--pass-type":
            if i + 1 < args.count { config.passType = args[i + 1]; i += 1 }
        case "--holiday-subtype":
            if i + 1 < args.count { config.holidaySubtype = args[i + 1]; i += 1 }
        case "--departure-date":
            if i + 1 < args.count, let d = parseDateString(args[i + 1]) { config.departureDate = d }
            i += 1
        case "--departure-time":
            if i + 1 < args.count { config.departureTime = args[i + 1]; i += 1 }
        case "--return-date":
            if i + 1 < args.count, let d = parseDateString(args[i + 1]) { config.returnDate = d }
            i += 1
        case "--return-time":
            if i + 1 < args.count { config.returnTime = args[i + 1]; i += 1 }
        case "--place":
            if i + 1 < args.count { config.place = args[i + 1]; i += 1 }
        case "--purpose":
            if i + 1 < args.count { config.purpose = args[i + 1]; i += 1 }
        case "--dry-run":
            config.dryRun = true
        case "--render-preview":
            if i + 1 < args.count { config.renderPreviewPath = args[i + 1]; i += 1 }
        default:
            break
        }
        i += 1
    }
    return config
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let config: FormConfig
    var window: NSWindow!
    private var finished = false

    init(config: FormConfig) {
        self.config = config
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let state = FormState(config: config)
        let view = HomePassFormView(
            state: state,
            onCancel: { [weak self] in self?.exitCancelled() },
            onSubmitConfirmed: { [weak self] output in self?.exitWithOutput(output) }
        )

        if let previewPath = config.renderPreviewPath {
            let hosting = NSHostingView(rootView: view)
            let fitting = hosting.fittingSize
            let size = NSSize(width: max(455, fitting.width), height: max(360, fitting.height))
            hosting.frame = NSRect(origin: .zero, size: size)
            let offscreen = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            offscreen.contentView = hosting
            offscreen.appearance = NSAppearance(named: .aqua)
            offscreen.layoutIfNeeded()
            hosting.layoutSubtreeIfNeeded()
            if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    do {
                        try png.write(to: URL(fileURLWithPath: previewPath))
                        print("Rendered preview to \(previewPath)")
                        exit(0)
                    } catch {
                        fputs("Failed to write preview: \(error)\n", stderr)
                        exit(2)
                    }
                }
            }
            fputs("Failed to render AppKit view.\n", stderr)
            exit(2)
        }

        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: 455, height: 380)

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 455, height: 380),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = config.dryRun ? "SSN Gatepass — Home Pass (Dry Run)" : "SSN Gatepass — Home Pass"
        window.contentView = hosting
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        if !finished {
            exitCancelled()
        }
    }

    private func exitWithOutput(_ output: FormOutput) {
        finished = true
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(output), let json = String(data: data, encoding: .utf8) {
            print(json)
            fflush(stdout)
        }
        NSApp.terminate(nil)
        exit(0)
    }

    private func exitCancelled() {
        finished = true
        NSApp.terminate(nil)
        exit(1)
    }
}

let config = parseArgs()
let app = NSApplication.shared
app.setActivationPolicy(config.renderPreviewPath != nil ? .prohibited : .regular)
let delegate = AppDelegate(config: config)
app.delegate = delegate
app.run()
