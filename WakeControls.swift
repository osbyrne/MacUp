import AppIntents
import SwiftUI
import WidgetKit
import notify

struct WakeState: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        var token: Int32 = 0
        guard notify_register_check("com.osbyrne.wakemac.state", &token) == 0 else { return false }
        defer { notify_cancel(token) }
        var state: UInt64 = 0
        return notify_get_state(token, &state) == 0 && state == 1
    }
}

enum WakeError: Error { case unavailable }

struct SetAwake: SetValueIntent {
    static let title: LocalizedStringResource = "Keep awake"
    static let isDiscoverable = false
    @Parameter(title: "On") var value: Bool

    func perform() async throws -> some IntentResult {
        notify_post(value ? "com.osbyrne.wakemac.on" : "com.osbyrne.wakemac.off")
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(50))
            if try await WakeState().currentValue() == value { return .result() }
        }
        throw WakeError.unavailable
    }
}

@main
struct WakeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.osbyrne.wakemac.awake", provider: WakeState()) { awake in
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
