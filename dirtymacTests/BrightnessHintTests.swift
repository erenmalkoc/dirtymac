import XCTest
import SwiftUI
import AppKit
@testable import dirtymac

/// The suggestion to dim the screen before locking, and the plain screen cover of 1.5.0 that it
/// replaced.
@MainActor
final class BrightnessHintTests: XCTestCase {
    private let hint = "Before you lock, turn the screen brightness down or off."
    private let languages = LanguagePreference.allCases.filter { $0 != .system }.map(\.rawValue)

    private func catalogStrings() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("dirtymac/Localizable.xcstrings")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        return try XCTUnwrap(root["strings"] as? [String: Any])
    }

    func testTheHintIsTranslatedInEveryLanguageWithoutASemicolon() throws {
        for language in languages {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            let shown = bundle.localizedString(forKey: hint, value: "<missing>", table: "Localizable")
            XCTAssertNotEqual(shown, "<missing>", language)
            XCTAssertFalse(shown.contains(";") || shown.contains("；"), language)
            if language != "en" {
                XCTAssertNotEqual(shown, hint, "\(language) is still English")
            }
        }
    }

    func testThePlainScreenCoverIsGoneFromTheCatalog() throws {
        let strings = try catalogStrings()
        for key in ["Screen while locked", "Unchanged", "White", "Black", "Plain screen while locked"] {
            XCTAssertNil(strings[key], "\(key) belonged to the cover")
        }
        XCTAssertFalse(strings.keys.contains { $0.hasPrefix("Covers every screen") || $0.hasPrefix("Cover your screens") })
        XCTAssertNotNil(strings[hint])
    }

    func testAColorChoiceStoredByVersion150IsIgnored() throws {
        let defaults = try TestDefaults.make(self)
        let plain = LockConfiguration.load(from: defaults)
        defaults.set("white", forKey: "screenCoverWhileLocked")
        XCTAssertEqual(LockConfiguration.load(from: defaults), plain)
        defaults.set("black", forKey: "screenCoverWhileLocked")
        XCTAssertEqual(LockConfiguration.load(from: defaults), plain)
    }

    func testWhatsNewTellsAboutTheHintAndKeepsTheKeepAwakeNote() {
        let notes = WhatsNew.catalog
        let hintNote = notes.first { $0.version == "1.5.1" }
        XCTAssertEqual(hintNote?.items.first?.systemImage, "sun.min")
        let older = notes.first { $0.version == "1.5.0" }
        XCTAssertEqual(older?.items.count, 1, "1.5.0 keeps only what is still there")
        XCTAssertEqual(older?.items.first?.systemImage, "sun.max")
    }

    // MARK: The panel

    private func panel(language: String, name: String) throws -> NSHostingView<some View> {
        let rig = BlockerRig()
        let defaults = try TestDefaults.make(self)
        let view = ViewHost.host(
            MainView(showingSettings: .constant(false))
                .environmentObject(rig.blocker)
                .environmentObject(UpdateChecker(defaults: defaults, currentVersion: "1.5.1"))
                .environment(\.locale, Locale(identifier: language))
        )
        ViewHost.snapshot(view, named: name)
        return view
    }

    /// The hint is part of the idle panel: without it the panel is 25 pt or more shorter in every
    /// language, and it still has the width of the popover.
    func testTheIdlePanelHasRoomForTheHintInEveryLanguageAndKeepsItsWidth() throws {
        for language in languages {
            let view = try panel(language: language, name: "hint-panel-\(language)")
            XCTAssertEqual(view.frame.width, 300, accuracy: 0.5, language)
            XCTAssertGreaterThan(view.frame.height, Self.idleHeightWithoutHint + 25, "\(language): the hint line is laid out")
        }
    }

    /// Measured with the hint taken out: 345 pt in most languages. The longest idle text
    /// (Russian, 361 pt) and Ukrainian (351 pt) are shorter than the smallest panel with the hint
    /// (371 pt in Korean and Chinese), so one threshold tells them apart.
    private static let idleHeightWithoutHint: CGFloat = 345
}
