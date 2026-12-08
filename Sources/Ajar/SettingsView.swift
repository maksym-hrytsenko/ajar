import AjarCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var controller: SessionController
    @ObservedObject var preferences: Preferences
    @State private var loginStatus = SMAppService.mainApp.status

    private static let hours = [1, 2, 4, 8, 12, 24]

    var body: some View {
        Form {
            Section {
                Toggle(text("settings.login"), isOn: Binding(get: { loginStatus == .enabled }, set: setLaunchAtLogin))
                if loginStatus == .requiresApproval {
                    Button(text("settings.loginApprove")) { SMAppService.openSystemSettingsLoginItems() }
                }
                Picker(text("settings.language"), selection: $preferences.language) {
                    Text(text("settings.languageSystem")).tag(Language.system)
                    Text(verbatim: "Українська").tag(Language.uk)
                    Text(verbatim: "English").tag(Language.en)
                    Text(verbatim: "Русский").tag(Language.ru)
                }
                LabeledContent(text("settings.hotkey")) {
                    HotKeyRecorder(preferences: preferences)
                }
                if preferences.hotKeyFailed {
                    Text(text("settings.hotkeyFailed")).font(.callout).foregroundStyle(.red)
                }
            }
            Section {
                hoursPicker("settings.timer", $preferences.timerHours)
                Picker(text("settings.battery"), selection: $preferences.lowBatteryPercent) {
                    Text(text("settings.never")).tag(0)
                    ForEach([10, 15, 20, 30, 40, 50], id: \.self) { Text(verbatim: "\($0)%").tag($0) }
                }
                hoursPicker("settings.reminder", $preferences.reminderHours)
            } footer: {
                Text(text("settings.safetyNote", SessionLimits.hardBatteryFloor))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                LabeledContent(text("settings.helper")) {
                    Button(text("settings.helperRemove")) { controller.removeHelper() }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
    }

    private func text(_ key: String, _ arguments: CVarArg...) -> String {
        arguments.isEmpty ? preferences.text(key) : String(format: preferences.text(key), arguments: arguments)
    }

    private func hoursPicker(_ key: String, _ selection: Binding<Int>) -> some View {
        Picker(text(key), selection: selection) {
            Text(text("settings.never")).tag(0)
            ForEach(Self.hours, id: \.self) { Text(preferences.duration(TimeInterval($0) * 3600)).tag($0) }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        if enabled {
            try? SMAppService.mainApp.register()
        } else {
            try? SMAppService.mainApp.unregister()
        }
        loginStatus = SMAppService.mainApp.status
    }
}

/// Click, then press a shortcut. Escape cancels recording.
private struct HotKeyRecorder: View {
    @ObservedObject var preferences: Preferences
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button(title) { monitor == nil ? start() : stop() }
            if preferences.hotKey != nil, monitor == nil {
                Button { preferences.hotKey = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(preferences.text("settings.hotkeyClear"))
            }
        }
        .onDisappear(perform: stop)
    }

    private var title: String {
        if monitor != nil { return preferences.text("settings.hotkeyRecording") }
        return preferences.hotKey?.title ?? preferences.text("settings.hotkeyNone")
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
            } else if let hotKey = HotKey(event: event) {
                preferences.hotKey = hotKey
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
