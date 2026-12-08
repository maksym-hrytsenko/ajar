import AjarCore
import Testing

private func snapshot(
    onBattery: Bool = false, percent: Int? = 80, hot: Bool = false, sleepDisabled: Bool = true
) -> SystemSnapshot {
    SystemSnapshot(onBattery: onBattery, batteryPercent: percent, thermalCritical: hot, sleepDisabled: sleepDisabled)
}

private func running(from start: Double = 0) -> SessionEngine {
    var engine = SessionEngine()
    engine.start(now: start)
    return engine
}

@Suite struct SessionEngineTests {
    @Test func startsOffAndIgnoresTicks() {
        var engine = SessionEngine()
        #expect(!engine.isOn)
        #expect(engine.tick(now: 10, snapshot: snapshot(sleepDisabled: false), limits: .init(timer: 1)) == .none)
    }

    @Test func runsForeverWithoutLimits() {
        var engine = running()
        #expect(engine.tick(now: 1_000_000, snapshot: snapshot(), limits: .init()) == .none)
        #expect(engine.isOn)
    }

    @Test func timerStopsSession() {
        var engine = running(from: 100)
        let limits = SessionLimits(timer: 60)
        #expect(engine.tick(now: 159, snapshot: snapshot(), limits: limits) == .none)
        #expect(engine.remaining(now: 159, limits: limits) == 1)
        #expect(engine.tick(now: 160, snapshot: snapshot(), limits: limits) == .stop(.timer))
        #expect(!engine.isOn)
        #expect(engine.remaining(now: 160, limits: limits) == nil)
    }

    @Test func newTimerCountsFromItsSelection() {
        var engine = running()
        engine.restartTimer(now: 500)
        #expect(engine.tick(now: 550, snapshot: snapshot(), limits: .init(timer: 60)) == .none)
        #expect(engine.tick(now: 560, snapshot: snapshot(), limits: .init(timer: 60)) == .stop(.timer))
    }

    @Test func lowBatteryStopsOnlyOnBatteryPower() {
        let limits = SessionLimits(lowBatteryPercent: 20)
        var engine = running()
        #expect(engine.tick(now: 1, snapshot: snapshot(percent: 10), limits: limits) == .none)
        #expect(engine.tick(now: 2, snapshot: snapshot(onBattery: true, percent: 21), limits: limits) == .none)
        #expect(engine.tick(now: 3, snapshot: snapshot(onBattery: true, percent: 20), limits: limits) == .stop(.lowBattery))
    }

    @Test func hardBatteryFloorCannotBeDisabled() {
        var engine = running()
        #expect(engine.tick(now: 1, snapshot: snapshot(onBattery: true, percent: 6), limits: .init()) == .none)
        #expect(engine.tick(now: 2, snapshot: snapshot(onBattery: true, percent: 5), limits: .init()) == .stop(.lowBattery))
    }

    @Test func overheatingStopsAndBlocks() {
        var engine = running()
        #expect(engine.tick(now: 1, snapshot: snapshot(hot: true), limits: .init()) == .stop(.overheating))
        #expect(SessionEngine.blocker(snapshot(hot: true), limits: .init()) == .overheating)
        #expect(SessionEngine.blocker(snapshot(sleepDisabled: false), limits: .init()) == nil)
    }

    @Test func externalResetEndsSession() {
        var engine = running()
        #expect(engine.tick(now: 1, snapshot: snapshot(sleepDisabled: false), limits: .init()) == .stop(.externalChange))
    }

    @Test func reminderRepeatsOncePerInterval() {
        var engine = running()
        let limits = SessionLimits(reminderInterval: 100)
        #expect(engine.tick(now: 99, snapshot: snapshot(), limits: limits) == .none)
        #expect(engine.tick(now: 100, snapshot: snapshot(), limits: limits) == .remind(elapsed: 100))
        #expect(engine.tick(now: 110, snapshot: snapshot(), limits: limits) == .none)
        #expect(engine.tick(now: 200, snapshot: snapshot(), limits: limits) == .remind(elapsed: 200))
    }

    @Test func restartForgetsPreviousSession() {
        var engine = running()
        engine.stop()
        engine.start(now: 1000)
        #expect(engine.tick(now: 1010, snapshot: snapshot(), limits: .init(timer: 60, reminderInterval: 60)) == .none)
    }
}

@Suite struct LeaseRegistryTests {
    @Test func leaseExpiresWithoutRenewal() {
        var leases = LeaseRegistry<String>(timeToLive: 60)
        leases.acquire("a", now: 0)
        #expect(leases.renew("a", now: 50) == true)
        leases.removeExpired(now: 109)
        #expect(leases.isActive)
        #expect(leases.renew("a", now: 110) == false)
        leases.removeExpired(now: 110)
        #expect(!leases.isActive)
    }

    @Test func staysActiveUntilLastClientLeaves() {
        var leases = LeaseRegistry<String>(timeToLive: 60)
        leases.acquire("a", now: 0)
        leases.acquire("b", now: 0)
        leases.release("a")
        #expect(leases.isActive)
        leases.release("b")
        #expect(!leases.isActive)
        #expect(leases.renew("b", now: 1) == false)
    }
}
