import AppIntents
import SwiftUI
import WidgetKit
import notify

private func readNotifyFlag(_ name: String) -> Bool {
    var token: Int32 = 0
    guard notify_register_check(name, &token) == 0 else { return false }
    defer { notify_cancel(token) }
    var state: UInt64 = 0
    return notify_get_state(token, &state) == 0 && state == 1
}

struct WakeState: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        readNotifyFlag("com.osbyrne.macup.state")
    }
}

struct UnlockState: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        readNotifyFlag("com.osbyrne.macup.unlock.state")
    }
}

enum WakeError: Error { case unavailable }

struct SetAwake: SetValueIntent {
    static let title: LocalizedStringResource = "Keep awake"
    static let isDiscoverable = false
    @Parameter(title: "On") var value: Bool

    func perform() async throws -> some IntentResult {
        notify_post(value ? "com.osbyrne.macup.on" : "com.osbyrne.macup.off")
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(50))
            if try await WakeState().currentValue() == value {
                ControlCenter.shared.reloadAllControls()
                return .result()
            }
        }
        throw WakeError.unavailable
    }
}

struct SetUnlocked: SetValueIntent {
    static let title: LocalizedStringResource = "Keep unlocked"
    static let isDiscoverable = false
    @Parameter(title: "On") var value: Bool

    func perform() async throws -> some IntentResult {
        notify_post(value ? "com.osbyrne.macup.unlock.on" : "com.osbyrne.macup.unlock.off")
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(50))
            if try await UnlockState().currentValue() == value {
                ControlCenter.shared.reloadAllControls()
                return .result()
            }
        }
        throw WakeError.unavailable
    }
}

struct WakeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.osbyrne.macup.awake", provider: WakeState()) { awake in
            ControlWidgetToggle(isOn: awake, action: SetAwake()) {
                Label("Keep awake", systemImage: "cup.and.saucer")
            } valueLabel: { on in
                Label(on ? "On" : "Off", systemImage: on ? "cup.and.saucer.fill" : "cup.and.saucer")
            }
        }
        .displayName("Keep awake")
        .description("Keep your Mac running with the lid closed. Turns off at 10% on battery.")
    }
}

struct UnlockControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.osbyrne.macup.unlocked", provider: UnlockState()) { unlocked in
            ControlWidgetToggle(isOn: unlocked, action: SetUnlocked()) {
                Label("Keep unlocked", systemImage: "lock")
            } valueLabel: { on in
                Label(on ? "On" : "Off", systemImage: on ? "lock.open.fill" : "lock")
            }
            .tint(.orange)
        }
        .displayName("Keep unlocked")
        .description("Keep your Mac unlocked even with the lid closed. Turns off at 10% on battery.")
    }
}

@main
struct MacUpControlBundle: WidgetBundle {
    var body: some Widget {
        WakeControl()
        UnlockControl()
    }
}
