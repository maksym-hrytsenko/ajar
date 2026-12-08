import AjarCore
import Foundation

enum Language: String, CaseIterable {
    case system, uk, en, ru
}

/// User settings, stored in UserDefaults. Hours and percents use 0 for "off".
@MainActor
final class Preferences: ObservableObject {
    private let defaults = UserDefaults.standard
    private var strings = Bundle.main

    @Published var language: Language {
        didSet { save(language.rawValue, "language"); loadStrings() }
    }
    @Published var timerHours: Int {
        didSet { save(timerHours, "timerHours"); onTimerChange?() }
    }
    @Published var lowBatteryPercent: Int {
        didSet { save(lowBatteryPercent, "lowBatteryPercent") }
    }
    @Published var reminderHours: Int {
        didSet { save(reminderHours, "reminderHours"); onReminderChange?() }
    }
    @Published var hotKey: HotKey? {
        didSet { save(hotKey.map { [$0.keyCode, $0.modifiers] } ?? [], "hotKey"); onHotKeyChange?() }
    }
    @Published var hotKeyFailed = false

    var onTimerChange: (() -> Void)?
    var onReminderChange: (() -> Void)?
    var onHotKeyChange: (() -> Void)?

    init() {
        defaults.register(defaults: ["timerHours": 0, "lowBatteryPercent": 20, "reminderHours": 4])
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
        timerHours = defaults.integer(forKey: "timerHours")
        lowBatteryPercent = defaults.integer(forKey: "lowBatteryPercent")
        reminderHours = defaults.integer(forKey: "reminderHours")
        if let stored = defaults.array(forKey: "hotKey") as? [Int] {
            hotKey = stored.count == 2 ? HotKey(keyCode: stored[0], modifiers: stored[1]) : nil
        } else {
            hotKey = .standard
        }
        loadStrings()
    }

    var limits: SessionLimits {
        SessionLimits(
            timer: timerHours > 0 ? TimeInterval(timerHours) * 3600 : nil,
            lowBatteryPercent: lowBatteryPercent > 0 ? lowBatteryPercent : nil,
            reminderInterval: reminderHours > 0 ? TimeInterval(reminderHours) * 3600 : nil
        )
    }

    func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = strings.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }

    func duration(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = Locale(identifier: languageCode)
        formatter.calendar = calendar
        formatter.unitsStyle = .short
        formatter.allowedUnits = [.hour, .minute]
        formatter.zeroFormattingBehavior = .dropAll
        // Round up so that a running timer never shows zero.
        return formatter.string(from: max(60, (seconds / 60).rounded(.up) * 60)) ?? ""
    }

    private var languageCode: String {
        language == .system ? Bundle.main.preferredLocalizations.first ?? "en" : language.rawValue
    }

    private func loadStrings() {
        strings = Bundle.main.path(forResource: languageCode, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }

    private func save(_ value: Any, _ key: String) { defaults.set(value, forKey: key) }
}
