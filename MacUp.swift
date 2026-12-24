import AppKit
import Carbon.HIToolbox
import MacAppUpdater
import Observation
import ServiceManagement
import SwiftUI
import WidgetKit
import notify

private enum NotifyKey {
    static let on = "com.osbyrne.macup.on"
    static let off = "com.osbyrne.macup.off"
    static let state = "com.osbyrne.macup.state"
    static let unlockOn = "com.osbyrne.macup.unlock.on"
    static let unlockOff = "com.osbyrne.macup.unlock.off"
    static let unlockState = "com.osbyrne.macup.unlock.state"
    static let ui = "com.osbyrne.macup.ui"
}

private enum ControlKind {
    static let awake = "com.osbyrne.macup.awake"
    static let unlocked = "com.osbyrne.macup.unlocked"
}

private enum PrefKey {
    static let showInMenuBar = "showInMenuBar"
    static let showInMenuBarOnlyWhenActive = "showInMenuBarOnlyWhenActive"
    static let activateAtStartup = "activateAtStartup"
    static let launchAtLogin = "launchAtLogin"
    static let agentVersion = "agentVersion"
}

private enum AgentKey {
    static let plistName = "com.osbyrne.macup.agent.plist"
    static let legacyPlist = "Library/LaunchAgents/local.lidlock.plist"
    static let legacyLabel = "local.lidlock"
    static let legacyFiles = [
        "Library/Application Support/LidLock/lidlock",
        "Library/Application Support/LidLock/control",
    ]
}

@MainActor
@Observable
final class MacUpStore {
    private let updater = MacAppUpdater(repository: "osbyrne/MacUp", diskImage: "MacUp.dmg")
    private(set) var updateStatus: UpdateStatus?
    private(set) var updateMessage = "MacUp " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
    private(set) var updateBusy = false
    private(set) var updateFailed = false

    func checkUpdates(install version: String? = nil) {
        guard !updateBusy else { return }
        updateBusy = true
        updateFailed = false
        updateMessage = version == nil ? "Checking for updates…" : "Downloading and verifying…"
        Task { [updater] in
            defer { updateBusy = false }
            do {
                let status = try await Task.detached {
                    try updater.check(approvedVersion: version)
                }.value
                if version != nil {
                    NSApp.terminate(nil)
                    return
                }
                updateStatus = status
                switch status.action {
                case .restart(let latest):
                    updateMessage = "MacUp \(latest) is available"
                case .updateInput:
                    updateMessage = "Managed by Nix App Store"
                case nil:
                    updateMessage = status.channel == .github
                        ? "MacUp \(status.current) is up to date"
                        : "Update through your Nix profile or flake."
                }
            } catch {
                updateStatus = nil
                updateFailed = true
                updateMessage = error.localizedDescription
            }
        }
    }

    func openStoreUpdates() {
        do {
            try MacAppUpdater.openStoreUpdates()
        } catch {
            updateMessage = error.localizedDescription
        }
    }

    var isAwake = false
    var isUnlocked = false
    var isToggling = false
    var statusError: String?
    var awakeInControlCenter = false
    var unlockInControlCenter = false
    var showControlCenterHint = false
    private(set) var agentRunning = false
    private(set) var agentNeedsApproval = false
    private(set) var openAtLogin = false
    private(set) var agentError: String?

    var hasAllControlsInControlCenter: Bool {
        awakeInControlCenter && unlockInControlCenter
    }

    var showInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showInMenuBar, forKey: PrefKey.showInMenuBar)
            onStatusChange?()
        }
    }

    var showInMenuBarOnlyWhenActive: Bool {
        didSet {
            UserDefaults.standard.set(showInMenuBarOnlyWhenActive, forKey: PrefKey.showInMenuBarOnlyWhenActive)
            if showInMenuBarOnlyWhenActive && !showInMenuBar {
                showInMenuBar = true
            }
            onStatusChange?()
        }
    }

    var activateAtStartup: Bool {
        didSet {
            UserDefaults.standard.set(activateAtStartup, forKey: PrefKey.activateAtStartup)
            UserDefaults.standard.synchronize()
        }
    }

    var launchAtLogin: Bool {
        get { openAtLogin }
        set { setOpenAtLogin(newValue) }
    }

    var onStatusChange: (() -> Void)?

    private var stateToken: Int32 = 0
    private var unlockStateToken: Int32 = 0
    private var uiToken: Int32 = 0
    private let agentService = SMAppService.agent(plistName: AgentKey.plistName)
    private let loginService = SMAppService.mainApp

    init() {
        let defaults = UserDefaults.standard
        self.showInMenuBar = defaults.bool(forKey: PrefKey.showInMenuBar)
        self.showInMenuBarOnlyWhenActive = defaults.bool(forKey: PrefKey.showInMenuBarOnlyWhenActive)
        self.activateAtStartup = defaults.bool(forKey: PrefKey.activateAtStartup)
        self.openAtLogin = defaults.bool(forKey: PrefKey.launchAtLogin)

        registerUIProcess()
        subscribeState()
        refreshState()
        migrateLegacyAgent()
        registerAgentIfNeeded()
        Task { await refreshControlCenterStatus() }
    }

    func cleanup() {
        if uiToken != 0 {
            notify_set_state(uiToken, 0)
            notify_cancel(uiToken)
            uiToken = 0
        }
        if stateToken != 0 {
            notify_cancel(stateToken)
            stateToken = 0
        }
        if unlockStateToken != 0 {
            notify_cancel(unlockStateToken)
            unlockStateToken = 0
        }
    }

    private func registerUIProcess() {
        if notify_register_check(NotifyKey.ui, &uiToken) == 0 {
            notify_set_state(uiToken, UInt64(getpid()))
        }
    }

    private func subscribeState() {
        notify_register_dispatch(NotifyKey.state, &stateToken, DispatchQueue.main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshState()
                ControlCenter.shared.reloadAllControls()
            }
        }
        notify_register_dispatch(NotifyKey.unlockState, &unlockStateToken, DispatchQueue.main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshState()
                ControlCenter.shared.reloadAllControls()
            }
        }
    }

    func refreshState() {
        var changed = false
        if stateToken != 0 {
            var value: UInt64 = 0
            if notify_get_state(stateToken, &value) == 0 {
                isAwake = (value == 1)
                changed = true
            }
        }
        if unlockStateToken != 0 {
            var value: UInt64 = 0
            if notify_get_state(unlockStateToken, &value) == 0 {
                isUnlocked = (value == 1)
                changed = true
            }
        }
        if changed {
            onStatusChange?()
        }
    }

    func setAwake(_ target: Bool) {
        guard !isToggling else { return }
        isToggling = true
        statusError = nil
        notify_post(target ? NotifyKey.on : NotifyKey.off)

        Task {
            defer { isToggling = false }
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(50))
                refreshState()
                if isAwake == target {
                    ControlCenter.shared.reloadAllControls()
                    return
                }
            }
            if target {
                statusError = "Could not turn on Keep awake. Check that the background agent is enabled in Login Items and battery is above 10%."
            } else {
                statusError = "Could not reach the background agent. Check System Settings > General > Login Items."
            }
        }
    }

    func setUnlocked(_ target: Bool) {
        guard !isToggling else { return }
        isToggling = true
        statusError = nil
        notify_post(target ? NotifyKey.unlockOn : NotifyKey.unlockOff)

        Task {
            defer { isToggling = false }
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(50))
                refreshState()
                if isUnlocked == target {
                    ControlCenter.shared.reloadAllControls()
                    return
                }
            }
            if target {
                statusError = "Could not turn on Keep unlocked. Check that the background agent is enabled in Login Items and battery is above 10%."
            } else {
                statusError = "Could not reach the background agent. Check System Settings > General > Login Items."
            }
        }
    }

    func toggleMenuBar() {
        showInMenuBar.toggle()
    }

    func addToControlCenter() {
        ControlCenter.shared.reloadAllControls()
        showControlCenterHint = true
        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
        Task { await refreshControlCenterStatus() }
    }

    func refreshControlCenterStatus() async {
        do {
            let controls = try await ControlCenter.shared.currentControls()
            awakeInControlCenter = controls.contains { $0.kind == ControlKind.awake }
            unlockInControlCenter = controls.contains { $0.kind == ControlKind.unlocked }
        } catch {
            awakeInControlCenter = false
            unlockInControlCenter = false
        }
    }

    private func registerAgentIfNeeded() {
        let defaults = UserDefaults.standard
        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let previousVersion = defaults.string(forKey: PrefKey.agentVersion)
        let status = agentService.status
        do {
            // The helper changes with the app, so re-register after updates.
            // If the user disabled it in Login Items, leave it alone.
            if previousVersion != currentVersion, status != .requiresApproval {
                if status == .enabled {
                    try agentService.unregister()
                }
                try agentService.register()
                defaults.set(currentVersion, forKey: PrefKey.agentVersion)
            } else if status == .notRegistered || status == .notFound {
                try agentService.register()
            }
        } catch {
            agentError = error.localizedDescription
        }
        refreshAgentStatus()
    }

    func setOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                if loginService.status != .enabled {
                    try loginService.register()
                }
            } else if loginService.status == .enabled {
                try loginService.unregister()
            }
            UserDefaults.standard.set(enabled, forKey: PrefKey.launchAtLogin)
        } catch {
            statusError = error.localizedDescription
        }
        refreshAgentStatus()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func refreshAgentStatus() {
        agentRunning = agentService.status == .enabled
        agentNeedsApproval = agentService.status == .requiresApproval
        openAtLogin = loginService.status == .enabled
        if agentRunning {
            agentError = nil
        }
        onStatusChange?()
    }

    private func migrateLegacyAgent() {
        let plist = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(AgentKey.legacyPlist)
        let loaded = (try? runLaunchctl(["print", "gui/\(getuid())/\(AgentKey.legacyLabel)"])) ?? false
        if loaded {
            _ = try? runLaunchctl(["bootout", "gui/\(getuid())/\(AgentKey.legacyLabel)"])
        }
        if FileManager.default.fileExists(atPath: plist.path) {
            try? FileManager.default.removeItem(at: plist)
        }
        for path in AgentKey.legacyFiles {
            let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(path)
            if FileManager.default.fileExists(atPath: file.path) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private func runLaunchctl(_ arguments: [String]) throws -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        task.arguments = arguments
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try task.run()
        task.waitUntilExit()
        return task.terminationStatus == 0
    }
}

@MainActor
final class StatusBarController {
    private let statusItem: NSStatusItem
    private let toggleMenuItem: NSMenuItem
    private let unlockMenuItem: NSMenuItem
    private let store: MacUpStore
    private let onOpenWindow: () -> Void

    init(store: MacUpStore, onOpenWindow: @escaping () -> Void) {
        self.store = store
        self.onOpenWindow = onOpenWindow
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        let menu = NSMenu()
        self.toggleMenuItem = NSMenuItem(title: "Keep awake", action: #selector(toggleAwake), keyEquivalent: "")
        self.unlockMenuItem = NSMenuItem(title: "Keep unlocked", action: #selector(toggleUnlocked), keyEquivalent: "")
        self.toggleMenuItem.target = self
        menu.addItem(toggleMenuItem)

        self.unlockMenuItem.target = self
        menu.addItem(unlockMenuItem)
        menu.addItem(.separator())

        let openItem = NSMenuItem(title: "Open MacUp…", action: #selector(openWindow), keyEquivalent: ",")
        openItem.target = self
        menu.addItem(openItem)

        let checkItem = NSMenuItem(title: "Check for updates…", action: #selector(checkUpdates), keyEquivalent: "")
        checkItem.target = self
        menu.addItem(checkItem)

        let quitItem = NSMenuItem(title: "Quit MacUp", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        update()
    }

    func update() {
        let active = store.isAwake || store.isUnlocked
        let visible = store.showInMenuBar && (!store.showInMenuBarOnlyWhenActive || active)
        statusItem.isVisible = visible

        if let button = statusItem.button {
            let symbolName: String
            let toolTip: String
            if store.isUnlocked {
                symbolName = "lock.open.fill"
                toolTip = "MacUp: Keep awake and Keep unlocked are On"
            } else if store.isAwake {
                symbolName = "cup.and.saucer.fill"
                toolTip = "MacUp: Keep awake is On"
            } else {
                symbolName = "cup.and.saucer"
                toolTip = "MacUp: Keep awake is Off"
            }
            let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "MacUp")
            image?.isTemplate = true
            button.image = image
            button.toolTip = toolTip
        }

        toggleMenuItem.state = store.isAwake ? .on : .off
        toggleMenuItem.title = store.isAwake ? "Keep awake (On)" : "Keep awake (Off)"

        unlockMenuItem.state = store.isUnlocked ? .on : .off
        unlockMenuItem.title = store.isUnlocked ? "Keep unlocked (On)" : "Keep unlocked (Off)"
    }

    @objc private func toggleAwake() {
        store.setAwake(!store.isAwake)
    }

    @objc private func toggleUnlocked() {
        store.setUnlocked(!store.isUnlocked)
    }

    @objc private func openWindow() {
        onOpenWindow()
    }

    @objc private func checkUpdates() {
        onOpenWindow()
        store.checkUpdates()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

struct MacUpView: View {
    @Bindable var store: MacUpStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection
                updateSection
                explanationSection
                placementSection
                startupSection
            }
            .padding(20)
        }
        .frame(width: 460, height: min(760, (NSScreen.main?.visibleFrame.height ?? 800) - 60))
    }

    private var updateSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.updateMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if store.updateFailed {
                    Link("View releases", destination: URL(string: "https://github.com/osbyrne/MacUp/releases/latest")!)
                }
            }
            Spacer()
            if store.updateBusy {
                ProgressView().controlSize(.small)
            } else {
                switch store.updateStatus?.action {
                case .restart(let version):
                    Button("Update and restart") { store.checkUpdates(install: version) }
                case .updateInput:
                    Button("Open Nix App Store") { store.openStoreUpdates() }
                case nil:
                    Button("Check for updates") { store.checkUpdates() }
                }
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(store.isAwake ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.12))
                        .frame(width: 44, height: 44)
                    Image(systemName: store.isAwake ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(store.isAwake ? Color.accentColor : Color.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep awake")
                        .font(.headline)
                    Text(
                        store.isAwake ? "Your Mac keeps running with the lid closed." : "Your Mac sleeps normally."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Toggle(
                    "Keep awake",
                    isOn: Binding(
                        get: { store.isAwake },
                        set: { store.setAwake($0) }
                    )
                )
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(store.isToggling)
            }

            Divider()

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(store.isUnlocked ? Color.orange.opacity(0.16) : Color.secondary.opacity(0.12))
                        .frame(width: 44, height: 44)
                    Image(systemName: store.isUnlocked ? "lock.open.fill" : "lock")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(store.isUnlocked ? Color.orange : Color.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep unlocked")
                        .font(.headline)
                    Text(
                        store.isUnlocked
                            ? "Anyone who opens your Mac may access your session."
                            : "Also turns on Keep awake."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Toggle(
                    "Keep unlocked",
                    isOn: Binding(
                        get: { store.isUnlocked },
                        set: { store.setUnlocked($0) }
                    )
                )
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(.orange)
                .disabled(store.isToggling)
            }

            if let error = store.statusError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var explanationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What happens when toggled")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                ExplanationRow(
                    symbol: "cup.and.saucer.fill",
                    color: .accentColor,
                    title: "Keep awake",
                    detail: "Closing the lid locks the screen by default while background tasks continue."
                )

                Divider()

                ExplanationRow(
                    symbol: "lock.open.fill",
                    color: .orange,
                    title: "Keep unlocked",
                    detail: "Skips the lid lock so background tasks continue with the lid closed, while the display still sleeps. Manual locks and macOS security policies still apply."
                )

                Divider()

                ExplanationRow(
                    symbol: "battery.25percent",
                    color: .orange,
                    title: "Battery protection",
                    detail: "Both controls turn off at 10% on battery. Turn them off before putting your Mac in a bag."
                )

                Divider()

                ExplanationRow(
                    symbol: "moon.zzz.fill",
                    color: .secondary,
                    title: "When Keep awake is off",
                    detail: "Keep unlocked turns off and normal sleep resumes."
                )
            }
            .padding(14)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var placementSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Menu bar & Control Center")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Button {
                        store.toggleMenuBar()
                    } label: {
                        Label(
                            store.showInMenuBar ? "Remove from menu bar" : "Add to menu bar",
                            systemImage: store.showInMenuBar ? "menubar.rectangle" : "plus.rectangle.on.rectangle"
                        )
                    }

                    Button {
                        store.addToControlCenter()
                    } label: {
                        Label("Add to Control Center", systemImage: "switch.2")
                    }

                    Spacer()
                }

                if store.showInMenuBar {
                    Label(
                        store.showInMenuBarOnlyWhenActive && !(store.isAwake || store.isUnlocked)
                            ? "Menu bar icon enabled (will appear while MacUp is active)."
                            : "Menu bar icon is enabled.",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if store.hasAllControlsInControlCenter {
                    Label("Keep awake and Keep unlocked are added to Control Center.", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else if store.awakeInControlCenter {
                    Label("Keep awake is in Control Center. You can also add Keep unlocked in Edit Controls.", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else if store.unlockInControlCenter {
                    Label("Keep unlocked is in Control Center. You can also add Keep awake in Edit Controls.", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }

                if store.showControlCenterHint && !store.hasAllControlsInControlCenter {
                    Text("In Control Center, click Edit Controls (or Add Controls in System Settings), search for MacUp, and add Keep awake or Keep unlocked.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle("Show in menu bar only when active", isOn: $store.showInMenuBarOnlyWhenActive)
                    .toggleStyle(.checkbox)
            }
            .padding(14)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var agentStatusText: String {
        if store.agentRunning {
            return "Background agent is running."
        }
        if let error = store.agentError {
            return "Background agent error: \(error)"
        }
        if store.agentNeedsApproval {
            return "Approve MacUp in System Settings > General > Login Items to enable the background agent."
        }
        return "Background agent is not running. Enable MacUp in System Settings > General > Login Items."
    }

    private var startupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Startup")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                Toggle("Open at login", isOn: $store.launchAtLogin)
                    .toggleStyle(.checkbox)

                Toggle("Activate at startup", isOn: $store.activateAtStartup)
                    .toggleStyle(.checkbox)

                Text("Open MacUp at login, then automatically enable Keep awake on power or above 10% battery. The background agent keeps monitoring the lid even when the MacUp window is closed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 20)

                Divider()

                HStack(spacing: 8) {
                    Image(systemName: store.agentRunning ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(store.agentRunning ? Color.green : Color.orange)
                    Text(agentStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Login Items") {
                        store.openLoginItemsSettings()
                    }
                    .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct ExplanationRow: View {
    let symbol: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 20, alignment: .center)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var store: MacUpStore?
    private var statusBar: StatusBarController?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        ControlCenter.shared.reloadAllControls()

        let store = MacUpStore()
        self.store = store

        let statusBar = StatusBarController(store: store) { [weak self] in
            self?.showWindow()
        }
        self.statusBar = statusBar

        store.onStatusChange = { [weak statusBar] in
            statusBar?.update()
        }
        statusBar.update()

        let shouldLaunchHidden = launchedAsLoginItem() || CommandLine.arguments.contains("--background")
        if !shouldLaunchHidden {
            showWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.cleanup()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if store?.showInMenuBar == true {
            sender.orderOut(nil)
            return false
        }
        NSApp.terminate(nil)
        return true
    }

    func windowDidBecomeKey(_ notification: Notification) {
        store?.refreshState()
        store?.refreshAgentStatus()
        Task { await store?.refreshControlCenterStatus() }
    }

    private func showWindow() {
        guard let store else { return }
        if window == nil {
            let hosting = NSHostingController(rootView: MacUpView(store: store))
            let win = NSWindow(contentViewController: hosting)
            win.title = "MacUp"
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.center()
            self.window = win
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        store.refreshState()
        Task { await store.refreshControlCenterStatus() }
    }

    private func launchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        guard event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}

@main
struct MacUpApp {
    static func main() {
        if CommandLine.arguments.contains("--reload") {
            ControlCenter.shared.reloadAllControls()
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
