import XCTest
import IOKit.pwr_mgt
@testable import dirtymac

/// Keeping the screen on for a chosen length, with nothing locked.
@MainActor
final class ScreenStayTests: XCTestCase {
    private final class Rig {
        let wake = FakeDisplayWake()
        let clock = ManualScheduler()
        lazy var stay = ScreenStay(
            wake: wake,
            scheduler: clock,
            now: { [clock] in Date(timeIntervalSinceReferenceDate: clock.now) }
        )
    }

    // MARK: Start and end

    func testItHoldsTheScreenForTheLengthAndLetsGoAtTheEnd() {
        let rig = Rig()
        XCTAssertFalse(rig.stay.isActive)
        XCTAssertTrue(rig.stay.start(seconds: 900))
        XCTAssertTrue(rig.stay.isActive)
        XCTAssertTrue(rig.wake.isHeld)
        XCTAssertEqual(rig.stay.remaining, 900)
        XCTAssertEqual(rig.stay.endsAt, Date(timeIntervalSinceReferenceDate: rig.clock.now + 900))

        rig.clock.advance(by: 899)
        XCTAssertTrue(rig.stay.isActive, "one second to go")
        XCTAssertTrue(rig.wake.isHeld)
        XCTAssertEqual(rig.stay.remaining, 1)

        rig.clock.advance(by: 1)
        XCTAssertFalse(rig.stay.isActive)
        XCTAssertFalse(rig.wake.isHeld, "the screen may sleep again")
        XCTAssertEqual(rig.stay.remaining, 0)
        XCTAssertNil(rig.stay.endsAt)
        XCTAssertEqual(rig.clock.pendingCount, 0, "no timer is left running")
    }

    func testTheCountdownFollowsTheClock() {
        let rig = Rig()
        rig.stay.start(seconds: 1800)
        rig.clock.advance(by: 61)
        XCTAssertEqual(rig.stay.remaining, 1739)
        rig.clock.advance(by: 600)
        XCTAssertEqual(rig.stay.remaining, 1139)
    }

    func testEndingItByHandLetsGoAtOnce() {
        let rig = Rig()
        rig.stay.start(seconds: 3600)
        rig.clock.advance(by: 10)
        rig.stay.stop()
        XCTAssertFalse(rig.stay.isActive)
        XCTAssertFalse(rig.wake.isHeld)
        XCTAssertEqual(rig.wake.releaseCalls, 1)
        XCTAssertEqual(rig.clock.pendingCount, 0)
        rig.clock.advance(by: 4000)
        XCTAssertEqual(rig.wake.releaseCalls, 1, "the old deadline does nothing")
    }

    func testStoppingWhenOffDoesNothing() {
        let rig = Rig()
        rig.stay.stop()
        rig.stay.stop()
        XCTAssertEqual(rig.wake.releaseCalls, 0)
        rig.stay.start(seconds: 900)
        rig.stay.stop()
        rig.stay.stop()
        XCTAssertEqual(rig.wake.releaseCalls, 1)
    }

    func testAMacThatSleptThroughTheEndFindsTheTimeUp() {
        let rig = Rig()
        rig.stay.start(seconds: 900)
        rig.clock.jump(by: 5_000)   // asleep: no timer ran
        XCTAssertTrue(rig.stay.isActive, "nothing has noticed yet")
        rig.clock.advance(by: 1)    // the next tick, late
        XCTAssertFalse(rig.stay.isActive)
        XCTAssertFalse(rig.wake.isHeld)
    }

    // MARK: Starting again, and the limits

    func testStartingAgainReplacesTheLengthAndKeepsOneTimer() {
        let rig = Rig()
        rig.stay.start(seconds: 900)
        rig.clock.advance(by: 100)
        rig.stay.start(seconds: 7200)
        XCTAssertEqual(rig.stay.remaining, 7200)
        XCTAssertEqual(rig.clock.pendingCount, 1, "the first ticker is gone")
        rig.clock.advance(by: 900)
        XCTAssertTrue(rig.stay.isActive, "the first deadline no longer counts")
        rig.clock.advance(by: 6300)
        XCTAssertFalse(rig.stay.isActive)
        XCTAssertFalse(rig.wake.isHeld)
    }

    func testNoLengthStartsNothing() {
        let rig = Rig()
        XCTAssertFalse(rig.stay.start(seconds: 0))
        XCTAssertFalse(rig.stay.start(seconds: -60))
        XCTAssertFalse(rig.stay.isActive)
        XCTAssertEqual(rig.wake.holdCalls, 0)
        XCTAssertEqual(rig.clock.pendingCount, 0)
    }

    func testNeverLongerThanADay() {
        let rig = Rig()
        rig.stay.start(seconds: 10 * 24 * 3600)
        XCTAssertEqual(rig.stay.remaining, 24 * 3600)
        rig.clock.advance(by: 24 * 3600)
        XCTAssertFalse(rig.stay.isActive)
    }

    func testEveryOfferedLengthIsPositiveAndWithinTheLimit() {
        XCTAssertEqual(ScreenStay.durations, ScreenStay.durations.sorted())
        XCTAssertTrue(ScreenStay.durations.allSatisfy { $0 > 0 && $0 <= ScreenStay.maxSeconds })
        XCTAssertEqual(ScreenStay.durations.count, Set(ScreenStay.durations).count)
    }

    func testARefusalByMacOSIsAFailureAndLeavesNothingRunning() {
        let rig = Rig()
        rig.wake.refuses = true
        XCTAssertFalse(rig.stay.start(seconds: 900))
        XCTAssertFalse(rig.stay.isActive)
        XCTAssertEqual(rig.clock.pendingCount, 0)

        // A refusal while it already runs ends the old one too.
        let running = Rig()
        running.stay.start(seconds: 900)
        running.wake.refuses = true
        XCTAssertFalse(running.stay.start(seconds: 1800))
        XCTAssertFalse(running.stay.isActive)
        XCTAssertFalse(running.wake.isHeld)
    }

    // MARK: Alongside a lock

    func testALockAndTheStayDoNotEndEachOther() {
        let rig = Rig()
        let lock = BlockerRig()
        rig.stay.start(seconds: 3600)
        lock.blocker.start(LockConfiguration())
        XCTAssertTrue(lock.displayWake.isHeld)
        XCTAssertTrue(rig.wake.isHeld)

        lock.blocker.stop(reason: .clicked)
        XCTAssertFalse(lock.displayWake.isHeld)
        XCTAssertTrue(rig.wake.isHeld, "the lock ending leaves the stay alone")
        XCTAssertTrue(rig.stay.isActive)

        lock.blocker.start(LockConfiguration())
        rig.stay.stop()
        XCTAssertFalse(rig.wake.isHeld)
        XCTAssertTrue(lock.displayWake.isHeld, "and the stay ending leaves the lock alone")
        XCTAssertTrue(lock.blocker.isActive)
    }

    // MARK: The real assertion

    private func ownAssertions(named name: String) -> Int {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
              let byProcess = raw?.takeRetainedValue() as NSDictionary?
        else { return -1 }
        let mine = byProcess[NSNumber(value: getpid())] as? [[String: Any]] ?? []
        return mine.filter {
            $0[kIOPMAssertionTypeKey as String] as? String == kIOPMAssertPreventUserIdleDisplaySleep as String
                && $0[kIOPMAssertionNameKey as String] as? String == name
        }.count
    }

    func testTheRealStayTakesItsOwnAssertionAndGivesItBack() {
        let name = SystemDisplayWake.stayReason
        let lockName = SystemDisplayWake.lockReason
        let before = ownAssertions(named: name)
        let lockBefore = ownAssertions(named: lockName)
        XCTAssertGreaterThanOrEqual(before, 0, "the assertion list could be read")

        let scheduler = ManualScheduler()
        let stay = ScreenStay(
            scheduler: scheduler,
            now: { Date(timeIntervalSinceReferenceDate: scheduler.now) }
        )
        XCTAssertTrue(stay.start(seconds: 900))
        XCTAssertEqual(ownAssertions(named: name), before + 1, "macOS now keeps the display awake")
        XCTAssertEqual(ownAssertions(named: lockName), lockBefore, "under its own name, not the lock's")
        XCTAssertTrue(stay.start(seconds: 1800))
        XCTAssertEqual(ownAssertions(named: name), before + 1, "starting again takes no second one")

        scheduler.advance(by: 1800)
        XCTAssertFalse(stay.isActive)
        XCTAssertEqual(ownAssertions(named: name), before, "the time is up: the display may sleep again")
    }

    func testTheRealStayIsGivenBackWhenItIsEndedByHand() {
        let name = SystemDisplayWake.stayReason
        let before = ownAssertions(named: name)
        let stay = ScreenStay()
        stay.start(seconds: 900)
        XCTAssertEqual(ownAssertions(named: name), before + 1)
        stay.stop()
        XCTAssertEqual(ownAssertions(named: name), before)
    }

    func testTheRealStayIsGivenBackWhenTheObjectGoesAway() {
        let name = SystemDisplayWake.stayReason
        let before = ownAssertions(named: name)
        var stay: ScreenStay? = ScreenStay()
        stay?.start(seconds: 900)
        XCTAssertEqual(ownAssertions(named: name), before + 1)
        stay = nil
        XCTAssertEqual(ownAssertions(named: name), before, "a dropped holder cannot keep the display awake")
    }
}
