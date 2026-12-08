import Foundation

/// User-configurable limits of a "stay awake" session.
public struct SessionLimits: Equatable, Sendable {
    /// The kernel skips its own low-battery sleep while sleep is disabled, so this floor cannot be turned off.
    public static let hardBatteryFloor = 5

    public var timer: TimeInterval?
    public var lowBatteryPercent: Int?
    public var reminderInterval: TimeInterval?

    public init(timer: TimeInterval? = nil, lowBatteryPercent: Int? = nil, reminderInterval: TimeInterval? = nil) {
        self.timer = timer
        self.lowBatteryPercent = lowBatteryPercent
        self.reminderInterval = reminderInterval
    }

    public var batteryFloor: Int { max(lowBatteryPercent ?? 0, Self.hardBatteryFloor) }
}

/// What the app knows about the machine at one moment.
public struct SystemSnapshot: Equatable, Sendable {
    public var onBattery: Bool
    public var batteryPercent: Int?
    public var thermalCritical: Bool
    public var sleepDisabled: Bool

    public init(onBattery: Bool, batteryPercent: Int?, thermalCritical: Bool, sleepDisabled: Bool) {
        self.onBattery = onBattery
        self.batteryPercent = batteryPercent
        self.thermalCritical = thermalCritical
        self.sleepDisabled = sleepDisabled
    }
}

public enum StopReason: String, CaseIterable, Sendable {
    case timer, lowBattery, overheating, externalChange, helperLost
}

/// Pure state machine of a session. Time is a monotonic number of seconds supplied by the caller.
public struct SessionEngine: Sendable {
    public enum Action: Equatable, Sendable {
        case none
        case remind(elapsed: TimeInterval)
        case stop(StopReason)
    }

    public private(set) var startedAt: TimeInterval?
    private var timerStartedAt: TimeInterval = 0
    private var reminderBase: TimeInterval = 0

    public init() {}

    public var isOn: Bool { startedAt != nil }

    /// A reason that forbids running a session right now, whatever its age.
    public static func blocker(_ snapshot: SystemSnapshot, limits: SessionLimits) -> StopReason? {
        if snapshot.thermalCritical { return .overheating }
        if snapshot.onBattery, let percent = snapshot.batteryPercent, percent <= limits.batteryFloor {
            return .lowBattery
        }
        return nil
    }

    public mutating func start(now: TimeInterval) {
        startedAt = now
        timerStartedAt = now
        reminderBase = now
    }

    public mutating func stop() { startedAt = nil }

    /// Counts a newly chosen timer from the moment it was chosen, not from the start of the session.
    public mutating func restartTimer(now: TimeInterval) { timerStartedAt = now }

    /// Same for the reminder interval.
    public mutating func restartReminder(now: TimeInterval) { reminderBase = now }

    public func remaining(now: TimeInterval, limits: SessionLimits) -> TimeInterval? {
        guard isOn, let timer = limits.timer else { return nil }
        return max(0, timerStartedAt + timer - now)
    }

    public mutating func tick(now: TimeInterval, snapshot: SystemSnapshot, limits: SessionLimits) -> Action {
        guard let startedAt else { return .none }
        if let reason = stopReason(now: now, snapshot: snapshot, limits: limits) {
            stop()
            return .stop(reason)
        }
        if let interval = limits.reminderInterval, interval > 0, now - reminderBase >= interval {
            reminderBase = now
            return .remind(elapsed: now - startedAt)
        }
        return .none
    }

    private func stopReason(now: TimeInterval, snapshot: SystemSnapshot, limits: SessionLimits) -> StopReason? {
        if !snapshot.sleepDisabled { return .externalChange }
        if let blocker = Self.blocker(snapshot, limits: limits) { return blocker }
        if remaining(now: now, limits: limits) == 0 { return .timer }
        return nil
    }
}
