import AjarCore
import AppKit

/// Connects the pure session engine to the helper, notifications and the UI.
@MainActor
final class SessionController: ObservableObject {
    @Published private(set) var isOn = false
    @Published private(set) var isBusy = false
    @Published private(set) var remaining: TimeInterval?
    /// Sleep is disabled, but not by this session: another user, tool or a manual pmset call.
    @Published private(set) var disabledExternally = false
    /// Why the last session ended by itself.
    @Published private(set) var lastStop: StopReason?

    /// What the icon shows: the real state of the Mac, whoever set it.
    var isActive: Bool { isOn || disabledExternally }

    private let preferences: Preferences
    private let helper = HelperClient()
    private var engine = SessionEngine()
    private var activity: NSObjectProtocol?
    private var lidWasClosed = false

    init(preferences: Preferences) {
        self.preferences = preferences
        helper.onLost = { [weak self] in self?.helperLost() }
        preferences.onTimerChange = { [weak self] in
            self?.engine.restartTimer(now: SystemPower.monotonicNow)
            self?.refresh()
        }
        preferences.onReminderChange = { [weak self] in
            self?.engine.restartReminder(now: SystemPower.monotonicNow)
        }
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    func toggle() {
        guard !isBusy else { return }
        refresh()
        Task { isActive ? await turnOff() : await turnOn() }
    }

    func removeHelper() {
        guard !isBusy else { return }
        do {
            try helper.uninstall(prompt: preferences.text("helper.removePrompt"))
            finish()
            lastStop = nil
        } catch {
            report(error)
        }
        refresh()
    }

    func refresh() {
        remaining = engine.remaining(now: SystemPower.monotonicNow, limits: preferences.limits)
        disabledExternally = !isOn && !isBusy && SystemPower.sleepDisabled
    }

    private func turnOn() async {
        guard !isBusy else { return }
        lastStop = nil
        if let reason = SessionEngine.blocker(SystemPower.snapshot(), limits: preferences.limits) {
            showAlert("alert.blocked", preferences.text("stop.\(reason.rawValue)"))
            return
        }
        isBusy = true
        defer { isBusy = false; refresh() }
        do {
            try await helper.ensureInstalled(prompt: preferences.text("helper.installPrompt"))
            try await helper.setActive(true)
            engine.start(now: SystemPower.monotonicNow)
            isOn = true
            lidWasClosed = false
            // Keeps App Nap from delaying the safety checks while the lid is closed.
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Safety checks of an active session")
            Notifier.shared.requestPermission()
        } catch {
            report(error)
        }
    }

    private func turnOff() async {
        guard !isBusy else { return }
        lastStop = nil
        isBusy = true
        defer { isBusy = false; refresh() }
        do {
            try await helper.ensureInstalled(prompt: preferences.text("helper.installPrompt"))
            try await helper.setActive(false)
            finish()
        } catch {
            report(error)
            // Without a lease renewal the helper restores normal sleep by itself.
            finish()
        }
    }

    private func tick() {
        guard isOn, !isBusy else { return refresh() }
        switch engine.tick(now: SystemPower.monotonicNow, snapshot: SystemPower.snapshot(), limits: preferences.limits) {
        case .none:
            break
        case .remind(let elapsed):
            Notifier.shared.post(
                preferences.text("notify.longTitle"), preferences.text("notify.longBody", preferences.duration(elapsed)))
        case .stop(let reason):
            return autoStop(reason)
        }
        turnOffDisplayUnderClosedLid()
        refresh()
        Task {
            if await !helper.renew(), isOn, !isBusy { autoStop(.helperLost) }
        }
    }

    private func autoStop(_ reason: StopReason) {
        // Posted first: with a closed lid the Mac goes to sleep seconds after the session ends.
        Notifier.shared.post(preferences.text("notify.stopped"), preferences.text("stop.\(reason.rawValue)"))
        finish()
        Task {
            isBusy = true
            try? await helper.setActive(false)
            isBusy = false
            lastStop = reason
            refresh()
        }
    }

    private func helperLost() {
        guard isOn else { return }
        autoStop(.helperLost)
    }

    private func finish() {
        engine.stop()
        isOn = false
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func report(_ error: Error) {
        switch error {
        case HelperError.cancelled: break
        case HelperError.failed(let text): showAlert("alert.failed", text)
        default: showAlert("alert.failed", error.localizedDescription)
        }
    }

    /// Deferred so that the modal alert does not hold up the state change that led to it.
    private func showAlert(_ titleKey: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = preferences.text(titleKey)
        alert.informativeText = text
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    /// With sleep disabled the built-in panel may stay lit under the lid, wasting power and heating the Mac.
    private func turnOffDisplayUnderClosedLid() {
        let closed = SystemPower.lidClosed
        defer { lidWasClosed = closed }
        guard closed, !lidWasClosed, !Self.hasExternalDisplay else { return }
        _ = SystemPower.pmset("displaysleepnow")
    }

    private static var hasExternalDisplay: Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(16, &displays, &count)
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }
}
