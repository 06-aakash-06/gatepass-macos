import AppKit
import Foundation
import SwiftUI

// MARK: - Menu Bar Store (unchanged IPC contract)

final class MenuBarStore: ObservableObject {
    @Published var snapshot: DashboardSnapshot? = nil
    @Published var isSyncing: Bool = false
    @Published var bannerMessage: String? = nil
    @Published var bannerIsError: Bool = false
    let bridge = BackendBridge()

    func loadCached() {
        bridge.fetchDashboard { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let snap):
                self.snapshot = snap
                self.bannerMessage = nil
            case .failure(let err):
                self.bannerMessage = err.message
                self.bannerIsError = true
            }
        }
    }

    func syncPortal() {
        guard !isSyncing else { return }
        isSyncing = true
        bannerMessage = nil
        bridge.syncPortal { [weak self] result in
            guard let self else { return }
            self.isSyncing = false
            switch result {
            case .success(let snap):
                self.snapshot = snap
                self.bannerMessage = "Synced \(snap.sync.record_count) portal records."
                self.bannerIsError = false
            case .failure(let err):
                self.bannerMessage = err.message
                self.bannerIsError = true
                self.loadCached()
            }
        }
    }

    func togglePause() {
        let next = !(snapshot?.automation.paused ?? false)
        bridge.setPaused(next) { [weak self] ok in
            if ok { self?.loadCached() }
        }
    }

    func setWeekend(_ decision: String) {
        bridge.setWeekend(decision: decision) { [weak self] ok in
            if ok { self?.loadCached() }
        }
    }
}

// MARK: - V4 Menu Bar Popover (Swiss Editorial + Liquid Glass Controls + Digital Ticket)

struct MenuBarPopoverView: View {
    @ObservedObject var store: MenuBarStore
    let onNewPass: () -> Void
    let onViewPasses: () -> Void
    let onChangeWeekend: () -> Void
    let onOpenSettings: () -> Void
    let onViewLogs: () -> Void
    let onOpenPortal: () -> Void
    let onRenewAuth: () -> Void
    let onQuit: () -> Void

    private var today: Date { Date() }

    private var heroTicket: (ticket: TicketData, sectionLabel: String)? {
        guard let snap = store.snapshot else { return nil }
        if let firstUpcoming = snap.upcoming_passes.first {
            return (TicketData.fromRecord(firstUpcoming), "01 / NEXT DEPARTURE")
        }
        if let planned = snap.next_planned {
            return (TicketData.fromPlanned(planned), "01 / NEXT PLANNED (NOT SUBMITTED)")
        }
        return nil
    }

    var body: some View {
        let snap = store.snapshot
        let authInfo = authDisplayStatus(snap?.auth, sync: snap?.sync)

        VStack(alignment: .leading, spacing: 12) {
            // 1. Compact Brand Header
            HStack(alignment: .center) {
                GPWordmark(size: 15, showSubtitle: true)
                Spacer()
                if let snap {
                    GPBadge(
                        text: snap.automation.paused
                            ? "PAUSED"
                            : (snap.automation.scheduler_mode == "live" ? "LIVE" : "DRY RUN"),
                        color: snap.automation.paused
                            ? GPTheme.mercury
                            : (snap.automation.scheduler_mode == "live" ? GPTheme.crimson : GPTheme.warning)
                    )
                }
            }

            // 2. Editorial Day & Date
            VStack(alignment: .leading, spacing: 1) {
                Text(formatWeekdayTitle(today))
                    .font(GPTypo.display(26, weight: .semibold))
                    .tracking(-0.75)
                Text(formatSwissDotDate(today))
                    .font(GPTypo.numeral(13, weight: .light))
                    .tracking(0.6)
                    .foregroundStyle(GPTheme.mercury)
            }

            // Pending review alert (only if real uncertain submission exists)
            if let reviews = snap?.pending_reviews, !reviews.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(GPTheme.warning)
                    Text("\(reviews.count) submission(s) need manual review.")
                        .font(.system(size: 10.5, weight: .medium))
                    Spacer()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(GPTheme.warning.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // 3. Signature Digital Ticket (Next Actual or Planned Outpass)
            VStack(alignment: .leading, spacing: 6) {
                if let hero = heroTicket {
                    Text(hero.sectionLabel).gpSectionMeta()
                    GatepassTicketView(
                        data: hero.ticket,
                        compact: true,
                        expandable: true,
                        onOpenPortal: onOpenPortal
                    )
                } else {
                    Text("01 / NEXT DEPARTURE").gpSectionMeta()
                    emptyTicketPlaceholder
                }
            }

            // 4. Liquid Glass Quick Actions
            GPGlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    Button(action: onChangeWeekend) {
                        HStack(spacing: 5) {
                            Image(systemName: "house").font(.system(size: 11, weight: .medium))
                            Text(weekendButtonLabel(snap?.weekend.decision))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GPGlassButtonStyle())

                    Button(action: onNewPass) {
                        HStack(spacing: 5) {
                            Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                            Text("Create pass")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GPPrimaryButtonStyle())
                }
            }

            if let msg = store.bannerMessage {
                Text(msg)
                    .font(.system(size: 10.5))
                    .foregroundStyle(store.bannerIsError ? GPTheme.crimson : GPTheme.mercury)
                    .lineLimit(2)
            }

            // 5. Compact Passes & Utility Actions
            VStack(alignment: .leading, spacing: 2) {
                Text("02 / YOUR PASSES").gpSectionMeta().padding(.bottom, 2)
                GPActionRow(
                    title: passRowTitle(snap),
                    icon: "ticket",
                    action: onViewPasses
                )
                GPActionRow(
                    title: store.isSyncing ? "Syncing portal…" : "Refresh portal data",
                    icon: "arrow.clockwise",
                    shortcut: "⌘R",
                    action: store.syncPortal
                )
                GPActionRow(
                    title: snap?.automation.paused == true ? "Resume automation" : "Pause automation",
                    icon: snap?.automation.paused == true ? "play.circle" : "pause.circle",
                    shortcut: "⌘P",
                    action: store.togglePause
                )
                GPActionRow(title: "Activity & errors", icon: "text.alignleft", action: onViewLogs)
                GPActionRow(title: "Renew authentication", icon: "key", action: onRenewAuth)
                GPActionRow(title: "Open official portal", icon: "arrow.up.right.square", shortcut: "⌘O", action: onOpenPortal)
            }

            Rectangle()
                .fill(GPTheme.hairlineSoft)
                .frame(height: 0.75)

            // 6. Compact Footer: Real Auth/Sync/Agent status + Settings + Quit
            HStack(spacing: 6) {
                Circle().fill(authInfo.color).frame(width: 6, height: 6)
                Text("\(authInfo.label) · \(relativeSyncString(from: snap?.sync.synced_at))")
                    .font(.system(size: 10))
                    .foregroundStyle(GPTheme.mercury)
                    .lineLimit(1)
                Spacer()
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Settings (⌘,)")

                Button(action: onQuit) {
                    Image(systemName: "power")
                        .font(.system(size: 11.5))
                        .foregroundStyle(GPTheme.crimson.opacity(0.85))
                }
                .buttonStyle(.plain)
                .help("Quit Gatepass (⌘Q)")
            }
        }
        .padding(16)
        .frame(width: 332)
        .background(GPTheme.windowCanvas)
    }

    private var emptyTicketPlaceholder: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("NO ACTIVE PASS").gpSectionMeta()
            Text("Clear schedule.")
                .font(GPTypo.display(18, weight: .medium))
                .tracking(-0.4)
            Text("No upcoming submitted or planned outpass. Create one anytime.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GPTheme.ticketSurfaceMuted)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 0.9, dash: [4, 4]))
                .foregroundStyle(GPTheme.mercury.opacity(0.35))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func weekendButtonLabel(_ decision: String?) -> String {
        switch decision {
        case "going_home": return "Home"
        case "staying": return "Hostel"
        default: return "Weekend"
        }
    }

    private func passRowTitle(_ snap: DashboardSnapshot?) -> String {
        let count = snap?.sync.record_count ?? 0
        return count > 0 ? "Pass history (\(count))" : "Pass history"
    }
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var store = MenuBarStore()
    private var auxWindow: NSWindow?
    private var keyMonitor: Any?
    private var isDialogMode = false
    private var dialogExited = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = Array(CommandLine.arguments.dropFirst())

        if let idx = args.firstIndex(of: "--render-screenshots"), idx + 1 < args.count {
            renderAllScreenshots(to: args[idx + 1])
            exit(0)
        }

        if let idx = args.firstIndex(of: "--dialog"), idx + 1 < args.count {
            isDialogMode = true
            runDialogMode(type: args[idx + 1], args: args)
            return
        }

        setupMenuBarApp()
    }

    private func setupMenuBarApp() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = makeMenuBarTemplateIcon()
            button.image?.accessibilityDescription = "Gatepass"
            button.target = self
            button.action = #selector(togglePopover)
        }
        statusItem = item

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(
                store: store,
                onNewPass: { [weak self] in self?.openCustomPassWindow() },
                onViewPasses: { [weak self] in self?.openPassesWindow(initialFilter: "All") },
                onChangeWeekend: { [weak self] in self?.openWeekendWindow() },
                onOpenSettings: { [weak self] in self?.openSettingsWindow() },
                onViewLogs: { [weak self] in self?.openPassesWindow(initialFilter: "Activity") },
                onOpenPortal: { [weak self] in self?.openPortal() },
                onRenewAuth: { [weak self] in self?.store.bridge.openLoginInTerminal() },
                onQuit: { NSApp.terminate(nil) }
            )
        )
        popover = pop
        store.loadCached()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.modifierFlags.contains(.command) {
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "r": self.store.syncPortal(); return nil
                case "n": self.openCustomPassWindow(); return nil
                case ",": self.openSettingsWindow(); return nil
                case "p": self.store.togglePause(); return nil
                case "o": self.openPortal(); return nil
                case "q": NSApp.terminate(nil); return nil
                default: break
                }
            }
            return event
        }
    }

    @objc private func togglePopover() {
        guard let pop = popover, let button = statusItem?.button else { return }
        if pop.isShown {
            pop.performClose(nil)
        } else {
            store.loadCached()
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func closePopover() {
        popover?.performClose(nil)
    }

    private func openPortal() {
        closePopover()
        if let url = URL(string: "https://hostelgatepass.ssn.edu.in/dashboard/request") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showAuxWindow<V: View>(title: String, view: V) {
        closePopover()
        auxWindow?.close()
        let hosting = NSHostingView(rootView: view)
        let fitting = hosting.fittingSize
        let size = NSSize(width: max(340, fitting.width), height: max(160, fitting.height))
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = title
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.contentView = hosting
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.center()
        win.makeKeyAndOrderFront(nil)
        auxWindow = win
        NSApp.activate(ignoringOtherApps: true)
    }

    private func openCustomPassWindow() {
        let cal = makeISTCalendar()
        let now = Date()
        let wd = cal.component(.weekday, from: now)
        let daysToFri = wd <= 6 ? (6 - wd) : 6
        let fri = cal.date(byAdding: .day, value: daysToFri, to: now) ?? now
        let mon = cal.date(byAdding: .day, value: 3, to: fri) ?? fri
        let s = store.snapshot?.settings ?? GatepassSettingsDTO()
        let vm = HomeFormViewModel(
            passType: s.default_home_pass_type,
            departureDate: fri,
            departureTime: "",
            returnDate: mon,
            returnTime: s.default_home_return_time,
            place: s.default_home_place,
            purpose: s.default_home_purpose,
            dryRun: store.snapshot?.automation.scheduler_mode != "live"
        )
        showAuxWindow(
            title: "Custom Outpass",
            view: HomePassFormView(
                vm: vm,
                onCancel: { [weak self] in self?.auxWindow?.close() },
                onConfirmed: { [weak self] payload in
                    guard let self else { return }
                    self.store.bridge.submitHomePass(payload, dryRun: vm.dryRun) { status, msg in
                        let kind = (status == "submitted" || status == "dry_run") ? "success" : "error"
                        let title = status == "dry_run" ? "Dry Run Verified" : (status == "submitted" ? "Outpass Submitted" : "Request Not Submitted")
                        self.showAuxWindow(
                            title: title,
                            view: FeedbackView(kind: kind, title: title, message: msg) {
                                self.auxWindow?.close()
                            }
                        )
                        self.store.loadCached()
                    }
                }
            )
        )
    }

    private func openWeekendWindow() {
        let cal = makeISTCalendar()
        let now = Date()
        let wd = cal.component(.weekday, from: now)
        let daysToFri = wd <= 6 ? (6 - wd) : 6
        let fri = cal.date(byAdding: .day, value: daysToFri, to: now) ?? now
        let dryRun = store.snapshot?.automation.scheduler_mode != "live"
        showAuxWindow(
            title: "Weekend Planning",
            view: WeekendPlanningView(fridayDate: fri, dryRun: dryRun) { [weak self] choice in
                guard let self else { return }
                if choice == "going_home" {
                    self.openCustomPassWindow()
                } else if choice == "staying" {
                    self.store.setWeekend("staying")
                    self.auxWindow?.close()
                } else {
                    self.auxWindow?.close()
                }
            }
        )
    }

    private func openSettingsWindow() {
        let snap = store.snapshot ?? DashboardSnapshot.previewSample()
        showAuxWindow(
            title: "Gatepass Settings",
            view: SettingsView(
                draft: snap.settings,
                snapshot: snap,
                onSave: { [weak self] updated, done in
                    self?.store.bridge.saveSettings(updated) { result in
                        if case .success = result { self?.store.loadCached() }
                        done(result)
                    }
                },
                onClose: { [weak self] in self?.auxWindow?.close() }
            )
        )
    }

    private func openPassesWindow(initialFilter: String) {
        let snap = store.snapshot ?? DashboardSnapshot.previewSample()
        showAuxWindow(
            title: "Your Passes",
            view: PassesAndLogsView(
                snapshot: snap,
                initialFilter: initialFilter,
                onRefresh: { [weak self] in
                    self?.store.syncPortal()
                },
                onOpenPortal: { [weak self] in self?.openPortal() },
                onClose: { [weak self] in self?.auxWindow?.close() }
            )
        )
    }

    // --- Dialog Mode (called by Python / LaunchAgent) ---
    private func flag(_ args: [String], _ key: String) -> String? {
        guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    private func runDialogMode(type: String, args: [String]) {
        let dryRun = args.contains("--dry-run")
        switch type {
        case "gym":
            let target = flag(args, "--date").flatMap(parseDateString) ?? Date()
            presentModalView(
                title: "Gym Outpass",
                view: GymConfirmationView(
                    targetDate: target,
                    departureTime: flag(args, "--departure-time") ?? "15:40",
                    returnTime: flag(args, "--return-time") ?? "21:29",
                    place: flag(args, "--place") ?? "Kelambakkam",
                    purpose: flag(args, "--purpose") ?? "Gym",
                    dryRun: dryRun,
                    conditional: args.contains("--conditional")
                ) { [weak self] action in
                    self?.emitJSONAndExit(["action": action], code: 0)
                }
            )

        case "weekend":
            let fri = flag(args, "--friday").flatMap(parseDateString) ?? Date()
            presentModalView(
                title: "Weekend Planning",
                view: WeekendPlanningView(fridayDate: fri, dryRun: dryRun) { [weak self] action in
                    self?.emitJSONAndExit(["action": action], code: 0)
                }
            )

        case "home":
            let dep = flag(args, "--departure-date").flatMap(parseDateString) ?? Date()
            let ret = flag(args, "--return-date").flatMap(parseDateString) ?? dep
            let vm = HomeFormViewModel(
                passType: flag(args, "--pass-type") ?? "Working Day Pass",
                holidaySubtype: flag(args, "--holiday-subtype") ?? "Study Holiday",
                departureDate: dep,
                departureTime: flag(args, "--departure-time") ?? "",
                returnDate: ret,
                returnTime: flag(args, "--return-time") ?? "08:00",
                place: flag(args, "--place") ?? "Home",
                purpose: flag(args, "--purpose") ?? "Going home",
                dryRun: dryRun
            )
            presentModalView(
                title: "Custom Outpass",
                view: HomePassFormView(
                    vm: vm,
                    onCancel: { [weak self] in self?.emitJSONAndExit(["action": "cancelled"], code: 1) },
                    onConfirmed: { [weak self] payload in
                        guard let self else { return }
                        self.dialogExited = true
                        if let data = try? JSONEncoder().encode(payload),
                           let str = String(data: data, encoding: .utf8) {
                            print(str)
                            fflush(stdout)
                        }
                        exit(0)
                    }
                )
            )

        case "feedback":
            presentModalView(
                title: flag(args, "--title") ?? "Gatepass",
                view: FeedbackView(
                    kind: flag(args, "--kind") ?? "info",
                    title: flag(args, "--title") ?? "Gatepass",
                    message: flag(args, "--message") ?? ""
                ) { [weak self] in
                    self?.emitJSONAndExit(["action": "ok"], code: 0)
                }
            )

        case "auth-expired":
            presentModalView(
                title: "Authentication Required",
                view: AuthExpiredView(
                    message: flag(args, "--message") ?? "Please sign in again to continue."
                ) { [weak self] action in
                    self?.emitJSONAndExit(["action": action], code: 0)
                }
            )

        default:
            fputs("Unknown dialog type: \(type)\n", stderr)
            exit(2)
        }
    }

    private func presentModalView<V: View>(title: String, view: V) {
        let hosting = NSHostingView(rootView: view)
        let fitting = hosting.fittingSize
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: NSSize(width: max(360, fitting.width), height: max(150, fitting.height))),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = title
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.contentView = hosting
        win.delegate = self
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.center()
        win.makeKeyAndOrderFront(nil)
        auxWindow = win
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        if isDialogMode && !dialogExited {
            emitJSONAndExit(["action": "later"], code: 1)
        }
    }

    private func emitJSONAndExit(_ dict: [String: String], code: Int32) {
        dialogExited = true
        if let data = try? JSONSerialization.data(withJSONObject: dict),
           let str = String(data: data, encoding: .utf8) {
            print(str)
            fflush(stdout)
        }
        exit(code)
    }

    // --- V4 Light & Dark Visual Verification Suite ---
    private func renderAllScreenshots(to dirPath: String) {
        let outURL = URL(fileURLWithPath: dirPath)
        try? FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)

        let sample = DashboardSnapshot.previewSample()
        let fri = parseDateString("2027-01-01")!
        let mon = parseDateString("2027-01-04")!

        let mockStore = MenuBarStore()
        mockStore.snapshot = sample

        func savePNG<V: View>(_ name: String, width: CGFloat, view: V, dark: Bool) {
            let appearanceName: NSAppearance.Name = dark ? .darkAqua : .aqua
            let appearance = NSAppearance(named: appearanceName)!
            let colorScheme: ColorScheme = dark ? .dark : .light
            let backdrop = dark
                ? Color(nsColor: NSColor(red: 0.04, green: 0.04, blue: 0.048, alpha: 1.0))
                : Color(nsColor: NSColor(red: 0.87, green: 0.87, blue: 0.85, alpha: 1.0))

            let wrapped = view
                .environment(\.colorScheme, colorScheme)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(dark ? 0.14 : 0.10), lineWidth: 1)
                )
                .padding(16)
                .background(backdrop)

            let hosting = NSHostingView(rootView: wrapped)
            hosting.appearance = appearance
            let fitting = hosting.fittingSize
            let size = NSSize(width: width + 32, height: max(180, fitting.height))
            hosting.frame = NSRect(origin: .zero, size: size)

            let win = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.appearance = appearance
            win.contentView = hosting
            win.layoutIfNeeded()
            hosting.layoutSubtreeIfNeeded()

            if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    let suffix = dark ? "dark" : "light"
                    try? png.write(to: outURL.appendingPathComponent("\(name)_\(suffix).png"))
                }
            }
        }

        for dark in [false, true] {
            savePNG("popover", width: 332, view: MenuBarPopoverView(
                store: mockStore,
                onNewPass: {}, onViewPasses: {}, onChangeWeekend: {}, onOpenSettings: {},
                onViewLogs: {}, onOpenPortal: {}, onRenewAuth: {}, onQuit: {}
            ), dark: dark)

            savePNG("gym_confirm", width: 400, view: GymConfirmationView(
                targetDate: parseDateString("2026-12-29")!,
                departureTime: "15:40", returnTime: "21:29",
                place: "Kelambakkam", purpose: "Gym",
                dryRun: true, conditional: false, onDecision: { _ in }
            ), dark: dark)

            savePNG("weekend_plan", width: 452, view: WeekendPlanningView(
                fridayDate: fri, dryRun: true, onDecision: { _ in }
            ), dark: dark)

            let builderVM = HomeFormViewModel(
                passType: "Working Day Pass", departureDate: fri, departureTime: "14:30",
                returnDate: mon, returnTime: "08:00", place: "Home", purpose: "Going home", dryRun: true
            )
            savePNG("ticket_builder", width: 618, view: HomePassFormView(
                vm: builderVM, onCancel: {}, onConfirmed: { _ in }
            ), dark: dark)

            savePNG("wallet_history", width: 472, view: PassesAndLogsView(
                snapshot: sample, initialFilter: "All", expandFirstTicket: false, onRefresh: {}, onClose: {}
            ), dark: dark)

            savePNG("ticket_expanded", width: 472, view: PassesAndLogsView(
                snapshot: sample, initialFilter: "All", expandFirstTicket: true, onRefresh: {}, onClose: {}
            ), dark: dark)

            savePNG("settings", width: 512, view: SettingsView(
                draft: GatepassSettingsDTO(), snapshot: sample,
                onSave: { _, _ in }, onClose: {}
            ), dark: dark)
        }
        print("Rendered all V4 light & dark screenshots to \(dirPath)")
    }
}

@main
enum GatepassMain {
    static func main() {
        let app = NSApplication.shared
        let args = Array(CommandLine.arguments.dropFirst())
        let isAccessory = !args.contains("--dialog") && !args.contains("--render-screenshots")
        app.setActivationPolicy(args.contains("--render-screenshots") ? .prohibited : (isAccessory ? .accessory : .regular))
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
