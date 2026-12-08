import AjarCore
import Foundation
import os
import Security

/// Root daemon that owns the SleepDisabled setting. Every failure path ends with normal sleep restored.
final class Helper: NSObject, NSXPCListenerDelegate {
    private let queue = DispatchQueue(label: HelperInfo.label)
    private let listener = NSXPCListener(machServiceName: HelperInfo.label)
    private let log = Logger(subsystem: HelperInfo.label, category: "helper")
    private var leases = LeaseRegistry<ObjectIdentifier>(timeToLive: HelperInfo.leaseTimeToLive)
    private var watchdog: DispatchSourceTimer?
    private var terminationSignal: DispatchSourceSignal?
    private var needsRestore = false
    /// powerd may re-apply a stored setting after this daemon starts at boot, so keep correcting it for a while.
    private let startupGraceEnd = SystemPower.monotonicNow + 120

    func run() -> Never {
        queue.sync { restoreNormalSleep() }

        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: queue)
        source.setEventHandler { [self] in
            if leases.isActive || needsRestore { restoreNormalSleep() }
            exit(0)
        }
        source.resume()
        terminationSignal = source

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 10, repeating: 10, leeway: .seconds(2))
        timer.setEventHandler { [self] in checkLeases() }
        timer.resume()
        watchdog = timer

        listener.delegate = self
        listener.resume()
        dispatchMain()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard let requirement = clientRequirement() else {
            log.error("No valid client requirement, rejecting connection")
            return false
        }
        connection.setCodeSigningRequirement(requirement)
        let client = ObjectIdentifier(connection)
        connection.exportedInterface = NSXPCInterface(with: AjarHelperProtocol.self)
        connection.exportedObject = Session(helper: self, client: client)
        // The handler keeps the connection alive until it fires, so its identifier cannot be reused earlier.
        connection.invalidationHandler = { [self] in
            queue.async { [self] in
                _ = connection
                release(client)
                connection.invalidationHandler = nil
            }
        }
        connection.resume()
        return true
    }

    func setActive(_ active: Bool, client: ObjectIdentifier, reply: @escaping (String?) -> Void) {
        queue.async { [self] in
            guard active else {
                release(client, force: true)
                return reply(needsRestore ? "Could not restore normal sleep" : nil)
            }
            leases.acquire(client, now: SystemPower.monotonicNow)
            let error = apply(disabled: true)
            if error != nil { release(client) }
            reply(error)
        }
    }

    func renew(client: ObjectIdentifier, reply: @escaping (Bool) -> Void) {
        queue.async { [self] in reply(leases.renew(client, now: SystemPower.monotonicNow)) }
    }

    // MARK: - Queue-confined state changes

    private func release(_ client: ObjectIdentifier, force: Bool = false) {
        let wasActive = leases.isActive
        leases.release(client)
        if !leases.isActive, wasActive || force { endSession() }
    }

    private func checkLeases() {
        let wasActive = leases.isActive
        leases.removeExpired(now: SystemPower.monotonicNow)
        guard !leases.isActive else { return }
        if wasActive {
            log.notice("Client stopped responding")
            endSession()
        } else if needsRestore || (SystemPower.monotonicNow < startupGraceEnd && SystemPower.sleepDisabled) {
            restoreNormalSleep()
        }
    }

    /// The kernel does not re-evaluate a lid that is already closed, so the Mac has to be put to sleep explicitly.
    private func endSession() {
        restoreNormalSleep()
        queue.asyncAfter(deadline: .now() + 3) { [self] in
            guard !leases.isActive, !SystemPower.sleepDisabled,
                  SystemPower.lidClosed, SystemPower.closedLidCausesSleep else { return }
            log.notice("Lid is closed, going to sleep")
            _ = SystemPower.pmset("sleepnow")
        }
    }

    private func restoreNormalSleep() { needsRestore = apply(disabled: false) != nil }

    private func apply(disabled: Bool) -> String? {
        if let error = SystemPower.pmset("-a", "disablesleep", disabled ? "1" : "0") {
            log.error("\(error, privacy: .public)")
            return error
        }
        // powerd applies the setting asynchronously.
        for _ in 0..<30 {
            if SystemPower.sleepDisabled == disabled {
                log.notice("SleepDisabled = \(disabled)")
                return nil
            }
            usleep(100_000)
        }
        log.error("SleepDisabled did not change to \(disabled)")
        return "SleepDisabled did not change"
    }

    private func clientRequirement() -> String? {
        guard let text = try? String(contentsOfFile: HelperInfo.requirementPath, encoding: .utf8) else { return nil }
        let requirement = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var parsed: SecRequirement?
        guard !requirement.isEmpty,
              SecRequirementCreateWithString(requirement as CFString, [], &parsed) == errSecSuccess else { return nil }
        return requirement
    }
}

/// Per-connection object, so a client can only touch its own lease.
final class Session: NSObject, AjarHelperProtocol {
    private let helper: Helper
    private let client: ObjectIdentifier

    init(helper: Helper, client: ObjectIdentifier) {
        self.helper = helper
        self.client = client
    }

    func version(reply: @escaping (Int) -> Void) { reply(HelperInfo.version) }
    func setActive(_ active: Bool, reply: @escaping (String?) -> Void) {
        helper.setActive(active, client: client, reply: reply)
    }
    func renew(reply: @escaping (Bool) -> Void) { helper.renew(client: client, reply: reply) }
}

guard getuid() == 0 else {
    FileHandle.standardError.write(Data("AjarHelper must be started by launchd as root\n".utf8))
    exit(1)
}
Helper().run()
