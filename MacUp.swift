import AppKit
import Carbon.HIToolbox
import AppUpdater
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
    static let agentPid = "com.osbyrne.macup.pid"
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
    static let hasShownPermissionsPrompt = "hasShownPermissionsPrompt"
}

private enum AgentKey {
    static let plistName = "com.osbyrne.macup.agent.plist"
    static let label = "com.osbyrne.macup.agent"
    static let lsregisterPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    static let sudoersPath = "/etc/sudoers.d/macup"
    static let legacyPlist = "Library/LaunchAgents/local.lidlock.plist"
    static let legacyLabel = "local.lidlock"
    static let legacyFiles = [
        "Library/Application Support/LidLock/lidlock",
        "Library/Application Support/LidLock/control",
    ]
}

enum ScreenLockStatus: Equatable {
    case off
    case immediate
    case delayed(seconds: Int)
    case unknown
}

@MainActor
@Observable
final class MacUpStore {
    private let updater = AppUpdater(repository: "osbyrne/MacUp", diskImage: "MacUp.dmg")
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
                if let version {
                    try await Task.detached { try updater.install(approvedVersion: version) }.value
                    NSApp.terminate(nil)
                    return
                }
                let status = try await Task.detached { try updater.check() }.value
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
            try AppUpdater.openStoreUpdates()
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
    private(set) var conflictingAppPath: String?
    private(set) var sleepControlAllowed = false
    private(set) var sleepPermissionError: String?
    private(set) var isRequestingSleepPermission = false
    private(set) var screenLockStatus: ScreenLockStatus = .unknown
    var showPermissionsPrompt = false

    var hasAllPermissions: Bool {
        agentRunning && sleepControlAllowed
    }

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
    var onRequestWindow: (() -> Void)?

    private var stateToken: Int32 = 0
    private var unlockStateToken: Int32 = 0
    private var agentPidToken: Int32 = 0
    private var permissionPollTask: Task<Void, Never>?
    private let agentService = SMAppService.agent(plistName: AgentKey.plistName)
    private let loginService = SMAppService.mainApp

    init() {
        let defaults = UserDefaults.standard
        self.showInMenuBar = defaults.bool(forKey: PrefKey.showInMenuBar)
        self.showInMenuBarOnlyWhenActive = defaults.bool(forKey: PrefKey.showInMenuBarOnlyWhenActive)
        self.activateAtStartup = defaults.bool(forKey: PrefKey.activateAtStartup)
        self.openAtLogin = defaults.bool(forKey: PrefKey.launchAtLogin)

        subscribeState()
        refreshState()
        migrateLegacyAgent()
        refreshSleepControlPermission()
        refreshScreenLockStatus()
        registerAgentIfNeeded()
        Task { await refreshControlCenterStatus() }
    }

    func cleanup() {
        stopPermissionPolling()
        if stateToken != 0 {
            notify_cancel(stateToken)
            stateToken = 0
        }
        if unlockStateToken != 0 {
            notify_cancel(unlockStateToken)
            unlockStateToken = 0
        }
        if agentPidToken != 0 {
            notify_cancel(agentPidToken)
            agentPidToken = 0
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
        notify_register_check(NotifyKey.agentPid, &agentPidToken)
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

    private func ensureReadyForToggle(target: Bool, controlName: String) async -> Bool {
        refreshPermissions(retryRegistrationIfUnregistered: true)
        guard target else { return true }

        if !hasAllPermissions {
            if !sleepControlAllowed && !agentRunning {
                statusError = "Grant permissions before turning on \(controlName)."
            } else if !sleepControlAllowed {
                statusError = "Sleep control permission is required to turn on \(controlName)."
            } else if agentNeedsApproval {
                statusError = "Approve MacUp in System Settings > General > Login Items to turn on \(controlName)."
            } else {
                statusError = "Background agent is not running. Grant permission to enable it."
            }
            presentPermissionsPrompt()
            return false
        }

        if !isAgentProcessAlive() {
            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            if launchdAgentNeedsReRegistration(currentVersion: currentVersion) {
                registerAgentIfNeeded(forceRetry: true)
            } else {
                kickstartAgentIfNeeded()
            }
            for _ in 0..<15 {
                try? await Task.sleep(for: .milliseconds(50))
                if isAgentProcessAlive() {
                    break
                }
            }
        }
        return true
    }

    func setAwake(_ target: Bool) {
        guard !isToggling else { return }
        isToggling = true
        statusError = nil

        Task {
            defer { isToggling = false }
            guard await ensureReadyForToggle(target: target, controlName: "Keep awake") else {
                return
            }
            notify_post(target ? NotifyKey.on : NotifyKey.off)

            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(50))
                refreshState()
                if isAwake == target {
                    ControlCenter.shared.reloadAllControls()
                    return
                }
            }
            refreshPermissions(retryRegistrationIfUnregistered: false)
            if target {
                if !sleepControlAllowed {
                    statusError = "Sleep control permission is required to turn on Keep awake."
                    presentPermissionsPrompt()
                } else if !agentRunning {
                    statusError = "Background agent is not running. Approve MacUp in Login Items."
                    presentPermissionsPrompt()
                } else {
                    statusError = "Could not turn on Keep awake. Check that battery is above 10% and permissions are granted."
                }
            } else {
                statusError = "Could not reach the background agent. Check System Settings > General > Login Items."
            }
        }
    }

    func setUnlocked(_ target: Bool) {
        guard !isToggling else { return }
        isToggling = true
        statusError = nil

        Task {
            defer { isToggling = false }
            guard await ensureReadyForToggle(target: target, controlName: "Keep unlocked") else {
                return
            }
            notify_post(target ? NotifyKey.unlockOn : NotifyKey.unlockOff)

            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(50))
                refreshState()
                if isUnlocked == target {
                    ControlCenter.shared.reloadAllControls()
                    return
                }
            }
            refreshPermissions(retryRegistrationIfUnregistered: false)
            if target {
                if !sleepControlAllowed {
                    statusError = "Sleep control permission is required to turn on Keep unlocked."
                    presentPermissionsPrompt()
                } else if !agentRunning {
                    statusError = "Background agent is not running. Approve MacUp in Login Items."
                    presentPermissionsPrompt()
                } else {
                    statusError = "Could not turn on Keep unlocked. Check that battery is above 10% and permissions are granted."
                }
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

    func maybeShowFirstLaunchPermissionsPrompt() {
        refreshPermissions(retryRegistrationIfUnregistered: true)
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: PrefKey.hasShownPermissionsPrompt) {
            defaults.set(true, forKey: PrefKey.hasShownPermissionsPrompt)
            if !hasAllPermissions {
                Task { @MainActor [weak self] in
                    await Task.yield()
                    guard let self, !self.hasAllPermissions else { return }
                    self.showPermissionsPrompt = true
                }
            }
        }
    }

    func presentPermissionsPrompt() {
        refreshPermissions(retryRegistrationIfUnregistered: true)
        onRequestWindow?()
        showPermissionsPrompt = true
    }

    func refreshPermissions(retryRegistrationIfUnregistered: Bool = false) {
        refreshSleepControlPermission()
        refreshScreenLockStatus()
        if retryRegistrationIfUnregistered {
            let status = agentService.status
            if status == .notRegistered || status == .notFound || (status == .enabled && !isAgentProcessAlive()) {
                registerAgentIfNeeded(forceRetry: false)
                return
            }
        }
        refreshAgentStatus()
    }

    func startPermissionPolling() {
        guard permissionPollTask == nil else { return }
        permissionPollTask = Task { [weak self] in
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                self.refreshPermissions(retryRegistrationIfUnregistered: false)
                if self.hasAllPermissions {
                    self.permissionPollTask = nil
                    return
                }
            }
            self?.permissionPollTask = nil
        }
    }

    func stopPermissionPolling() {
        permissionPollTask?.cancel()
        permissionPollTask = nil
    }

    func registerAgentIfNeeded(forceRetry: Bool = false) {
        let defaults = UserDefaults.standard
        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let previousVersion = defaults.string(forKey: PrefKey.agentVersion)
        let status = agentService.status

        conflictingAppPath = nil

        if status == .requiresApproval && !forceRetry {
            agentError = nil
            refreshAgentStatus()
            return
        }

        let needsVersionRefresh = (previousVersion != currentVersion) && (status != .requiresApproval)
        let staleLaunchdJob = (status == .enabled) && launchdAgentNeedsReRegistration(currentVersion: currentVersion)
        let needsRegistration = forceRetry || status == .notRegistered || status == .notFound || needsVersionRefresh || staleLaunchdJob
        guard needsRegistration else {
            refreshAgentStatus()
            return
        }

        if status == .notRegistered || status == .notFound || staleLaunchdJob {
            pruneDeletedLaunchServicesEntries()
        }

        do {
            // The helper changes with the app, so re-register after updates or if launchd
            // is stuck on a stale bundle version / EX_CONFIG. Booting out the existing
            // launchd job ensures smd submits a fresh job for the current bundle.
            if status == .enabled && (needsVersionRefresh || staleLaunchdJob || forceRetry) {
                try? agentService.unregister()
                bootoutAgentAndWait()
            }
            try agentService.register()
            defaults.set(currentVersion, forKey: PrefKey.agentVersion)
            agentError = nil
        } catch {
            if agentService.status == .requiresApproval {
                agentError = nil
                refreshAgentStatus()
                return
            }

            // Refresh LaunchServices for this bundle in case a stale or moved copy
            // caused backgroundtaskmanagementd to reject the process signature (EPERM).
            refreshLaunchServicesRegistration()
            do {
                try agentService.register()
                defaults.set(currentVersion, forKey: PrefKey.agentVersion)
                agentError = nil
            } catch let retryError {
                if agentService.status == .requiresApproval {
                    agentError = nil
                } else if let conflict = findConflictingAppCopy() {
                    conflictingAppPath = conflict
                    agentError = "Another copy of MacUp at \(conflict) is blocking registration. Remove the other copy, then try again."
                } else {
                    agentError = retryError.localizedDescription
                }
            }
        }
        refreshAgentStatus()
    }

    func requestAgentPermission() {
        registerAgentIfNeeded(forceRetry: true)
        if !agentRunning {
            openLoginItemsSettings()
            startPermissionPolling()
        } else {
            statusError = nil
            if !isAgentProcessAlive() {
                kickstartAgentIfNeeded()
            }
        }
    }

    func revealConflictingApp() {
        guard let path = conflictingAppPath else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func removeConflictingAppAndRetry() {
        guard let path = conflictingAppPath else { return }
        let url = URL(fileURLWithPath: path)
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            _ = runProcess(AgentKey.lsregisterPath, arguments: ["-u", path])
            refreshLaunchServicesRegistration()
            conflictingAppPath = nil
            agentError = nil
            registerAgentIfNeeded(forceRetry: true)
        } catch {
            agentError = "Could not move \(path) to Trash: \(error.localizedDescription)"
        }
    }

    func refreshSleepControlPermission() {
        sleepControlAllowed = checkSleepControlPermission()
        if sleepControlAllowed {
            sleepPermissionError = nil
        }
    }

    func refreshScreenLockStatus() {
        guard let output = runCommandOutput(
            "/usr/sbin/sysadminctl",
            arguments: ["-screenLock", "status"],
            includeStderr: true
        ) else {
            screenLockStatus = .unknown
            return
        }
        screenLockStatus = Self.parseScreenLockStatus(output)
    }

    func openLockScreenSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated static func parseScreenLockStatus(_ output: String) -> ScreenLockStatus {
        let lower = output.lowercased()
        if lower.contains("screenlock is off") {
            return .off
        }
        if lower.contains("screenlock delay is immediate") {
            return .immediate
        }
        if let range = lower.range(of: "screenlock delay is ") {
            let tail = lower[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if let token = tail.split(whereSeparator: \.isWhitespace).first,
               let seconds = Int(token)
            {
                return seconds == 0 ? .immediate : .delayed(seconds: seconds)
            }
        }
        return .unknown
    }

    func requestSleepControlPermission() {
        guard !isRequestingSleepPermission else { return }
        isRequestingSleepPermission = true
        sleepPermissionError = nil
        defer { isRequestingSleepPermission = false }

        let sudoersContent = Self.buildSudoersContent(username: NSUserName())
        let shellCommand = Self.buildInstallSudoersShellCommand(sudoersContent: sudoersContent)
        let escapedCommand = shellCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let scriptSource = """
            do shell script "\(escapedCommand)" with administrator privileges with prompt "MacUp needs administrator permission to keep your Mac awake with the lid closed."
            """

        var errorInfo: NSDictionary?
        if let script = NSAppleScript(source: scriptSource) {
            _ = script.executeAndReturnError(&errorInfo)
        } else {
            sleepPermissionError = "Could not prepare administrator authorization prompt."
        }

        if let errorInfo {
            let errorNumber = errorInfo[NSAppleScript.errorNumber] as? Int
            if errorNumber != -128 {
                let message = (errorInfo[NSAppleScript.errorBriefMessage] as? String)
                    ?? (errorInfo[NSAppleScript.errorMessage] as? String)
                    ?? "Could not grant sleep control permission."
                sleepPermissionError = message
            }
        }

        refreshPermissions(retryRegistrationIfUnregistered: true)
        if sleepControlAllowed {
            statusError = nil
            sleepPermissionError = nil
            if agentRunning {
                kickstartAgentIfNeeded()
            }
        }
    }

    func requestMissingPermissions() {
        if !sleepControlAllowed {
            requestSleepControlPermission()
        }
        if !agentRunning {
            requestAgentPermission()
        }
        if hasAllPermissions {
            showPermissionsPrompt = false
        }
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
        let status = agentService.status
        agentRunning = status == .enabled
        agentNeedsApproval = status == .requiresApproval
        openAtLogin = loginService.status == .enabled
        if agentRunning || agentNeedsApproval {
            agentError = nil
            conflictingAppPath = nil
        }
        onStatusChange?()
    }

    private func isAgentProcessAlive() -> Bool {
        guard agentPidToken != 0 else { return false }
        var value: UInt64 = 0
        guard notify_get_state(agentPidToken, &value) == 0, value > 0, value <= UInt64(Int32.max) else {
            return false
        }
        let pid = pid_t(value)
        return kill(pid, 0) == 0 || errno == EPERM
    }

    private func kickstartAgentIfNeeded() {
        _ = try? runLaunchctl(["kickstart", "-k", "gui/\(getuid())/\(AgentKey.label)"])
    }

    private func bootoutAgentAndWait() {
        let target = "gui/\(getuid())/\(AgentKey.label)"
        _ = try? runLaunchctl(["bootout", target])
        for _ in 0..<10 {
            if runCommandOutput("/bin/launchctl", arguments: ["print", target]) == nil {
                break
            }
            usleep(50_000)
        }
    }

    private func launchdAgentNeedsReRegistration(currentVersion: String) -> Bool {
        let target = "gui/\(getuid())/\(AgentKey.label)"
        guard let output = runCommandOutput("/bin/launchctl", arguments: ["print", target]) else {
            return true
        }
        return Self.launchctlOutputNeedsReRegistration(output, expectedVersion: currentVersion)
    }

    nonisolated static func launchctlOutputNeedsReRegistration(_ output: String, expectedVersion: String) -> Bool {
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("parent bundle version = ") {
                let version = String(line.dropFirst("parent bundle version = ".count))
                    .trimmingCharacters(in: .whitespaces)
                if !expectedVersion.isEmpty && version != expectedVersion {
                    return true
                }
            }
            if line == "job state = spawn failed" {
                return true
            }
            if line.hasPrefix("last exit code = ") && (line.contains("EX_CONFIG") || line.hasPrefix("last exit code = 78")) {
                return true
            }
        }
        return false
    }

    private func checkSleepControlPermission() -> Bool {
        guard let output = runCommandOutput("/usr/bin/sudo", arguments: ["-n", "-l"]) else {
            return false
        }
        return Self.sudoersOutputAllowsSleepControl(output)
    }

    nonisolated static func buildSudoersContent(username: String) -> String {
        var lines = [
            "Cmnd_Alias PMSET_MACUP = /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0",
            "%admin ALL=(ALL) NOPASSWD: PMSET_MACUP",
        ]
        if isSafePosixUsername(username) {
            lines.append("\(username) ALL=(ALL) NOPASSWD: PMSET_MACUP")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private nonisolated static func isSafePosixUsername(_ username: String) -> Bool {
        guard !username.isEmpty, username.count <= 64 else { return false }
        return username.unicodeScalars.allSatisfy { scalar in
            (scalar >= "a" && scalar <= "z")
                || (scalar >= "A" && scalar <= "Z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "_" || scalar == "-" || scalar == "."
        }
    }

    private nonisolated static func buildInstallSudoersShellCommand(sudoersContent: String) -> String {
        let lines = sudoersContent.split(whereSeparator: \.isNewline).map { line in
            "'" + line.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }
        let printfArgs = lines.joined(separator: " ")
        return "tmp=$(mktemp /tmp/macup-sudoers.XXXXXX) && trap 'rm -f \"$tmp\"' EXIT && printf '%s\\n' \(printfArgs) > \"$tmp\" && chmod 0440 \"$tmp\" && chown root:wheel \"$tmp\" && /usr/sbin/visudo -cf \"$tmp\" && mkdir -p /etc/sudoers.d && mv \"$tmp\" \(AgentKey.sudoersPath)"
    }

    nonisolated static func sudoersOutputAllowsSleepControl(_ output: String) -> Bool {
        let rawLines = output.split(whereSeparator: \.isNewline).map(String.init)
        var inCommandsSection = false
        var ruleLines: [String] = []

        for line in rawLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !inCommandsSection {
                if trimmed.contains("may run the following commands") {
                    inCommandsSection = true
                }
                continue
            }
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("(") {
                ruleLines.append(trimmed)
            } else if !ruleLines.isEmpty {
                ruleLines[ruleLines.count - 1] += " " + trimmed
            }
        }

        var allowsDisableSleep = false
        var allowsEnableSleep = false

        for rule in ruleLines {
            guard let closeParen = rule.firstIndex(of: ")") else { continue }
            let body = rule[rule.index(after: closeParen)...]
            var isNoPasswd = false

            for segment in body.split(separator: ",") {
                var text = segment.trimmingCharacters(in: .whitespaces)
                while let colon = text.firstIndex(of: ":") {
                    let prefix = String(text[..<colon]).trimmingCharacters(in: .whitespaces)
                    let isTag = !prefix.isEmpty && prefix.unicodeScalars.allSatisfy {
                        ($0 >= "A" && $0 <= "Z") || $0 == "_"
                    }
                    guard isTag else { break }
                    if prefix == "NOPASSWD" {
                        isNoPasswd = true
                    } else if prefix == "PASSWD" {
                        isNoPasswd = false
                    }
                    text = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                }

                guard isNoPasswd else { continue }
                let normalized = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                if normalized == "ALL"
                    || normalized == "/usr/bin/pmset *"
                    || normalized == "/usr/bin/pmset -a disablesleep *"
                {
                    allowsDisableSleep = true
                    allowsEnableSleep = true
                } else if normalized == "/usr/bin/pmset -a disablesleep 1" {
                    allowsDisableSleep = true
                } else if normalized == "/usr/bin/pmset -a disablesleep 0" {
                    allowsEnableSleep = true
                }
            }
        }

        return allowsDisableSleep && allowsEnableSleep
    }

    private func pruneDeletedLaunchServicesEntries() {
        let currentURL = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        let registeredURLs = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)
        var pruned = false
        for url in registeredURLs {
            let normalized = url.resolvingSymlinksInPath().standardizedFileURL
            if normalized != currentURL, !FileManager.default.fileExists(atPath: normalized.path) {
                _ = runProcess(AgentKey.lsregisterPath, arguments: ["-u", normalized.path])
                pruned = true
            }
        }
        if pruned {
            _ = runProcess(AgentKey.lsregisterPath, arguments: ["-f", currentURL.path])
        }
    }

    private func refreshLaunchServicesRegistration() {
        pruneDeletedLaunchServicesEntries()
        let currentURL = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL
        _ = runProcess(AgentKey.lsregisterPath, arguments: ["-f", currentURL.path])
    }

    private func findConflictingAppCopy() -> String? {
        let currentURL = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL
        var candidates: [URL] = []
        if let bundleID = Bundle.main.bundleIdentifier {
            candidates.append(contentsOf: NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID))
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        candidates.append(contentsOf: [
            URL(fileURLWithPath: "/Applications/MacUp.app"),
            home.appendingPathComponent("Applications/MacUp.app"),
            home.appendingPathComponent("Applications/Nix App Store Apps/MacUp.app"),
        ])

        for candidate in candidates {
            guard FileManager.default.fileExists(atPath: candidate.path) else { continue }
            let normalized = candidate.resolvingSymlinksInPath().standardizedFileURL
            if normalized != currentURL {
                return normalized.path
            }
        }
        return nil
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
        runProcess("/bin/launchctl", arguments: arguments)
    }

    private func runProcess(_ executablePath: String, arguments: [String]) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executablePath)
        task.arguments = arguments
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func runCommandOutput(
        _ executablePath: String,
        arguments: [String],
        includeStderr: Bool = false
    ) -> String? {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: executablePath)
        task.arguments = arguments
        task.standardOutput = pipe
        task.standardError = includeStderr ? pipe : FileHandle.nullDevice
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else { return nil }
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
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
                if !store.hasAllPermissions {
                    permissionsBannerSection
                }
                explanationSection
                placementSection
                startupSection
                updateSection
            }
            .padding(20)
        }
        .frame(width: 460, height: min(760, (NSScreen.main?.visibleFrame.height ?? 800) - 60))
        .sheet(isPresented: $store.showPermissionsPrompt) {
            PermissionsPromptView(store: store)
        }
    }

    private var permissionsBannerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(.orange)
                Text("Permissions needed")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Grant permissions") {
                    store.presentPermissionsPrompt()
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }

            if !store.agentRunning {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(agentStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if store.conflictingAppPath != nil {
                        Button("Remove old copy") {
                            store.removeConflictingAppAndRetry()
                        }
                        .controlSize(.small)
                    }
                    Button(store.agentNeedsApproval ? "Open Login Items" : "Enable") {
                        store.requestAgentPermission()
                    }
                    .controlSize(.small)
                }
            }

            if !store.sleepControlAllowed {
                if !store.agentRunning {
                    Divider()
                }
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(sleepStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if store.isRequestingSleepPermission {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Grant permission") {
                            store.requestSleepControlPermission()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.30), lineWidth: 1)
        )
    }

    private var updateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Check for updates")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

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
            .padding(14)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

            if store.screenLockStatus == .immediate {
                HStack(alignment: .center, spacing: 8) {
                    Label(
                        "macOS locks immediately when the display turns off or the lid closes. Change Require password in Lock Screen settings if your Mac still locks.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Lock Screen") {
                        store.openLockScreenSettings()
                    }
                    .controlSize(.small)
                }
            }

            if let error = store.statusError {
                HStack(alignment: .center, spacing: 8) {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if !store.hasAllPermissions {
                        Button("Fix permissions") {
                            store.presentPermissionsPrompt()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var explanationSection: some View {
        ExplanationRow(
            symbol: "battery.25percent",
            color: .orange,
            title: "Battery protection",
            detail: "Both controls turn off at 10% on battery. Turn them off before putting your Mac in a bag."
        )
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

                    if !store.hasAllControlsInControlCenter {
                        Button {
                            store.addToControlCenter()
                        } label: {
                            Label("Add to Control Center", systemImage: "switch.2")
                        }
                    }

                    Spacer()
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
        if store.agentNeedsApproval {
            return "Approve MacUp in System Settings > General > Login Items to enable the background agent."
        }
        if let error = store.agentError {
            return "Background agent error: \(error)"
        }
        return "Background agent is not running. Enable it so Keep awake works in the background."
    }

    private var sleepStatusText: String {
        if store.sleepControlAllowed {
            return "Sleep control permission is granted."
        }
        if let error = store.sleepPermissionError {
            return "Sleep control permission error: \(error)"
        }
        return "Administrator permission is needed so MacUp can disable sleep when the lid is closed."
    }

    private var startupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Startup & permissions")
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
                    if !store.agentRunning {
                        Button(store.agentNeedsApproval ? "Allow in Login Items" : "Enable") {
                            store.requestAgentPermission()
                        }
                        .controlSize(.small)
                    } else {
                        Button("Login Items") {
                            store.openLoginItemsSettings()
                        }
                        .controlSize(.small)
                    }
                }

                Divider()

                HStack(spacing: 8) {
                    Image(systemName: store.sleepControlAllowed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(store.sleepControlAllowed ? Color.green : Color.orange)
                    Text(sleepStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if !store.sleepControlAllowed {
                        if store.isRequestingSleepPermission {
                            ProgressView().controlSize(.small)
                        } else {
                            Button("Grant permission") {
                                store.requestSleepControlPermission()
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct PermissionsPromptView: View {
    @Bindable var store: MacUpStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(store.hasAllPermissions ? Color.green.opacity(0.16) : Color.orange.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: store.hasAllPermissions ? "checkmark.shield.fill" : "lock.shield.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(store.hasAllPermissions ? Color.green : Color.orange)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.hasAllPermissions ? "Permissions granted" : "Permissions needed")
                        .font(.headline)
                    Text(
                        store.hasAllPermissions
                            ? "MacUp is ready to keep your Mac awake with the lid closed."
                            : "MacUp needs these permissions to keep your Mac awake with the lid closed."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: store.agentRunning ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(store.agentRunning ? Color.green : Color.orange)
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Background agent")
                            .font(.subheadline.weight(.semibold))
                        Text(agentDetailText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()

                    if store.agentRunning {
                        Text("Allowed")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.green)
                    } else {
                        VStack(alignment: .trailing, spacing: 6) {
                            Button(store.agentNeedsApproval ? "Open Login Items" : "Enable") {
                                store.requestAgentPermission()
                            }
                            .controlSize(.small)

                            if store.conflictingAppPath != nil {
                                Button("Remove old copy") {
                                    store.removeConflictingAppAndRetry()
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }

                Divider()

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: store.sleepControlAllowed ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(store.sleepControlAllowed ? Color.green : Color.orange)
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Sleep control")
                            .font(.subheadline.weight(.semibold))
                        Text(sleepDetailText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()

                    if store.sleepControlAllowed {
                        Text("Allowed")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.green)
                    } else if store.isRequestingSleepPermission {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Grant permission") {
                            store.requestSleepControlPermission()
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(14)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                if !store.hasAllPermissions {
                    Button("Not now") {
                        store.showPermissionsPrompt = false
                    }
                }
                Spacer()
                if store.hasAllPermissions {
                    Button("Done") {
                        store.showPermissionsPrompt = false
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(primaryActionTitle) {
                        store.requestMissingPermissions()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isRequestingSleepPermission)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 430)
        .onAppear {
            store.refreshPermissions(retryRegistrationIfUnregistered: true)
            if !store.hasAllPermissions {
                store.startPermissionPolling()
            }
        }
        .onDisappear {
            store.stopPermissionPolling()
        }
    }

    private var agentDetailText: String {
        if store.agentRunning {
            return "The background agent is enabled and ready."
        }
        if store.agentNeedsApproval {
            return "Approve MacUp in System Settings > General > Login Items so it can keep monitoring the lid."
        }
        if let error = store.agentError {
            return error
        }
        return "Runs in the background so Keep awake and Keep unlocked work even when this window is closed."
    }

    private var sleepDetailText: String {
        if store.sleepControlAllowed {
            return "MacUp can toggle macOS sleep without asking for your password each time."
        }
        if let error = store.sleepPermissionError {
            return error
        }
        return "Adds a scoped sudoers rule for pmset disablesleep so MacUp can keep your Mac awake with the lid closed."
    }

    private var primaryActionTitle: String {
        if !store.sleepControlAllowed && !store.agentRunning {
            return "Grant permissions"
        }
        if !store.sleepControlAllowed {
            return "Grant sleep permission"
        }
        return store.agentNeedsApproval ? "Open Login Items" : "Enable background agent"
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
        setupMainMenu()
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
        store.onRequestWindow = { [weak self] in
            self?.showWindow()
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
        store?.refreshPermissions(retryRegistrationIfUnregistered: true)
        Task { await store?.refreshControlCenterStatus() }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "MacUp")
        appMenu.addItem(NSMenuItem(title: "Hide MacUp", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        let hideOthersItem = NSMenuItem(
            title: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)
        appMenu.addItem(NSMenuItem(title: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit MacUp", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenu.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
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
        store.maybeShowFirstLaunchPermissionsPrompt()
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
        if CommandLine.arguments.contains("--test") {
            let ok = runSelfTests()
            exit(ok ? 0 : 1)
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    private static func runSelfTests() -> Bool {
        let wrappedAmphetamine = """
            User osbyrne may run the following commands on water:
                (ALL) ALL
                (ALL) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a
                    disablesleep 0
                (ALL) NOPASSWD: /Library/Mole/mole-admin *
            """
        guard MacUpStore.sudoersOutputAllowsSleepControl(wrappedAmphetamine) else { return false }

        let onlyDisable = """
            User test may run the following commands on host:
                (ALL) NOPASSWD: /usr/bin/pmset -a disablesleep 1
            """
        guard !MacUpStore.sudoersOutputAllowsSleepControl(onlyDisable) else { return false }

        let passwordRequired = """
            User test may run the following commands on host:
                (ALL) ALL
                (ALL) PASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0
            """
        guard !MacUpStore.sudoersOutputAllowsSleepControl(passwordRequired) else { return false }

        let nopasswdAll = """
            User test may run the following commands on host:
                (ALL) NOPASSWD: ALL
            """
        guard MacUpStore.sudoersOutputAllowsSleepControl(nopasswdAll) else { return false }

        let resetToPasswd = """
            User test may run the following commands on host:
                (ALL) NOPASSWD: /usr/bin/pmset -a disablesleep 1, PASSWD: /usr/bin/pmset -a disablesleep 0
            """
        guard !MacUpStore.sudoersOutputAllowsSleepControl(resetToPasswd) else { return false }

        let separateLines = """
            User test may run the following commands on host:
                (root) NOPASSWD: /usr/bin/pmset -a disablesleep 0
                (root) NOPASSWD: /usr/bin/pmset -a disablesleep 1
            """
        guard MacUpStore.sudoersOutputAllowsSleepControl(separateLines) else { return false }

        let generated = MacUpStore.buildSudoersContent(username: "alice_1")
        guard generated.contains("Cmnd_Alias PMSET_MACUP = /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"),
              generated.contains("%admin ALL=(ALL) NOPASSWD: PMSET_MACUP"),
              generated.contains("alice_1 ALL=(ALL) NOPASSWD: PMSET_MACUP")
        else { return false }

        let unsafeUser = MacUpStore.buildSudoersContent(username: "bad user;rm -rf /")
        guard !unsafeUser.contains("bad user") else { return false }

        let healthyLaunchctl = """
            gui/501/com.osbyrne.macup.agent = {
                state = running
                parent bundle identifier = com.osbyrne.macup
                parent bundle version = 1.7.0
                last exit code = (never exited)
                job state = running
            }
            """
        guard !MacUpStore.launchctlOutputNeedsReRegistration(healthyLaunchctl, expectedVersion: "1.7.0") else {
            return false
        }

        let staleVersionLaunchctl = """
            gui/501/com.osbyrne.macup.agent = {
                state = running
                parent bundle identifier = com.osbyrne.macup
                parent bundle version = 1.5.1
                job state = running
            }
            """
        guard MacUpStore.launchctlOutputNeedsReRegistration(staleVersionLaunchctl, expectedVersion: "1.7.0") else {
            return false
        }

        let exConfigLaunchctl = """
            gui/501/com.osbyrne.macup.agent = {
                state = spawn scheduled
                parent bundle identifier = com.osbyrne.macup
                parent bundle version = 1.7.0
                last exit code = 78: EX_CONFIG
                job state = spawn failed
            }
            """
        guard MacUpStore.launchctlOutputNeedsReRegistration(exConfigLaunchctl, expectedVersion: "1.7.0") else {
            return false
        }

        guard MacUpStore.parseScreenLockStatus("2027-01-02 01:08:36 sysadminctl[1:2] screenLock delay is immediate") == .immediate else {
            return false
        }
        guard MacUpStore.parseScreenLockStatus("sysadminctl[1:2] screenLock is off") == .off else {
            return false
        }
        guard MacUpStore.parseScreenLockStatus("sysadminctl[1:2] screenLock delay is 300 seconds") == .delayed(seconds: 300) else {
            return false
        }
        guard MacUpStore.parseScreenLockStatus("sysadminctl[1:2] screenLock delay is 0 seconds") == .immediate else {
            return false
        }
        guard MacUpStore.parseScreenLockStatus("unexpected output") == .unknown else {
            return false
        }

        return true
    }
}
