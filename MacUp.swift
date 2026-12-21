import AppKit
import Carbon.HIToolbox
import Observation
import ServiceManagement
import SwiftUI
import WidgetKit
import notify

private enum NotifyKey {
    static let on = "com.osbyrne.macup.on"
    static let off = "com.osbyrne.macup.off"
    static let state = "com.osbyrne.macup.state"
    static let ui = "com.osbyrne.macup.ui"
}

private enum PrefKey {
    static let showInMenuBar = "showInMenuBar"
    static let showInMenuBarOnlyWhenActive = "showInMenuBarOnlyWhenActive"
    static let activateAtStartup = "activateAtStartup"
}

@MainActor
@Observable
final class MacUpStore {
    var isAwake = false
    var isToggling = false
    var statusError: String?
    var inControlCenter = false
    var showControlCenterHint = false

    var showInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showInMenuBar, forKey: PrefKey.showInMenuBar)
            syncLoginItem()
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

    var onStatusChange: (() -> Void)?

    private var stateToken: Int32 = 0
    private var uiToken: Int32 = 0

    init() {
        let defaults = UserDefaults.standard
        self.showInMenuBar = defaults.bool(forKey: PrefKey.showInMenuBar)
        self.showInMenuBarOnlyWhenActive = defaults.bool(forKey: PrefKey.showInMenuBarOnlyWhenActive)
        self.activateAtStartup = defaults.bool(forKey: PrefKey.activateAtStartup)

        registerUIProcess()
        subscribeState()
        refreshState()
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
    }

    func refreshState() {
        guard stateToken != 0 else { return }
        var value: UInt64 = 0
        if notify_get_state(stateToken, &value) == 0 {
            isAwake = (value == 1)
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
                statusError = "Could not turn on Keep awake. Check that the background agent is running and battery is above 10%."
            } else {
                statusError = "Could not reach the background agent."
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
            inControlCenter = controls.contains { $0.kind == "com.osbyrne.macup.awake" }
        } catch {
            inControlCenter = false
        }
    }

    private func syncLoginItem() {
        do {
            if showInMenuBar {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            // Registration may fail if running outside ~/Applications or ad-hoc signed.
        }
    }
}

@MainActor
final class StatusBarController {
    private let statusItem: NSStatusItem
    private let toggleMenuItem: NSMenuItem
    private let store: MacUpStore
    private let onOpenWindow: () -> Void

    init(store: MacUpStore, onOpenWindow: @escaping () -> Void) {
        self.store = store
        self.onOpenWindow = onOpenWindow
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        let menu = NSMenu()
        self.toggleMenuItem = NSMenuItem(title: "Keep awake", action: #selector(toggleAwake), keyEquivalent: "")
        self.toggleMenuItem.target = self
        menu.addItem(toggleMenuItem)
        menu.addItem(.separator())

        let openItem = NSMenuItem(title: "Open MacUp…", action: #selector(openWindow), keyEquivalent: ",")
        openItem.target = self
        menu.addItem(openItem)

        let quitItem = NSMenuItem(title: "Quit MacUp", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        update()
    }

    func update() {
        let visible = store.showInMenuBar && (!store.showInMenuBarOnlyWhenActive || store.isAwake)
        statusItem.isVisible = visible

        if let button = statusItem.button {
            let symbolName = store.isAwake ? "cup.and.saucer.fill" : "cup.and.saucer"
            let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "MacUp")
            image?.isTemplate = true
            button.image = image
            button.toolTip = store.isAwake ? "MacUp: Keep awake is On" : "MacUp: Keep awake is Off"
        }

        toggleMenuItem.state = store.isAwake ? .on : .off
        toggleMenuItem.title = store.isAwake ? "Keep awake (On)" : "Keep awake (Off)"
    }

    @objc private func toggleAwake() {
        store.setAwake(!store.isAwake)
    }

    @objc private func openWindow() {
        onOpenWindow()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

struct MacUpView: View {
    @Bindable var store: MacUpStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection
            explanationSection
            placementSection
            startupSection
        }
        .padding(20)
        .frame(width: 460)
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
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
                    Text(store.isAwake ? "Active; your Mac stays awake with the lid closed." : "Off; normal macOS sleep is enabled.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
                    title: "When turned on",
                    detail: "Disables system sleep so your Mac keeps running with the lid closed. Closing the lid immediately locks your screen and turns off the display while background tasks and network stay active."
                )

                Divider()

                ExplanationRow(
                    symbol: "battery.25percent",
                    color: .orange,
                    title: "Battery protection",
                    detail: "Automatically turns off at 10% battery or less to avoid draining your Mac. Turn it off before putting your Mac in a bag."
                )

                Divider()

                ExplanationRow(
                    symbol: "moon.zzz.fill",
                    color: .secondary,
                    title: "When turned off",
                    detail: "Restores normal macOS sleep behavior immediately. Closing the lid puts your Mac to sleep as usual."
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
                        store.showInMenuBarOnlyWhenActive && !store.isAwake
                            ? "Menu bar icon enabled (will appear while Keep awake is active)."
                            : "Menu bar icon is enabled.",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if store.inControlCenter {
                    Label("Keep awake is added to Control Center.", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else if store.showControlCenterHint {
                    Text("In Control Center, click Edit Controls (or Add Controls in System Settings), search for MacUp, and add Keep awake.")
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

    private var startupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Startup")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Toggle("Activate at startup", isOn: $store.activateAtStartup)
                    .toggleStyle(.checkbox)

                Text("Automatically enable Keep awake when you log in, as long as your Mac is on power or above 10% battery.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 20)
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
