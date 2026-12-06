import XCTest
import SwiftUI
import AppKit
@testable import dirtymac

/// The panel row that keeps the screen on, as drawn.
@MainActor
final class ScreenStayUITests: XCTestCase {
    private let languages = LanguagePreference.allCases.filter { $0 != .system }.map(\.rawValue)

    private struct Panel {
        let view: NSView
        let rig: BlockerRig
        let stay: ScreenStay
    }

    /// The main panel with its own blocker and its own stay, both on fakes.
    private func panel(
        stayingFor seconds: Int? = nil, locked: Bool = false, language: String = "en", dark: Bool = false
    ) throws -> Panel {
        let defaults = try TestDefaults.make(self)
        let rig = BlockerRig()
        let stay = ScreenStay(wake: FakeDisplayWake(), scheduler: ManualScheduler())
        if let seconds { stay.start(seconds: seconds) }
        if locked { rig.blocker.start(LockConfiguration()) }
        let view = ViewHost.host(
            AnyView(
                MainView(showingSettings: .constant(false), stay: stay)
                    .defaultAppStorage(defaults)
                    .environmentObject(rig.blocker)
                    .environmentObject(UpdateChecker(defaults: defaults, currentVersion: "1.5.0"))
                    .environment(\.locale, Locale(identifier: language))
            ),
            dark: dark
        )
        return Panel(view: view, rig: rig, stay: stay)
    }

    // MARK: When the row is there

    func testTheRowIsThereOnlyWhileNothingElseIsGoingOn() {
        XCTAssertTrue(MainView.showsScreenStay(isLocked: false, confirming: false))
        XCTAssertFalse(MainView.showsScreenStay(isLocked: true, confirming: false), "locked")
        XCTAssertFalse(MainView.showsScreenStay(isLocked: false, confirming: true), "a confirmation is open")
    }

    func testALockHidesTheRowEvenWhileTheScreenIsBeingKeptOn() throws {
        let locked = try panel(locked: true)
        let lockedWithStay = try panel(stayingFor: 3600, locked: true)
        XCTAssertEqual(
            lockedWithStay.view.frame.height, locked.view.frame.height, accuracy: 0.5,
            "the locked panel is the same with or without a stay running"
        )
        let idle = try panel()
        XCTAssertGreaterThan(idle.view.frame.height, 150)
        XCTAssertFalse(idle.stay.isActive)
    }

    func testStartingDoesNotMakeThePanelJump() throws {
        for language in languages {
            let off = try panel(language: language)
            let on = try panel(stayingFor: 3600, language: language)
            XCTAssertEqual(on.view.frame.height, off.view.frame.height, accuracy: 0.5, "\(language): the row is one height in both states")
        }
    }

    func testTheRowFitsTheLongestTimeInEveryLanguage() throws {
        // 8 hours is the widest the clock gets: 7:59:59.
        for language in languages {
            let on = try panel(stayingFor: 28_800, language: language)
            XCTAssertEqual(on.view.frame.width, 300, accuracy: 0.5, language)
            ViewHost.snapshot(on.view, named: "stay-on-\(language)")
            ViewHost.snapshot(try panel(language: language).view, named: "stay-off-\(language)")
        }
        ViewHost.snapshot(try panel(stayingFor: 3600, dark: true).view, named: "stay-on-dark")
        ViewHost.snapshot(try panel(dark: true).view, named: "stay-off-dark")
    }

    // MARK: What it does

    func testTheOfferedLengthsReadAsShortTimes() {
        let titles = ScreenStay.durations.map { LockConfiguration.unlockChoiceTitle($0, locale: Locale(identifier: "en")) }
        XCTAssertEqual(titles, ["15 min", "30 min", "1 hr", "2 hr", "4 hr", "8 hr"])
    }

    func testTheSharedStayIsOneObject() {
        XCTAssertTrue(ScreenStay.shared === ScreenStay.shared)
        XCTAssertFalse(ScreenStay.shared.isActive, "nothing is held until someone asks")
    }

    func testTheLabelsAreTranslatedAndNeverTheRawKey() throws {
        for language in LanguagePreference.allCases.filter({ $0 != .system && $0 != .en }) {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in ["Keep screen awake…", "Screen awake for %@ more", "Stop"] {
                let shown = bundle.localizedString(forKey: key, value: "<missing>", table: "Localizable")
                XCTAssertNotEqual(shown, "<missing>", "\(language.rawValue): \(key)")
                // Dutch spells the button the same as English.
                if language != .nl || key != "Stop" {
                    XCTAssertNotEqual(shown, key, "\(language.rawValue): \(key) is still English")
                }
                if key.contains("%@") { XCTAssertTrue(shown.contains("%@"), "\(language.rawValue): the time has a place") }
            }
        }
    }
}
