import AppKit
import Combine
import SwiftUI

/// The menu bar icon: a click switches the mode, a right click (or Control-click) opens the menu.
@MainActor
final class StatusItemController: NSObject {
    private let controller: SessionController
    private let preferences: Preferences
    private let item: NSStatusItem
    private var settingsWindow: NSWindow?
    private var subscriptions: Set<AnyCancellable> = []

    private let idleImage = StatusItemController.template("MenuIdle")
    private let activeImage = StatusItemController.template("MenuActive")

    init(controller: SessionController, preferences: Preferences) {
        self.controller = controller
        self.preferences = preferences
        Self.preferVisiblePosition()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = Self.autosaveName
        super.init()
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        // objectWillChange fires before the change, so read the new values on the next run loop pass.
        controller.objectWillChange.merge(with: preferences.objectWillChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.update() }
            .store(in: &subscriptions)
        update()
    }

    func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(controller: controller, preferences: preferences)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
            update()
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func update() {
        item.button?.image = controller.isActive ? activeImage : idleImage
        item.button?.toolTip = status
        item.button?.setAccessibilityLabel(preferences.text(controller.isActive ? "icon.active" : "icon.idle"))
        settingsWindow?.title = preferences.text("settings.title")
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            controller.toggle()
        }
    }

    private func showMenu() {
        controller.refresh()
        let menu = NSMenu()
        menu.autoenablesItems = false
        let toggle = add("menu.toggle", #selector(toggleMode), to: menu)
        toggle.state = controller.isActive ? .on : .off
        toggle.isEnabled = !controller.isBusy
        let info = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(.separator())
        add("menu.settings", #selector(settingsChosen), to: menu)
        add("menu.quit", #selector(quitChosen), to: menu)
        // A permanently attached menu would swallow left clicks, so attach it for one click only.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @discardableResult
    private func add(_ key: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let entry = NSMenuItem(title: preferences.text(key), action: action, keyEquivalent: "")
        entry.target = self
        menu.addItem(entry)
        return entry
    }

    @objc private func toggleMode() { controller.toggle() }
    @objc private func settingsChosen() { openSettings() }
    @objc private func quitChosen() { NSApp.terminate(nil) }

    private var status: String {
        if controller.isBusy { return preferences.text("status.busy") }
        if controller.isOn {
            guard let remaining = controller.remaining else { return preferences.text("status.on") }
            return preferences.text("status.onTimer", preferences.duration(remaining))
        }
        if controller.disabledExternally { return preferences.text("status.external") }
        if let reason = controller.lastStop {
            return preferences.text("status.stopped", preferences.text("stop.\(reason.rawValue)"))
        }
        return preferences.text("status.off")
    }

    private static let autosaveName = "Ajar"

    /// New icons appear leftmost, where the notch hides them on a crowded menu bar. Start near the right edge
    /// instead; once the user moves the icon, macOS stores their own position under the same key.
    private static func preferVisiblePosition() {
        let key = "NSStatusItem Preferred Position \(autosaveName)"
        if UserDefaults.standard.object(forKey: key) == nil { UserDefaults.standard.set(300, forKey: key) }
    }

    private static func template(_ name: String) -> NSImage {
        let image = Bundle.main.image(forResource: name) ?? NSImage()
        image.isTemplate = true
        return image
    }
}
