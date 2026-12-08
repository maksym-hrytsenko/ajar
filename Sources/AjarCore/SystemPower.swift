import Foundation
import IOKit
import IOKit.ps

/// Read-only access to the power state. None of this needs root.
public enum SystemPower {
    public static var sleepDisabled: Bool { rootDomainFlag("SleepDisabled") }
    public static var lidClosed: Bool { rootDomainFlag("AppleClamshellState") }
    /// False when macOS itself allows a closed lid: external display plus power adapter.
    public static var closedLidCausesSleep: Bool { rootDomainFlag("AppleClamshellCausesSleep") }

    public static var monotonicNow: TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
    }

    public static func snapshot() -> SystemSnapshot {
        let battery = battery()
        return SystemSnapshot(
            onBattery: battery.onBattery,
            batteryPercent: battery.percent,
            thermalCritical: ProcessInfo.processInfo.thermalState == .critical,
            sleepDisabled: sleepDisabled
        )
    }

    /// Runs pmset and returns an error description, or nil on success.
    public static func pmset(_ arguments: String...) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return error.localizedDescription }
        process.waitUntilExit()
        return process.terminationStatus == 0 ? nil : "pmset exited with status \(process.terminationStatus)"
    }

    private static func rootDomainFlag(_ key: String) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)
        return value?.takeRetainedValue() as? Bool ?? false
    }

    private static func battery() -> (onBattery: Bool, percent: Int?) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return (false, nil) }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = details[kIOPSMaxCapacityKey] as? Int, maximum > 0
            else { continue }
            return (details[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue, current * 100 / maximum)
        }
        return (false, nil)
    }
}
