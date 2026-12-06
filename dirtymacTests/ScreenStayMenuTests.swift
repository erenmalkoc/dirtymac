import XCTest
import AppKit
@testable import dirtymac

/// Keeping the screen on from the right-click menu, and what the icon says about it.
@MainActor
final class ScreenStayMenuTests: XCTestCase {
    private let languages = LanguagePreference.allCases.filter { $0 != .system }.map(\.rawValue)
    private let en = Locale(identifier: "en")

    private func rig() -> (menu: ScreenStayMenuController, stay: ScreenStay, wake: FakeDisplayWake) {
        let wake = FakeDisplayWake()
        let stay = ScreenStay(wake: wake, scheduler: ManualScheduler())
        return (ScreenStayMenuController(stay: stay), stay, wake)
    }

    private func item(_ menu: ScreenStayMenuController, locale: Locale? = nil, allowStart: Bool = true) -> NSMenuItem? {
        menu.makeMenuItem(startTitle: "Keep awake for", stopTitle: "Stop it", locale: locale ?? en, allowStart: allowStart)
    }

    // MARK: The menu

    func testTheMenuListsEveryLengthWithItsSecondsAndAnAction() throws {
        let (menu, _, _) = rig()
        let parent = try XCTUnwrap(item(menu))
        XCTAssertEqual(parent.title, "Keep awake for")
        XCTAssertTrue(parent.hasSubmenu, "the parent only opens the list")
        let submenu = try XCTUnwrap(parent.submenu)
        XCTAssertEqual(submenu.items.map(\.tag), ScreenStay.durations)
        XCTAssertEqual(submenu.items.map(\.title), ["15 min", "30 min", "1 hr", "2 hr", "4 hr", "8 hr"])
        for entry in submenu.items {
            XCTAssertTrue(entry.target === menu)
            XCTAssertNotNil(entry.action)
        }
    }

    func testChoosingAnEntryKeepsTheScreenOnForItsLength() throws {
        let (menu, stay, wake) = rig()
        let entry = try XCTUnwrap(item(menu)?.submenu?.items.first { $0.tag == 3600 })
        // Sent the way AppKit sends a menu action.
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(entry.action), to: entry.target, from: entry))
        XCTAssertTrue(stay.isActive)
        XCTAssertEqual(stay.remaining, 3600)
        XCTAssertTrue(wake.isHeld)
    }

    func testWhileItRunsTheMenuOffersToEndItAndNotTheLengths() throws {
        let (menu, stay, wake) = rig()
        stay.start(seconds: 900)
        let stop = try XCTUnwrap(item(menu))
        XCTAssertEqual(stop.title, "Stop it")
        XCTAssertNil(stop.submenu)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(stop.action), to: stop.target, from: stop))
        XCTAssertFalse(stay.isActive)
        XCTAssertFalse(wake.isHeld)
    }

    func testDuringALockTheLengthsAreLeftOutButEndingIsStillOffered() throws {
        let (menu, stay, _) = rig()
        XCTAssertNil(item(menu, allowStart: false), "nothing running and a lock going on")
        stay.start(seconds: 900)
        let stop = try XCTUnwrap(item(menu, allowStart: false))
        XCTAssertEqual(stop.title, "Stop it", "a stay that began before the lock can still be ended")
    }

    func testTheLengthsReadDifferentlyInEveryLanguage() throws {
        let (menu, _, _) = rig()
        for language in languages {
            let parent = try XCTUnwrap(item(menu, locale: Locale(identifier: language)))
            let titles = try XCTUnwrap(parent.submenu).items.map(\.title)
            XCTAssertEqual(Set(titles).count, titles.count, language)
            XCTAssertFalse(titles.contains(""), language)
        }
    }

    func testTheDelegateHasTheMenuWired() throws {
        let delegate = try XCTUnwrap(AppDelegate.shared)
        // Built lazily, so reading it must not fail and must not start anything.
        _ = delegate.screenStayMenu
        XCTAssertFalse(ScreenStay.shared.isActive)
    }

    // MARK: What the icon says

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    private var threeThirty: Date {
        Calendar.current.date(bySettingHour: 15, minute: 30, second: 0, of: Date()) ?? Date()
    }

    func testTheEndTimeReadsAsAClock() {
        XCTAssertTrue(ScreenStay.endTimeText(threeThirty, locale: Locale(identifier: "tr")).contains("15:30"))
        XCTAssertTrue(ScreenStay.endTimeText(threeThirty, locale: Locale(identifier: "en")).contains("3:30"))
    }

    func testTheIconLabelNamesTheStayOnlyWhenNothingIsLocked() throws {
        let english = try bundle("en")
        func label(locked: Bool = false, update: String? = nil, ends: Date? = nil) -> String {
            AppDelegate.iconLabel(locked: locked, availableVersion: update, stayEnds: ends, bundle: english, locale: en)
        }
        XCTAssertEqual(label(), "dirtymac")
        XCTAssertTrue(label(ends: threeThirty).hasPrefix("dirtymac — screen awake until "))
        XCTAssertTrue(label(ends: threeThirty).contains("3:30"))
        XCTAssertEqual(label(locked: true), "dirtymac — keyboard locked", "a lock says it all")
        XCTAssertEqual(label(locked: true, ends: threeThirty), "dirtymac — keyboard locked")
    }

    func testAnAvailableUpdateIsStillAddedToEitherLabel() throws {
        let english = try bundle("en")
        let plain = AppDelegate.iconLabel(locked: false, availableVersion: "9.9.9", stayEnds: nil, bundle: english, locale: en)
        XCTAssertTrue(plain.hasPrefix("dirtymac — "))
        XCTAssertTrue(plain.contains("9.9.9"))
        let staying = AppDelegate.iconLabel(locked: false, availableVersion: "9.9.9", stayEnds: threeThirty, bundle: english, locale: en)
        XCTAssertTrue(staying.contains("screen awake until"))
        XCTAssertTrue(staying.contains("9.9.9"))
    }

    func testTheLabelIsTranslatedAndKeepsItsTimeInEveryLanguage() throws {
        for language in languages {
            let locale = Locale(identifier: language)
            let label = AppDelegate.iconLabel(
                locked: false, availableVersion: nil, stayEnds: threeThirty, bundle: try bundle(language), locale: locale
            )
            let time = ScreenStay.endTimeText(threeThirty, locale: locale)
            XCTAssertTrue(label.contains(time), "\(language): the time is in the label: \(label)")
            XCTAssertFalse(label.contains("%@"), language)
            if language != "en" {
                XCTAssertNotEqual(
                    label,
                    AppDelegate.iconLabel(locked: false, availableVersion: nil, stayEnds: threeThirty, bundle: try bundle("en"), locale: locale),
                    "\(language) is still English"
                )
            }
        }
    }

    func testTheMenuStringsAreTranslatedInEveryLanguage() throws {
        for language in languages where language != "en" {
            let bundle = try bundle(language)
            for key in ["Keep screen awake for", "Stop keeping the screen awake", "dirtymac — screen awake until %@"] {
                let shown = bundle.localizedString(forKey: key, value: "<missing>", table: "Localizable")
                XCTAssertNotEqual(shown, "<missing>", "\(language): \(key)")
                XCTAssertNotEqual(shown, key, "\(language): \(key) is still English")
            }
        }
    }
}
