import AppKit

@main
enum Main {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            SelfTest.run()
        }
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private let hotKeyCenter = HotKeyCenter()
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = SessionController(preferences: preferences)
        statusItem = StatusItemController(controller: controller, preferences: preferences)
        hotKeyCenter.action = { controller.toggle() }
        preferences.onHotKeyChange = { [weak self] in self?.registerHotKey() }
        registerHotKey()
        Notifier.shared.activate()
    }

    /// Opening the app again shows the settings: the way in when the notch hides the menu bar icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        statusItem?.openSettings()
        return false
    }

    private func registerHotKey() {
        preferences.hotKeyFailed = !hotKeyCenter.register(preferences.hotKey)
    }
}
