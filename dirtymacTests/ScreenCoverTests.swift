import XCTest
import SwiftUI
import AppKit
@testable import dirtymac

/// The plain colour over every screen while the keyboard is locked.
@MainActor
final class ScreenCoverTests: XCTestCase {
    private func locked(_ cover: LockScreenCover, mode: LockMode = .basic) -> LockConfiguration {
        LockConfiguration(mode: mode, screenCover: cover)
    }

    // MARK: The choice

    func testItIsOffByDefaultSoEveryOldLockWorksAsBefore() throws {
        XCTAssertEqual(LockConfiguration().screenCover, .off)
        XCTAssertEqual(LockConfiguration.load(from: try TestDefaults.make(self)).screenCover, .off)
        XCTAssertNil(LockScreenCover.off.color)
    }

    func testTheChoiceLoadsFromStorageAndAJunkValueMeansOff() throws {
        let defaults = try TestDefaults.make(self)
        for cover in LockScreenCover.allCases {
            defaults.set(cover.rawValue, forKey: LockConfiguration.Key.screenCover)
            XCTAssertEqual(LockConfiguration.load(from: defaults).screenCover, cover)
        }
        defaults.set("rainbow", forKey: LockConfiguration.Key.screenCover)
        XCTAssertEqual(LockConfiguration.load(from: defaults).screenCover, .off)
        defaults.set(42, forKey: LockConfiguration.Key.screenCover)
        XCTAssertEqual(LockConfiguration.load(from: defaults).screenCover, .off)
    }

    func testBothModesKeepTheChoice() {
        XCTAssertEqual(locked(.white, mode: .basic).effective.screenCover, .white, "the Basic preset leaves it alone")
        XCTAssertEqual(locked(.black, mode: .advanced).effective.screenCover, .black)
        let frozen = LockConfiguration(mode: .advanced, blockMouseAndTrackpad: true, autoUnlockSeconds: 60, screenCover: .white)
        XCTAssertEqual(frozen.effective.screenCover, .white)
    }

    func testTheColoursAreWhiteAndBlack() {
        XCTAssertEqual(LockScreenCover.white.color, .white)
        XCTAssertEqual(LockScreenCover.black.color, .black)
        XCTAssertEqual(LockScreenCover.allCases.count, 3)
    }

    // MARK: The lock uses it

    func testTheCoverGoesUpWithTheLockAndComesDownWithIt() {
        for choice in [LockScreenCover.white, .black] {
            let rig = BlockerRig()
            rig.blocker.start(locked(choice))
            XCTAssertEqual(rig.cover.shown, choice)
            XCTAssertEqual(rig.cover.showCalls, 1)
            rig.blocker.stop(reason: .clicked)
            XCTAssertFalse(rig.cover.isShown)
            XCTAssertEqual(rig.cover.hideCalls, 1)
        }
    }

    func testOffLeavesTheScreensAlone() {
        let rig = BlockerRig()
        rig.blocker.start(locked(.off))
        XCTAssertTrue(rig.blocker.isActive)
        XCTAssertEqual(rig.cover.showCalls, 0)
    }

    func testEveryWayTheLockEndsTakesTheCoverDown() {
        let reasons: [UnlockReason] = [
            .clicked, .escHeld, .autoUnlock, .quit, .systemSleep, .screenLocked,
            .userSwitched, .systemSettings, .permissionRevoked, .secureInput,
        ]
        for reason in reasons {
            let rig = BlockerRig()
            rig.blocker.start(locked(.white))
            rig.blocker.stop(reason: reason)
            XCTAssertFalse(rig.cover.isShown, "\(reason)")
        }
    }

    func testHoldEscAndTheTimerTakeItDownThroughTheirRealPaths() {
        let held = BlockerRig()
        held.blocker.start(locked(.black))
        held.tap.send(.escDown)
        held.clock.advance(by: 3.2)
        held.tap.send(.escUp)
        held.clock.advance(by: 0)
        XCTAssertFalse(held.blocker.isActive)
        XCTAssertFalse(held.cover.isShown, "hold Esc")

        let auto = BlockerRig()
        auto.blocker.start(LockConfiguration(mode: .advanced, autoUnlockSeconds: 30, screenCover: .white))
        XCTAssertTrue(auto.cover.isShown)
        auto.clock.advance(by: 31)
        XCTAssertFalse(auto.blocker.isActive)
        XCTAssertFalse(auto.cover.isShown, "the timer")
    }

    func testARefusedLockNeverCoversTheScreen() {
        let noPermission = BlockerRig()
        noPermission.permission.trusted = false
        noPermission.blocker.start(locked(.white))
        XCTAssertEqual(noPermission.cover.showCalls, 0, "no permission")

        let tapRefused = BlockerRig()
        tapRefused.tap.refuses = true
        tapRefused.blocker.start(locked(.white))
        XCTAssertEqual(tapRefused.cover.showCalls, 0, "macOS refused the tap")

        let secure = BlockerRig()
        secure.secureInput.enabled = true
        secure.blocker.start(LockConfiguration(mode: .advanced, blockMouseAndTrackpad: true, autoUnlockSeconds: 120, screenCover: .white))
        XCTAssertEqual(secure.cover.showCalls, 0, "full lockdown refused for secure input")
    }

    func testAFullLockdownIsCoveredToo() {
        let rig = BlockerRig()
        rig.blocker.start(LockConfiguration(mode: .advanced, blockMouseAndTrackpad: true, autoUnlockSeconds: 120, screenCover: .black))
        XCTAssertEqual(rig.cover.shown, .black)
    }

    func testStartingTwiceCoversOnce() {
        let rig = BlockerRig()
        rig.blocker.start(locked(.white))
        rig.blocker.start(locked(.white))
        XCTAssertEqual(rig.cover.showCalls, 1)
    }

    func testTheDelayedStartCoversOnlyWhenTheLockStarts() {
        let rig = BlockerRig()
        rig.blocker.beginLock(LockConfiguration(startDelaySeconds: 5, screenCover: .white))
        XCTAssertEqual(rig.cover.showCalls, 0, "still counting down: the screen is still yours")
        rig.clock.advance(by: 5)
        XCTAssertTrue(rig.blocker.isActive)
        XCTAssertEqual(rig.cover.shown, .white)
        rig.blocker.stop(reason: .clicked)
        XCTAssertFalse(rig.cover.isShown)
    }

    func testACancelledWaitNeverCovers() {
        let rig = BlockerRig()
        rig.blocker.beginLock(LockConfiguration(startDelaySeconds: 5, screenCover: .white))
        rig.blocker.cancelPendingLock()
        rig.clock.advance(by: 10)
        XCTAssertEqual(rig.cover.showCalls, 0)
    }

    // MARK: The real windows

    private func skipWithoutAScreen() throws {
        try XCTSkipIf(NSScreen.screens.isEmpty, "no screen to cover")
    }

    func testShowCoversEveryScreenWithTheColourAndHideRemovesIt() throws {
        try skipWithoutAScreen()
        let cover = ScreenCover()
        defer { cover.hide() }
        XCTAssertTrue(cover.windows.isEmpty)
        cover.show(.white)
        XCTAssertEqual(cover.windows.count, NSScreen.screens.count)
        for (window, screen) in zip(cover.windows, NSScreen.screens) {
            XCTAssertEqual(window.backgroundColor, .white)
            XCTAssertTrue(window.isOpaque, "a see-through cover would show the desktop")
            XCTAssertEqual(window.level, ShieldGeometry.level)
            XCTAssertFalse(window.canBecomeKey)
            XCTAssertFalse(window.canBecomeMain)
            XCTAssertFalse(window.ignoresMouseEvents)
            XCTAssertTrue(window.contentView is ShieldView)
            XCTAssertEqual(window.frame.origin, screen.frame.origin)
            XCTAssertEqual(window.frame.width, screen.frame.width)
            XCTAssertLessThan(window.frame.height, screen.frame.height, "the menu bar stays out")
        }
        cover.hide()
        XCTAssertTrue(cover.windows.isEmpty)
        XCTAssertEqual(cover.shown, .off)
    }

    func testBlackIsBlack() throws {
        try skipWithoutAScreen()
        let cover = ScreenCover()
        defer { cover.hide() }
        cover.show(.black)
        XCTAssertTrue(cover.windows.allSatisfy { $0.backgroundColor == .black })
    }

    /// The window server learns of a window a run-loop turn after it was
    /// shown or closed, so the list is polled until `condition` holds.
    private func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 3) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return true
    }

    /// Windows of this process on screen at the cover's level, as the window server lists them.
    /// Matched by owner and level, not by window number: the system hands a number out again
    /// once its window is gone, which made a check by number fail in a full run.
    private func ownCoverWindowsOnScreen() -> [[String: Any]] {
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return info.filter {
            ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == ProcessInfo.processInfo.processIdentifier
                && ($0[kCGWindowLayer as String] as? NSNumber)?.intValue == ShieldGeometry.level.rawValue
        }
    }

    func testTheWindowsReallyAreOnScreenAndGoAgain() throws {
        try skipWithoutAScreen()
        let cover = ScreenCover()
        defer { cover.hide() }
        XCTAssertTrue(waitUntil { ownCoverWindowsOnScreen().isEmpty }, "nothing of ours covers a screen to begin with")
        cover.show(.white)
        XCTAssertEqual(cover.windows.count, NSScreen.screens.count)
        XCTAssertTrue(cover.windows.allSatisfy(\.isVisible))
        XCTAssertTrue(
            waitUntil { ownCoverWindowsOnScreen().count == NSScreen.screens.count },
            "the window server lists one cover per screen, found \(ownCoverWindowsOnScreen().count)"
        )
        for window in ownCoverWindowsOnScreen() {
            XCTAssertEqual((window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue, 1, "fully opaque")
        }
        cover.hide()
        XCTAssertTrue(
            waitUntil { ownCoverWindowsOnScreen().isEmpty },
            "none once it is hidden, but \(ownCoverWindowsOnScreen().count) are left"
        )
    }

    func testAskingForOffTakesAnyCoverAway() throws {
        try skipWithoutAScreen()
        let cover = ScreenCover()
        defer { cover.hide() }
        cover.show(.white)
        cover.show(.off)
        XCTAssertTrue(cover.windows.isEmpty)
    }

    func testChangingTheColourStartsOverInsteadOfStacking() throws {
        try skipWithoutAScreen()
        let cover = ScreenCover()
        defer { cover.hide() }
        cover.show(.white)
        cover.show(.black)
        XCTAssertEqual(cover.windows.count, NSScreen.screens.count)
        XCTAssertTrue(cover.windows.allSatisfy { $0.backgroundColor == .black })
    }

    func testHidingWhenNothingIsShownIsHarmless() {
        let cover = ScreenCover()
        cover.hide()
        cover.hide()
        XCTAssertTrue(cover.windows.isEmpty)
    }

    func testTheCoverFollowsAChangeOfScreens() throws {
        try skipWithoutAScreen()
        let cover = ScreenCover()
        defer { cover.hide() }
        cover.show(.white)
        let before = cover.windows
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(cover.windows.count, NSScreen.screens.count)
        XCTAssertFalse(zip(before, cover.windows).contains { $0 === $1 }, "rebuilt for the new screens")
        XCTAssertTrue(cover.windows.allSatisfy { $0.backgroundColor == .white })
    }

    // MARK: Settings

    private func settings(language: String, cover: LockScreenCover = .off) throws -> NSHostingView<some View> {
        let defaults = try TestDefaults.make(self)
        defaults.set(LockMode.advanced.rawValue, forKey: LockConfiguration.Key.mode)
        defaults.set(cover.rawValue, forKey: LockConfiguration.Key.screenCover)
        let rig = BlockerRig()
        return ViewHost.host(
            SettingsView(isPresented: .constant(true), maxContentHeight: 10_000)
                .defaultAppStorage(defaults)
                .environmentObject(rig.blocker)
                .environmentObject(UpdateChecker(defaults: defaults, currentVersion: "1.5.0"))
                .environment(\.locale, Locale(identifier: language))
        )
    }

    func testSettingsOfferTheChoiceInEveryLanguage() throws {
        let languages = LanguagePreference.allCases.filter { $0 != .system }.map(\.rawValue)
        var heights: [String: CGFloat] = [:]
        for language in languages {
            let view = try settings(language: language, cover: .white)
            heights[language] = view.frame.height
            ViewHost.snapshot(view, named: "cover-settings-\(language)")
            XCTAssertGreaterThan(view.frame.height, 300, language)
        }
        XCTAssertEqual(heights.count, languages.count)
    }

    func testTheLabelsAreTranslatedAndNeverTheRawKey() throws {
        for language in LanguagePreference.allCases.filter({ $0 != .system && $0 != .en }) {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in ["Screen while locked", "Unchanged", "White", "Black"] {
                let shown = bundle.localizedString(forKey: key, value: "<missing>", table: "Localizable")
                XCTAssertNotEqual(shown, "<missing>", "\(language.rawValue): \(key)")
                XCTAssertNotEqual(shown, key, "\(language.rawValue): \(key) is still English")
            }
        }
    }

    func testAClickOnTheCoverIsNoClickOnDirtymac() {
        // Same level as the pointer shield, so the guard blocks a click on it.
        let layer = Int(ShieldGeometry.level.rawValue)
        XCTAssertFalse(OwnWindowHitTest.isOwn((owner: 10, layer: layer), pid: 10, shieldLayer: layer))
    }
}
