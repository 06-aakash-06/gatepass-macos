import AppKit
import Foundation
import SwiftUI

// MARK: - Menu Bar Store (preserved JSON IPC contract)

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
            if ok { self?.loadCached() }
        }
    }

    func setWeekend(friday: String = "current", _ decision: String, completion: ((Bool) -> Void)? = nil) {
        bridge.setWeekend(friday: friday, decision: decision) { [weak self] ok in
            guard let self else {
                completion?(ok)
                return
            }
            if ok {
                self.bridge.fetchDashboard { result in
                    if case .success(let snap) = result {
                        self.snapshot = snap
                    }
                    completion?(true)
                }
            } else {
                completion?(false)
            }
        }
    }
}

// MARK: - Popover Bounds & Layout Coordinator

/// Pure screen-bounds math for keeping the menu bar NSPopover anchored
/// immediately below the status item and expanding strictly downward.
struct PopoverBounds {
    static let defaultWidth: CGFloat = 340
    static let topArrowAndMargin: CGFloat = 24
    static let bottomScreenMargin: CGFloat = 16
    static let minPopoverHeight: CGFloat = 220

    static func maxAvailableHeight(for screenVisibleFrame: NSRect, anchorScreenRect: NSRect?) -> CGFloat {
        let anchorBottomY = min(anchorScreenRect?.minY ?? screenVisibleFrame.maxY, screenVisibleFrame.maxY)
        let available = anchorBottomY - screenVisibleFrame.minY - topArrowAndMargin - bottomScreenMargin
        return max(minPopoverHeight, floor(available))
    }

    static func clampedContentSize(
        fittingHeight: CGFloat,
        maxAvailable: CGFloat,
        width: CGFloat = defaultWidth
    ) -> NSSize {
        let cappedMax = max(minPopoverHeight, floor(maxAvailable))
        let clampedHeight = max(minPopoverHeight, min(ceil(fittingHeight), cappedMax))
        return NSSize(width: width, height: clampedHeight)
    }

    /// Computes a frame origin Y that preserves the popover's top edge (expanding
    /// downward only) and never lets the popover rise above `visibleFrame.maxY`.
    static func anchoredOriginY(
        previousTopY: CGFloat,
        newWindowHeight: CGFloat,
        visibleFrame: NSRect
    ) -> CGFloat {
        let maxTopY = visibleFrame.maxY
        let clampedTopY = min(previousTopY, maxTopY)
        return max(visibleFrame.minY + 4, clampedTopY - newWindowHeight)
    }
}

final class PopoverLayoutState: ObservableObject {
    @Published var maxHeight: CGFloat?
    var idealHeight: CGFloat = 0
    var sectionHeights: [String: CGFloat] = [:]

    init(maxHeight: CGFloat? = nil) {
        self.maxHeight = maxHeight
    }
}

private struct PopoverSectionHeightKey: PreferenceKey {
    static var defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

// MARK: - V5 Compact Departure Overview Popover (Not a Raycast Menu!)

struct MenuBarPopoverView: View {
    @ObservedObject var store: MenuBarStore
    @ObservedObject var layout: PopoverLayoutState
    var onPreferredHeightChange: ((CGFloat) -> Void)? = nil
    let onNewPass: () -> Void
    let onViewPasses: () -> Void
    let onChangeWeekend: () -> Void
    let onOpenSettings: () -> Void
    let onViewLogs: () -> Void
    let onOpenPortal: () -> Void
    let onRenewAuth: () -> Void
    let onQuit: () -> Void

    private let outerPadding: CGFloat = 18
    private let sectionSpacing: CGFloat = 14

    init(
        store: MenuBarStore,
        layout: PopoverLayoutState = PopoverLayoutState(),
        onPreferredHeightChange: ((CGFloat) -> Void)? = nil,
        onNewPass: @escaping () -> Void,
        onViewPasses: @escaping () -> Void,
        onChangeWeekend: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onViewLogs: @escaping () -> Void,
        onOpenPortal: @escaping () -> Void,
        onRenewAuth: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.store = store
        self.layout = layout
        self.onPreferredHeightChange = onPreferredHeightChange
        self.onNewPass = onNewPass
        self.onViewPasses = onViewPasses
        self.onChangeWeekend = onChangeWeekend
        self.onOpenSettings = onOpenSettings
        self.onViewLogs = onViewLogs
        self.onOpenPortal = onOpenPortal
        self.onRenewAuth = onRenewAuth
        self.onQuit = onQuit
    }

    private var today: Date { Date() }

    private func measureSection(_ key: String) -> some View {
        GeometryReader { geo in
            Color.clear.preference(key: PopoverSectionHeightKey.self, value: [key: geo.size.height])
        }
    }

    var body: some View {
        let snap = store.snapshot
        let auth = authFreshness(snap?.auth, sync: snap?.sync)
        let plannedTicket = snap?.next_planned.map { TransitTicket.fromPlanned($0) }
        let actualTicket = snap?.upcoming_passes.first.map { TransitTicket.fromRecord($0) }

        let header = VStack(alignment: .leading, spacing: 14) {
            // Top bar: restrained wordmark + discreet icon & overflow controls
            HStack(alignment: .center, spacing: 6) {
                TransitWordmark(size: 13.5)
                Spacer()
                TransitIconButton(
                    systemImage: store.isSyncing ? "arrow.trianglehead.2.clockwise" : "arrow.clockwise",
                    help: "Refresh portal (⌘R)",
                    action: store.syncPortal
                )
                TransitIconButton(systemImage: "gearshape", help: "Settings (⌘,)", action: onOpenSettings)
                Menu {
                    Button(snap?.automation.paused == true ? "Resume prompts" : "Pause prompts", action: store.togglePause)
                    Button("Activity & errors", action: onViewLogs)
                    Button("Renew authentication", action: onRenewAuth)
                    Button("Open official portal", action: onOpenPortal)
                    Divider()
                    Button("Quit Gatepass", role: .destructive, action: onQuit)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More actions")
            }

            // Expressive editorial day & date
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(formatWeekday(today))
                        .font(TransitType.display(29, weight: .semibold))
                        .tracking(-0.85)
                    Text(formatDayMonth(today))
                        .font(TransitType.display(14, weight: .light))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let snap {
                    Text(modeCaption(snap.automation))
                        .font(TransitType.label(10, weight: .semibold))
                        .foregroundStyle(snap.automation.scheduler_mode == "live" ? TransitPalette.statusAlert : TransitPalette.statusPending)
                }
            }
        }
        .background(measureSection("header"))

        let scrollableContent = VStack(alignment: .leading, spacing: 14) {
            if let reviews = snap?.pending_reviews, !reviews.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(TransitPalette.statusPending)
                    Text("\(reviews.count) request needs manual review")
                        .font(.system(size: 11, weight: .medium))
                }
            }

            if let w = snap?.weekend, w.decision == "going_home", w.has_active_home_pass != true {
                HStack(spacing: 6) {
                    Image(systemName: "house")
                        .font(.system(size: 10.5))
                        .foregroundStyle(TransitPalette.statusPending)
                    Text("Going home \(w.friday_display) · pass not applied")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                    TransitTextButton(title: "Build", tint: .primary, weight: .semibold, action: onNewPass)
                }
            }

            // Next Planned Outing (Chromatic Glass Ticket)
            if let planned = plannedTicket {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Next planned")
                        .font(TransitType.label(10, weight: .medium))
                        .foregroundStyle(.secondary)
                    GlassWalletTicket(ticket: planned, compact: true, expandable: true, onOpenPortal: onOpenPortal)
                }
            }

            // Next Actual Portal Record (when different from planned!)
            if let actual = actualTicket {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Upcoming portal pass")
                        .font(TransitType.label(10, weight: .medium))
                        .foregroundStyle(.secondary)
                    GlassWalletTicket(ticket: actual, compact: true, expandable: true, onOpenPortal: onOpenPortal)
                }
            }

            if plannedTicket == nil && actualTicket == nil {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Clear departure board")
                        .font(TransitType.display(17, weight: .medium))
                    Text("No planned or upcoming passes right now.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 10)
            }

            if let msg = store.bannerMessage {
                Text(msg)
                    .font(.system(size: 10.5))
                    .foregroundStyle(store.bannerIsError ? TransitPalette.statusAlert : .secondary)
                    .lineLimit(2)
            }

            // Compact editorial navigation (NO rows of pill buttons!)
            HStack(spacing: 18) {
                TransitTextButton(title: "New pass", systemImage: "plus", weight: .semibold, action: onNewPass)
                TransitTextButton(title: "Weekend", systemImage: "house", action: onChangeWeekend)
                TransitTextButton(title: "Wallet", systemImage: "ticket", action: onViewPasses)
                Spacer()
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(measureSection("body"))

        let footer = VStack(alignment: .leading, spacing: 14) {
            Divider().opacity(0.45)

            // Accurate auth freshness & scheduler status footer
            HStack(spacing: 6) {
                Circle().fill(auth.color).frame(width: 5.5, height: 5.5)
                Text(auth.label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(snap?.automation.scheduler_loaded == true ? "Agent on" : "Agent stopped")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(relativeSyncString(from: snap?.sync.synced_at))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
        .background(measureSection("footer"))

        let root = VStack(alignment: .leading, spacing: sectionSpacing) {
            header
            if layout.maxHeight != nil {
                ViewThatFits(in: .vertical) {
                    scrollableContent
                    ScrollView(.vertical, showsIndicators: true) {
                        scrollableContent
                    }
                }
            } else {
                scrollableContent
            }
            footer
        }
        .padding(outerPadding)
        .frame(width: PopoverBounds.defaultWidth, alignment: .topLeading)
        .background(WindowBackdrop(material: .popover, blendingMode: .behindWindow))
        .onPreferenceChange(PopoverSectionHeightKey.self) { next in
            layout.sectionHeights.merge(next, uniquingKeysWith: { _, val in val })
            if let h = layout.sectionHeights["header"],
               let b = layout.sectionHeights["body"],
               let f = layout.sectionHeights["footer"] {
                let total = ceil(outerPadding * 2 + sectionSpacing * 2 + h + b + f)
                if abs(total - layout.idealHeight) > 0.5 {
                    layout.idealHeight = total
                    onPreferredHeightChange?(total)
                }
            }
        }

        if let maxH = layout.maxHeight {
            root.frame(maxHeight: maxH, alignment: .topLeading)
        } else {
            root
        }
    }

    private func modeCaption(_ auto: AutomationSnapshot) -> String {
        if auto.paused { return "Prompts paused" }
        return auto.scheduler_mode == "live" ? "Live" : "Dry run"
    }
}

// MARK: - AppDelegate (Translucent Windows + Desktop Glass + GIF Proof Renderer)

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var popoverLayout = PopoverLayoutState()
    private var screenObserver: NSObjectProtocol?
    private var store = MenuBarStore()
    private var auxWindow: NSWindow?
    private var keyMonitor: Any?
    private var isDialogMode = false
    private var dialogExited = false
    private var dialogPendingWeekendAction: String? = nil

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = Array(CommandLine.arguments.dropFirst())

        if let idx = args.firstIndex(of: "--render-screenshots"), idx + 1 < args.count {
            renderAllScreenshots(to: args[idx + 1])
            exit(0)
        }

        if let idx = args.firstIndex(of: "--render-gif"), idx + 1 < args.count {
            renderStubAnimationGIF(to: args[idx + 1])
            exit(0)
        }

        if let idx = args.firstIndex(of: "--dialog"), idx + 1 < args.count {
            setupMainMenu()
            isDialogMode = true
            runDialogMode(type: args[idx + 1], args: args)
            return
        }

        setupMainMenu()
        setupMenuBarApp()
    }

    /// Standard AppKit main menu so native responder-chain editing shortcuts
    /// (Cmd+A, Cmd+C, Cmd+V, Cmd+X, Cmd+Z, Cmd+Shift+Z) work in every text field
    /// across both menu bar windows and standalone --dialog windows.
    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // Application menu
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Gatepass", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit Gatepass", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // Edit menu (First Responder actions — zero fragile global key interception)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        // Window menu (Cmd+W to close active window)
        let winItem = NSMenuItem()
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = winMenu
        mainMenu.addItem(winItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupMenuBarApp() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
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
        let vc = NSHostingController(
            rootView: MenuBarPopoverView(
                store: store,
                layout: popoverLayout,
                onPreferredHeightChange: { [weak self] idealHeight in
                    DispatchQueue.main.async {
                        self?.updatePopoverSize(idealHeight: idealHeight)
                    }
                },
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
        // Prevent SwiftUI from mutating NSPopover.contentSize behind AppKit's back
        // (which shifts the window upward over the menu bar when content grows).
        vc.sizingOptions = []
        vc.view.wantsLayer = true
        vc.view.layer?.backgroundColor = NSColor.clear.cgColor
        pop.contentViewController = vc
        popover = pop
        store.loadCached()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.popover?.isShown == true else { return }
            self.updatePopoverSize(idealHeight: self.popoverLayout.idealHeight)
        }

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

    private func currentAnchorContext() -> (visibleFrame: NSRect, anchorScreenRect: NSRect?)? {
        let button = statusItem?.button
        let anchorRect: NSRect? = button.flatMap { btn in
            guard let win = btn.window else { return nil }
            let rectInWin = btn.convert(btn.bounds, to: nil)
            return win.convertToScreen(rectInWin)
        }
        guard let screen = button?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first else {
            return nil
        }
        return (screen.visibleFrame, anchorRect)
    }

    private func updatePopoverSize(idealHeight: CGFloat) {
        guard let pop = popover, let ctx = currentAnchorContext() else { return }
        let maxAvailable = PopoverBounds.maxAvailableHeight(
            for: ctx.visibleFrame,
            anchorScreenRect: ctx.anchorScreenRect
        )
        if popoverLayout.maxHeight != maxAvailable {
            popoverLayout.maxHeight = maxAvailable
        }
        let targetHeight = idealHeight > 0 ? idealHeight : popoverLayout.idealHeight
        guard targetHeight > 0 else { return }
        let targetSize = PopoverBounds.clampedContentSize(fittingHeight: targetHeight, maxAvailable: maxAvailable)
        let popWindow = pop.contentViewController?.view.window
        let previousTopY = popWindow?.frame.maxY

        if abs(pop.contentSize.width - targetSize.width) > 0.5 || abs(pop.contentSize.height - targetSize.height) > 0.5 {
            pop.contentSize = targetSize
        }

        // Keep the top edge strictly anchored below the status item / menu bar
        // so dynamic content changes always expand downward, never upward.
        if pop.isShown, let popWindow, let previousTopY {
            var frame = popWindow.frame
            let desiredOriginY = PopoverBounds.anchoredOriginY(
                previousTopY: previousTopY,
                newWindowHeight: frame.height,
                visibleFrame: ctx.visibleFrame
            )
            if abs(frame.origin.y - desiredOriginY) > 0.5 {
                frame.origin.y = desiredOriginY
                popWindow.setFrameOrigin(frame.origin)
            }
        }
    }

    @objc private func togglePopover() {
        guard let pop = popover, let button = statusItem?.button else { return }
        if pop.isShown {
            pop.performClose(nil)
        } else {
            if let ctx = currentAnchorContext() {
                let maxAvailable = PopoverBounds.maxAvailableHeight(
                    for: ctx.visibleFrame,
                    anchorScreenRect: ctx.anchorScreenRect
                )
                popoverLayout.maxHeight = maxAvailable
                if let vcView = pop.contentViewController?.view {
                    vcView.frame = NSRect(origin: .zero, size: NSSize(width: PopoverBounds.defaultWidth, height: maxAvailable))
                    vcView.layoutSubtreeIfNeeded()
                }
                let measured = popoverLayout.idealHeight > 0 ? popoverLayout.idealHeight : 360
                pop.contentSize = PopoverBounds.clampedContentSize(fittingHeight: measured, maxAvailable: maxAvailable)
            }
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            // After showing, ensure top edge never exceeds screen.visibleFrame.maxY
            if let ctx = currentAnchorContext(), let popWindow = pop.contentViewController?.view.window {
                let frame = popWindow.frame
                if frame.maxY > ctx.visibleFrame.maxY {
                    let originY = PopoverBounds.anchoredOriginY(
                        previousTopY: ctx.visibleFrame.maxY,
                        newWindowHeight: frame.height,
                        visibleFrame: ctx.visibleFrame
                    )
                    popWindow.setFrameOrigin(NSPoint(x: frame.origin.x, y: originY))
                }
            }
            NSApp.activate(ignoringOtherApps: true)
            store.loadCached()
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

    /// Build a floating translucent NSWindow with consistent continuous rounded curvature
    /// across ALL four outer corners (eliminating sharp square upper corners from AppKit's titlebar).
    private func makeRoundedTranslucentWindow<V: View>(
        title: String,
        view: V,
        minSize: NSSize,
        delegate: NSWindowDelegate? = nil
    ) -> NSWindow {
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.translatesAutoresizingMaskIntoConstraints = false

        let fitting = hosting.fittingSize
        let size = NSSize(width: max(minSize.width, fitting.width), height: max(minSize.height, fitting.height))

        let container = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        container.material = .popover
        container.blendingMode = .behindWindow
        container.state = .active
        container.isEmphasized = false
        container.wantsLayer = true
        container.layer?.cornerRadius = 16
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        container.layer?.borderWidth = 0.75
        container.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        container.addSubview(hosting)

        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = title
        win.isOpaque = false
        win.backgroundColor = .clear
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.hasShadow = true
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.contentView = container
        if let delegate { win.delegate = delegate }
        win.isReleasedWhenClosed = false
        win.level = .floating
        win.center()
        return win
    }

    private func showTranslucentWindow<V: View>(title: String, view: V) {
        closePopover()
        auxWindow?.close()
        let win = makeRoundedTranslucentWindow(title: title, view: view, minSize: NSSize(width: 340, height: 160))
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
        showTranslucentWindow(
            title: "Build a pass",
            view: HomePassFormView(
                vm: vm,
                onCancel: { [weak self] in self?.auxWindow?.close() },
                onConfirmed: { [weak self] payload in
                    guard let self else { return }
                    self.store.bridge.submitHomePass(payload, dryRun: vm.dryRun) { status, msg in
                        let kind: String
                        let title: String
                        switch status {
                        case "dry_run":
                            kind = "dry_run"
                            title = "Dry run verified"
                        case "submitted":
                            kind = "success"
                            title = "Outpass submitted"
                        case "needs_review":
                            kind = "warning"
                            title = "Manual review needed"
                        default:
                            kind = "error"
                            title = "Not submitted"
                        }
                        self.showTranslucentWindow(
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
        let friKey = formatDateString(fri)
        let dryRun = store.snapshot?.automation.scheduler_mode != "live"
        showTranslucentWindow(
            title: "Weekend planner",
            view: WeekendPlanningView(
                fridayDate: fri,
                dryRun: dryRun,
                onPersistDecision: { [weak self] decision in
                    // Persist IMMEDIATELY so cancelling the home pass builder never reverts going_home!
                    self?.store.setWeekend(friday: friKey, decision)
                },
                onDecision: { [weak self] choice in
                    guard let self else { return }
                    switch choice {
                    case "going_home_build", "going_home":
                        self.openCustomPassWindow()
                    default:
                        self.auxWindow?.close()
                    }
                }
            )
        )
    }

    private func openSettingsWindow() {
        let snap = store.snapshot ?? DashboardSnapshot.previewSample()
        showTranslucentWindow(
            title: "Settings",
            view: SettingsView(
                draft: snap.settings,
                snapshot: snap,
                onChangeWeekend: { [weak self] in self?.openWeekendWindow() },
                onResetWeekend: { [weak self] in
                    guard let self else { return }
                    let friKey = snap.weekend.friday
                    self.store.setWeekend(friday: friKey, "unknown") { _ in
                        DispatchQueue.main.async {
                            self.openSettingsWindow()
                        }
                    }
                },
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
        showTranslucentWindow(
            title: "Wallet",
            view: PassesAndLogsView(
                snapshot: snap,
                initialFilter: initialFilter,
                onRefresh: { [weak self] in self?.store.syncPortal() },
                onOpenPortal: { [weak self] in self?.openPortal() },
                onClose: { [weak self] in self?.auxWindow?.close() }
            )
        )
    }

    // --- Dialog Mode (invoked by Python / LaunchAgent) ---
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
                title: "Gym departure",
                view: GymConfirmationView(
                    targetDate: target,
                    departureTime: flag(args, "--departure-time") ?? "15:40",
                    returnTime: flag(args, "--return-time") ?? "21:29",
                    place: flag(args, "--place") ?? "Kelambakkam",
                    purpose: flag(args, "--purpose") ?? "Gym",
                    dryRun: dryRun,
                    conditional: args.contains("--conditional"),
                    onDecision: { [weak self] action in
                        self?.emitJSONAndExit(["action": action], code: 0)
                    }
                )
            )

        case "weekend":
            let fri = flag(args, "--friday").flatMap(parseDateString) ?? Date()
            presentModalView(
                title: "Weekend planner",
                view: WeekendPlanningView(
                    fridayDate: fri,
                    dryRun: dryRun,
                    onPersistDecision: { [weak self] decision in
                        if decision == "going_home" {
                            self?.dialogPendingWeekendAction = "going_home_later"
                        } else if decision == "staying" {
                            self?.dialogPendingWeekendAction = "staying"
                        }
                    },
                    onDecision: { [weak self] action in
                        self?.emitJSONAndExit(["action": action], code: 0)
                    }
                )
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
                title: "Build a pass",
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
                title: "Authentication",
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
        let win = makeRoundedTranslucentWindow(
            title: title,
            view: view,
            minSize: NSSize(width: 360, height: 150),
            delegate: self
        )
        win.makeKeyAndOrderFront(nil)
        auxWindow = win
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        if isDialogMode && !dialogExited {
            let fallback = dialogPendingWeekendAction ?? "later"
            emitJSONAndExit(["action": fallback], code: dialogPendingWeekendAction == nil ? 1 : 0)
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

    // --- V5 Wallpaper-Aware Offscreen Visual Verification Suite ---
    private func renderViewToPNG<V: View>(
        _ view: V,
        width: CGFloat,
        dark: Bool,
        colorfulWallpaper: Bool = false
    ) -> NSBitmapImageRep? {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        let scheme: ColorScheme = dark ? .dark : .light

        // Atmospheric wallpaper canvas so chromatic Liquid Glass tint & translucency are unmistakable
        let backdrop: some View = Group {
            if colorfulWallpaper {
                LinearGradient(
                    colors: [
                        Color(red: 0.16, green: 0.38, blue: 0.62),
                        Color(red: 0.88, green: 0.52, blue: 0.38),
                        Color(red: 0.44, green: 0.68, blue: 0.38),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else if dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.10, green: 0.12, blue: 0.16),
                        Color(red: 0.14, green: 0.11, blue: 0.15),
                        Color(red: 0.09, green: 0.13, blue: 0.12),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.87, green: 0.90, blue: 0.94),
                        Color(red: 0.95, green: 0.92, blue: 0.89),
                        Color(red: 0.89, green: 0.93, blue: 0.87),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }

        let paneFill = dark ? Color.black.opacity(0.42) : Color.white.opacity(0.56)
        let wrapped = view
            .environment(\.colorScheme, scheme)
            .environment(\.offscreenGlassPreview, true)
            .background(paneFill)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(dark ? 0.18 : 0.72), lineWidth: 0.9)
            )
            .padding(20)
            .background(backdrop)

        let hosting = NSHostingView(rootView: wrapped)
        hosting.appearance = appearance
        let fitting = hosting.fittingSize
        let size = NSSize(width: width + 40, height: max(200, fitting.height))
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

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        return rep
    }

    private func renderAllScreenshots(to dirPath: String) {
        let outURL = URL(fileURLWithPath: dirPath)
        try? FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)

        let sample = DashboardSnapshot.previewSample()
        let fri = parseDateString("2027-01-01")!
        let mon = parseDateString("2027-01-04")!
        let mockStore = MenuBarStore()
        mockStore.snapshot = sample

        func save<V: View>(_ name: String, width: CGFloat, view: V, dark: Bool, colorful: Bool = false) {
            if let rep = renderViewToPNG(view, width: width, dark: dark, colorfulWallpaper: colorful),
               let png = rep.representation(using: .png, properties: [:]) {
                let suffix = colorful ? "wallpaper" : (dark ? "dark" : "light")
                try? png.write(to: outURL.appendingPathComponent("\(name)_\(suffix).png"))
            }
        }

        for dark in [false, true] {
            save("popover", width: 340, view: MenuBarPopoverView(
                store: mockStore,
                onNewPass: {}, onViewPasses: {}, onChangeWeekend: {}, onOpenSettings: {},
                onViewLogs: {}, onOpenPortal: {}, onRenewAuth: {}, onQuit: {}
            ), dark: dark)

            save("gym_confirm", width: 472, view: GymConfirmationView(
                targetDate: parseDateString("2026-12-29")!,
                departureTime: "15:40", returnTime: "21:29",
                place: "Kelambakkam", purpose: "Gym",
                dryRun: true, conditional: false,
                conflictSummary: "No overlapping passes in 68 cached portal records",
                onDecision: { _ in }
            ), dark: dark)

            save("weekend_plan", width: 472, view: WeekendPlanningView(
                fridayDate: fri, dryRun: true, onDecision: { _ in }
            ), dark: dark)

            save("weekend_saved_home", width: 472, view: WeekendPlanningView(
                fridayDate: fri, dryRun: true, forcedPhase: .savedGoingHome, onDecision: { _ in }
            ), dark: dark)

            save("weekend_saved_staying", width: 472, view: WeekendPlanningView(
                fridayDate: fri, dryRun: true, forcedPhase: .savedStaying, onDecision: { _ in }
            ), dark: dark)

            let builderVM = HomeFormViewModel(
                passType: "Working Day Pass", departureDate: fri, departureTime: "",
                returnDate: mon, returnTime: "08:00", place: "Home", purpose: "Going home", dryRun: true
            )
            save("ticket_builder", width: 730, view: HomePassFormView(
                vm: builderVM, onCancel: {}, onConfirmed: { _ in }
            ), dark: dark)

            let invalidVM = HomeFormViewModel(
                passType: "Working Day Pass", departureDate: fri, departureTime: "25:99",
                returnDate: mon, returnTime: "08:00", place: "Home", purpose: "Going home",
                dryRun: true, showErrorsInitially: true
            )
            save("ticket_builder_invalid", width: 730, view: HomePassFormView(
                vm: invalidVM, onCancel: {}, onConfirmed: { _ in }
            ), dark: dark)

            save("feedback_dry_run", width: 400, view: FeedbackView(
                kind: "dry_run",
                title: "Dry run verified",
                message: "Form was filled and verified against portal rules. No request was submitted.",
                onClose: {}
            ), dark: dark)

            let outingVM = HomeFormViewModel(
                passType: "Evening Out Pass", departureDate: parseDateString("2026-12-30")!,
                departureTime: "16:30", returnDate: parseDateString("2026-12-30")!,
                returnTime: "20:00", place: "Navalur Cafe", purpose: "Coffee", dryRun: true
            )
            save("outing_builder", width: 730, view: HomePassFormView(
                vm: outingVM, onCancel: {}, onConfirmed: { _ in }
            ), dark: dark)

            save("wallet_history", width: 500, view: PassesAndLogsView(
                snapshot: sample, initialFilter: "All", expandFirstTicket: false, onRefresh: {}, onClose: {}
            ), dark: dark)

            save("wallet_expanded", width: 500, view: PassesAndLogsView(
                snapshot: sample, initialFilter: "All", expandFirstTicket: true, onRefresh: {}, onClose: {}
            ), dark: dark)

            save("settings", width: 520, view: SettingsView(
                draft: GatepassSettingsDTO(), snapshot: sample, onChangeWeekend: {}, onResetWeekend: {}, onSave: { _, _ in }, onClose: {}
            ), dark: dark)
        }

        // Extra colourful wallpaper shot showing all chromatic tints transmitting vibrant colour
        save("gym_confirm", width: 472, view: GymConfirmationView(
            targetDate: parseDateString("2026-12-29")!,
            departureTime: "15:40", returnTime: "21:29",
            place: "Kelambakkam", purpose: "Gym",
            dryRun: true, conditional: false,
            conflictSummary: "No overlapping passes in 68 cached portal records",
            onDecision: { _ in }
        ), dark: false, colorful: true)

        save("weekend_plan", width: 472, view: WeekendPlanningView(
            fridayDate: fri, dryRun: true, onDecision: { _ in }
        ), dark: false, colorful: true)

        print("Rendered all V5 Light, Dark & Wallpaper screenshots to \(dirPath)")
    }

    // --- Animated GIF Frame Exporter (Attached → Hover → Tear → Verify → Dry-run → Failure Reattach) ---
    private func renderStubAnimationGIF(to framesDir: String) {
        let outURL = URL(fileURLWithPath: framesDir)
        try? FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)

        let steps: [(String, TicketLifecycle, CGFloat, Bool)] = [
            // 1. Attached
            ("frame_00.png", .awaitingConfirmation, 0.0, false),
            ("frame_01.png", .awaitingConfirmation, 0.0, false),
            // 2. Hover response
            ("frame_02.png", .awaitingConfirmation, 0.0, true),
            ("frame_03.png", .awaitingConfirmation, 0.0, true),
            // 3. Physical stub separation (~600ms progression)
            ("frame_04.png", .awaitingConfirmation, 0.14, false),
            ("frame_05.png", .awaitingConfirmation, 0.32, false),
            ("frame_06.png", .awaitingConfirmation, 0.56, false),
            ("frame_07.png", .awaitingConfirmation, 0.80, false),
            ("frame_08.png", .awaitingConfirmation, 1.00, false),
            // 4. Verifying backend state
            ("frame_09.png", .verifying, 1.00, false),
            ("frame_10.png", .verifying, 1.00, false),
            // 5. Dry-run verified result (explicitly NOT submitted!)
            ("frame_11.png", .dryRunVerified, 1.00, false),
            ("frame_12.png", .dryRunVerified, 1.00, false),
            ("frame_13.png", .dryRunVerified, 1.00, false),
            // 6. Simulated pre-submission failure & stub reattachment
            ("frame_14.png", .failed("Simulated conflict detected — stub reattached"), 0.55, false),
            ("frame_15.png", .failed("Simulated conflict detected — stub reattached"), 0.18, false),
            ("frame_16.png", .failed("Simulated conflict detected — stub reattached"), 0.00, false),
            ("frame_17.png", .failed("Simulated conflict detected — stub reattached"), 0.00, false),
        ]

        for (fname, lifecycle, prog, hov) in steps {
            let v = GymConfirmationView(
                targetDate: parseDateString("2026-12-29")!,
                departureTime: "15:40", returnTime: "21:29",
                place: "Kelambakkam", purpose: "Gym",
                dryRun: true, conditional: false,
                conflictSummary: "Simulated dry-run demo (isolated fixture)",
                onDecision: { _ in },
                forcedState: lifecycle,
                detachProgress: prog,
                forceHover: hov
            )
            if let rep = renderViewToPNG(v, width: 472, dark: false, colorfulWallpaper: true),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: outURL.appendingPathComponent(fname))
            }
        }
        print("Rendered \(steps.count) animation frames to \(framesDir)")
    }
}

@main
enum GatepassMain {
    static func main() {
        let app = NSApplication.shared
        let args = Array(CommandLine.arguments.dropFirst())
        let isAccessory = !args.contains("--dialog") && !args.contains("--render-screenshots") && !args.contains("--render-gif")
        app.setActivationPolicy(
            (args.contains("--render-screenshots") || args.contains("--render-gif"))
                ? .prohibited
                : (isAccessory ? .accessory : .regular)
        )
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
