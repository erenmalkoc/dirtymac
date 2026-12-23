import SwiftUI
import XCTest
@testable import dirtymac

/// Modifier keys macOS still takes for pressed after a lock.
@MainActor
final class StuckKeysTests: XCTestCase {
    private func locked() -> BlockerRig {
        let rig = BlockerRig()
        rig.blocker.start(LockConfiguration(mode: .basic))
        return rig
    }

    func testAStuckKeyIsReleasedOnceAndNothingIsShownWhenThatWorks() {
        let rig = locked()
        rig.modifierKeys.down = [.function]
        rig.blocker.stop(reason: .escHeld)
        XCTAssertEqual(rig.modifierKeys.released, [], "a held key gets a second to come up")
        rig.clock.advance(by: 1)
        XCTAssertEqual(rig.modifierKeys.released, [.function])
        rig.clock.advance(by: 5)
        XCTAssertEqual(rig.modifierKeys.released, [.function])
        XCTAssertTrue(rig.blocker.stuckKeys.isEmpty)
        XCTAssertEqual(rig.clock.pendingCount, 0)
    }

    func testAKeyThatStaysDownIsShownUntilItClears() {
        let rig = locked()
        rig.modifierKeys.obeys = false
        rig.modifierKeys.down = [.function, .shift]
        rig.blocker.stop(reason: .autoUnlock)
        rig.clock.advance(by: 1)
        XCTAssertTrue(rig.blocker.stuckKeys.isEmpty)
        rig.clock.advance(by: 1)
        XCTAssertEqual(rig.blocker.stuckKeys, [.function, .shift])
        rig.modifierKeys.down = [.function]
        rig.clock.advance(by: 1)
        XCTAssertEqual(rig.blocker.stuckKeys, [.function])
        XCTAssertEqual(rig.modifierKeys.released.count, 2, "macOS is told only once per key")
        rig.modifierKeys.down = []
        rig.clock.advance(by: 1)
        XCTAssertTrue(rig.blocker.stuckKeys.isEmpty)
        XCTAssertEqual(rig.clock.pendingCount, 0)
    }

    func testAKeyLetGoWithinTheSecondIsLeftAlone() {
        let rig = locked()
        rig.modifierKeys.down = [.command, .control]
        rig.blocker.stop(reason: .clicked)
        rig.modifierKeys.down = []
        rig.clock.advance(by: 3)
        XCTAssertEqual(rig.modifierKeys.released, [])
    }

    func testAKeyPressedAfterTheLockIsNeverTouched() {
        let rig = locked()
        rig.modifierKeys.down = [.function]
        rig.blocker.stop(reason: .escHeld)
        rig.modifierKeys.down = [.function, .command]
        rig.clock.advance(by: 1)
        XCTAssertEqual(rig.modifierKeys.released, [.function])

        let clean = locked()
        clean.blocker.stop(reason: .escHeld)
        XCTAssertEqual(clean.clock.pendingCount, 0, "nothing was down, nothing to follow")
    }

    func testANewLockEndsTheWatchAndAQuitStartsNone() {
        let rig = locked()
        rig.modifierKeys.obeys = false
        rig.modifierKeys.down = [.function]
        rig.blocker.stop(reason: .escHeld)
        rig.clock.advance(by: 2)
        XCTAssertFalse(rig.blocker.stuckKeys.isEmpty)
        rig.blocker.start(LockConfiguration(mode: .basic))
        XCTAssertTrue(rig.blocker.stuckKeys.isEmpty)
        rig.clock.advance(by: 3)
        XCTAssertTrue(rig.blocker.stuckKeys.isEmpty)
        XCTAssertEqual(rig.modifierKeys.released, [.function])
        rig.blocker.stop(reason: .quit)
        XCTAssertEqual(rig.clock.pendingCount, 0)
    }

    func testBothSidesOfAKeyAreNamedOnce() {
        XCTAssertEqual(ModifierKey.symbols(of: [.shift, .rightShift, .function]), "⇧ Fn")
    }

    func testThePanelNamesTheKey() throws {
        func panel(_ rig: BlockerRig) throws -> CGFloat {
            let defaults = try TestDefaults.make(self)
            let view = ViewHost.host(
                MainView(showingSettings: .constant(false), configuration: LockConfiguration(mode: .basic))
                    .defaultAppStorage(defaults)
                    .environmentObject(rig.blocker)
                    .environmentObject(UpdateChecker(defaults: defaults, currentVersion: "1.5.3"))
                    .environment(\.locale, Locale(identifier: "tr"))
            )
            ViewHost.snapshot(view, named: rig.blocker.stuckKeys.isEmpty ? "stuck-none" : "stuck-fn")
            return view.frame.height
        }
        let clean = locked()
        clean.blocker.stop(reason: .escHeld)
        let stuck = locked()
        stuck.modifierKeys.obeys = false
        stuck.modifierKeys.down = [.function]
        stuck.blocker.stop(reason: .escHeld)
        stuck.clock.advance(by: 2)
        XCTAssertGreaterThan(try panel(stuck), try panel(clean) + 10)
    }
}
