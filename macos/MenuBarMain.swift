import AppKit
import Foundation
import SwiftUI

// MARK: - Menu Bar Popover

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
                self.bannerMessage = "Synced \(snap.sync.record_count) records."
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
            if ok {
                self?.loadCached()
            }
        }
    }

    func setWeekend(_ decision: String) {
        bridge.setWeekend(decision: decision) { [weak self] ok in
            if ok {
                self?.loadCached()
            }
        }
    }
}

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

    var body: some View {
        let snap = store.snapshot
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [GPTheme.crimson, GPTheme.crimson.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 26, height: 26)
                    Image(systemName: "door.left.hand.open")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 0.5) {
                    Text("Gatepass")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(syncSubtitle(snap))
                        .font(.system(size: 10.5))
                        .foregroundStyle(snap?.sync.stale == true ? GPTheme.warning : .secondary)
                }
                Spacer()
                if let snap {
                    GPBadge(
                        text: snap.automation.paused ? "PAUSED" : (snap.automation.scheduler_mode == "live" ? "LIVE" : "DRY RUN"),
                        color: snap.automation.paused ? .secondary : (snap.automation.scheduler_mode == "live" ? GPTheme.crimson : GPTheme.warning)
                    )
                }
            }

            // Status summary strip
            HStack(spacing: 6) {
                statusPill(
                    title: "Auth",
                    value: authLabel(snap?.auth.state),
                    color: authColor(snap?.auth.state),
                    icon: "key.fill"
                )
                statusPill(
                    title: "Weekend",
                    value: weekendLabel(snap?.weekend.decision),
                    color: weekendColor(snap?.weekend.decision),
                    icon: "house.fill"
                )
                statusPill(
                    title: "Agent",
                    value: snap?.automation.scheduler_loaded == true ? "Active" : "Stopped",
                    color: snap?.automation.scheduler_loaded == true ? GPTheme.success : .secondary,
                    icon: "clock.fill"
                )
            }

            // Pending review alert if any
            if let reviews = snap?.pending_reviews, !reviews.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(GPTheme.warning)
                    Text("\(reviews.count) submission(s) need manual review on portal.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(8)
                .background(GPTheme.warning.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // Upcoming Actual Outpasses
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("UPCOMING PASSES")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if let count = snap?.upcoming_passes.count, count > 0 {
                        Text("\(count) active")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.tertiary)
                    }
                }
                if let upcoming = snap?.upcoming_passes, !upcoming.isEmpty {
                    ForEach(upcoming.prefix(2)) { pass in
                        GPCard(elevated: true) {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pass.sub_type.map { "\(pass.pass_type) · \($0)" } ?? pass.pass_type)
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    Text("\(pass.departure_display) → \(pass.return_display)")
                                        .font(.system(size: 9.8).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                                Spacer()
                                GPBadge(
                                    text: pass.status,
                                    color: pass.status.lowercased() == "approved" ? GPTheme.success : GPTheme.warning
                                )
                            }
                        }
                    }
                } else {
                    GPCard {
                        HStack(spacing: 7) {
                            Image(systemName: "tray").font(.system(size: 11)).foregroundStyle(.tertiary)
                            Text("No upcoming submitted passes.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            // Next Planned Automated Outpass (clearly distinguished from submitted!)
            if let planned = snap?.next_planned {
                VStack(alignment: .leading, spacing: 5) {
                    Text("NEXT PLANNED (NOT SUBMITTED)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("\(planned.date_display) · \(planned.purpose)")
                                    .font(.system(size: 12, weight: .semibold))
                                GPBadge(text: "Planned", color: GPTheme.crimson, systemImage: "sparkles")
                            }
                            Text("\(planned.departure_display) – \(planned.return_display) · \(planned.place)")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(planned.note)
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(GPTheme.crimsonSoft.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 0.9, dash: [4, 3]))
                            .foregroundStyle(GPTheme.crimson.opacity(0.45))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            if let msg = store.bannerMessage {
                Text(msg)
                    .font(.system(size: 10.5))
                    .foregroundStyle(store.bannerIsError ? GPTheme.crimson : .secondary)
                    .lineLimit(2)
            }

            Divider().opacity(0.6)

            // Quick Actions
            VStack(spacing: 1) {
                GPActionRow(title: "Create Custom Outpass…", icon: "plus.circle", shortcut: "⌘N", action: onNewPass)
                GPActionRow(title: "View Existing Passes…", icon: "list.bullet.rectangle", action: onViewPasses)
                GPActionRow(title: "Change Weekend Plans…", icon: "calendar", action: onChangeWeekend)
                GPActionRow(
                    title: store.isSyncing ? "Syncing Portal…" : "Refresh Portal Data",
                    icon: "arrow.clockwise",
                    shortcut: "⌘R",
                    action: store.syncPortal
                )
                GPActionRow(
                    title: snap?.automation.paused == true ? "Resume Automation" : "Pause Automation",
                    icon: snap?.automation.paused == true ? "play.circle" : "pause.circle",
                    shortcut: "⌘P",
                    action: store.togglePause
                )
                Divider().opacity(0.45).padding(.vertical, 3)
                GPActionRow(title: "Renew Authentication…", icon: "key", action: onRenewAuth)
                GPActionRow(title: "Settings…", icon: "gearshape", shortcut: "⌘,", action: onOpenSettings)
                GPActionRow(title: "Activity & Errors…", icon: "text.alignleft", action: onViewLogs)
                GPActionRow(title: "Open Official Portal", icon: "arrow.up.right.square", shortcut: "⌘O", action: onOpenPortal)
                Divider().opacity(0.45).padding(.vertical, 3)
                GPActionRow(title: "Quit Gatepass", icon: "power", shortcut: "⌘Q", isDestructive: true, action: onQuit)
            }
        }
        .padding(14)
        .frame(width: 344)
        .background(.regularMaterial)
    }

    private func statusPill(title: String, value: String, color: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3.5) {
                Image(systemName: icon).font(.system(size: 8.5)).foregroundStyle(color)
                Text(title).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.tertiary)
            }
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GPTheme.cardFill)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(GPTheme.hairline, lineWidth: 0.6)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func syncSubtitle(_ snap: DashboardSnapshot?) -> String {
        guard let snap else { return "Loading local state…" }
        if let err = snap.sync.last_error, !err.isEmpty {
            return "Sync error · \(relativeSyncString(from: snap.sync.synced_at))"
        }
        return "Synced \(relativeSyncString(from: snap.sync.synced_at))"
    }

    private func authLabel(_ state: String?) -> String {
        switch state {
        case "authenticated": return "Signed In"
        case "expired": return "Expired"
        case "missing": return "Missing"
        case "unverified": return "Unverified"
        default: return "Unknown"
        }
    }

    private func authColor(_ state: String?) -> Color {
        switch state {
        case "authenticated": return GPTheme.success
        case "expired", "missing": return GPTheme.crimson
        default: return GPTheme.warning
        }
    }

    private func weekendLabel(_ d: String?) -> String {
        switch d {
        case "going_home": return "Going Home"
        case "staying": return "Hostel"
        default: return "Unset"
        }
    }

    private func weekendColor(_ d: String?) -> Color {
        switch d {
        case "going_home": return GPTheme.crimson
        case "staying": return GPTheme.success
        default: return .secondary
        }
    }
}

// MARK: - AppDelegate (Menu Bar, Floating Dialog Mode & Light/Dark Screenshot Mode)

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

    // --- Menu Bar Mode ---
    private func setupMenuBarApp() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let img = NSImage(systemSymbolName: "door.left.hand.open", accessibilityDescription: "Gatepass")
            img?.isTemplate = true
            button.image = img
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
                onViewPasses: { [weak self] in self?.openPassesWindow(tab: 0) },
                onChangeWeekend: { [weak self] in self?.openWeekendWindow() },
                onOpenSettings: { [weak self] in self?.openSettingsWindow() },
                onViewLogs: { [weak self] in self?.openPassesWindow(tab: 1) },
                onOpenPortal: { [weak self] in self?.openPortal() },
                onRenewAuth: { [weak self] in self?.store.bridge.openLoginInTerminal() },
                onQuit: { NSApp.terminate(nil) }
            )
        )
        popover = pop
        store.loadCached()

        // Local keyboard shortcuts when popover/window is focused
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
        let size = NSSize(width: max(360, fitting.width), height: max(180, fitting.height))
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
                    let isDry = vm.dryRun
                    self.store.bridge.submitHomePass(payload, dryRun: isDry) { status, msg in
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
        let snap = store.snapshot
        showAuxWindow(
            title: "Gatepass Settings",
            view: SettingsView(
                draft: snap?.settings ?? GatepassSettingsDTO(),
                schedulerMode: snap?.automation.scheduler_mode ?? "dry_run",
                schedulerLoaded: snap?.automation.scheduler_loaded ?? false,
                onSave: { [weak self] updated, done in
                    self?.store.bridge.saveSettings(updated) { result in
                        if case .success = result {
                            self?.store.loadCached()
                        }
                        done(result)
                    }
                },
                onClose: { [weak self] in self?.auxWindow?.close() }
            )
        )
    }

    private func openPassesWindow(tab: Int) {
        let snap = store.snapshot ?? DashboardSnapshot.previewSample()
        showAuxWindow(
            title: "Passes & Activity",
            view: PassesAndLogsView(
                snapshot: snap,
                selectedTab: tab,
                onRefresh: { [weak self] in
                    self?.store.syncPortal()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        if let fresh = self?.store.snapshot {
                            self?.showAuxWindow(
                                title: "Passes & Activity",
                                view: PassesAndLogsView(
                                    snapshot: fresh,
                                    selectedTab: tab,
                                    onRefresh: { self?.store.syncPortal() },
                                    onClose: { self?.auxWindow?.close() }
                                )
                            )
                        }
                    }
                },
                onClose: { [weak self] in self?.auxWindow?.close() }
            )
        )
    }

    // --- Floating Native Dialog Mode (invoked by Python / LaunchAgent) ---
    private func flag(_ args: [String], _ key: String) -> String? {
        guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    private func runDialogMode(type: String, args: [String]) {
        let dryRun = args.contains("--dry-run")
        switch type {
        case "gym":
            let target = flag(args, "--date").flatMap(parseDateString) ?? Date()
            let dep = flag(args, "--departure-time") ?? "15:40"
            let ret = flag(args, "--return-time") ?? "21:29"
            let place = flag(args, "--place") ?? "Kelambakkam"
            let purpose = flag(args, "--purpose") ?? "Gym"
            let conditional = args.contains("--conditional")
            presentModalView(
                title: "Gym Outpass",
                view: GymConfirmationView(
                    targetDate: target,
                    departureTime: dep,
                    returnTime: ret,
                    place: place,
                    purpose: purpose,
                    dryRun: dryRun,
                    conditional: conditional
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

    // --- Light & Dark Screenshot Suite ---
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
            let bgColor = dark
                ? Color(nsColor: NSColor(red: 0.13, green: 0.13, blue: 0.145, alpha: 1.0))
                : Color(nsColor: NSColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1.0))
            let wrapped = view
                .environment(\.colorScheme, colorScheme)
                .background(bgColor)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(dark ? 0.16 : 0.10), lineWidth: 1)
                )
                .padding(14)
                .background(dark
                    ? Color(nsColor: NSColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0))
                    : Color(nsColor: NSColor(red: 0.90, green: 0.90, blue: 0.92, alpha: 1.0)))

            let hosting = NSHostingView(rootView: wrapped)
            hosting.appearance = appearance
            let fitting = hosting.fittingSize
            let size = NSSize(width: width + 28, height: max(180, fitting.height))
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
            savePNG("popover", width: 344, view: MenuBarPopoverView(
                store: mockStore,
                onNewPass: {}, onViewPasses: {}, onChangeWeekend: {}, onOpenSettings: {},
                onViewLogs: {}, onOpenPortal: {}, onRenewAuth: {}, onQuit: {}
            ), dark: dark)

            savePNG("gym_dialog", width: 400, view: GymConfirmationView(
                targetDate: parseDateString("2026-12-29")!,
                departureTime: "15:40", returnTime: "21:29",
                place: "Kelambakkam", purpose: "Gym",
                dryRun: true, conditional: false, onDecision: { _ in }
            ), dark: dark)

            savePNG("weekend_dialog", width: 440, view: WeekendPlanningView(
                fridayDate: fri, dryRun: true, onDecision: { _ in }
            ), dark: dark)

            let homeVM = HomeFormViewModel(
                passType: "Working Day Pass", departureDate: fri, departureTime: "",
                returnDate: mon, returnTime: "08:00", place: "Home", purpose: "Going home", dryRun: true
            )
            savePNG("home_form", width: 452, view: HomePassFormView(
                vm: homeVM, onCancel: {}, onConfirmed: { _ in }
            ), dark: dark)

            savePNG("confirm_dialog", width: 430, view: SubmissionConfirmView(
                payload: HomePassSubmission(
                    action: "submit", passType: "Working Day Pass", holidaySubtype: nil,
                    departureDate: "2027-01-01", departureTime: "14:00",
                    returnDate: "2027-01-04", returnTime: "08:00",
                    place: "Home", purpose: "Going home"
                ),
                dryRun: true, onBack: {}, onConfirm: {}
            ), dark: dark)

            savePNG("auth_expired", width: 390, view: AuthExpiredView(
                message: "Your Microsoft Entra ID session expired. Renew sign-in to keep portal checks working.",
                onAction: { _ in }
            ), dark: dark)

            savePNG("feedback_success", width: 380, view: FeedbackView(
                kind: "success", title: "Outpass Submitted",
                message: "Gym outpass for Tuesday, 29 Dec 2026 was created and confirmed on the portal.",
                onClose: {}
            ), dark: dark)

            savePNG("settings", width: 500, view: SettingsView(
                draft: GatepassSettingsDTO(), schedulerMode: "dry_run", schedulerLoaded: false,
                onSave: { _, _ in }, onClose: {}
            ), dark: dark)

            savePNG("passes", width: 510, view: PassesAndLogsView(
                snapshot: sample, selectedTab: 0, onRefresh: {}, onClose: {}
            ), dark: dark)
        }
        print("Rendered all light & dark screenshots to \(dirPath)")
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
