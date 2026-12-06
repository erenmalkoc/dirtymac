import XCTest
import SwiftUI
import AppKit
@testable import dirtymac

/// The friendly line after a manual update check finds nothing newer.
@MainActor
final class UpToDateStatusTests: XCTestCase {
    private let languages = LanguagePreference.allCases.filter { $0 != .system }.map(\.rawValue)

    /// A checker whose one check found the very version that is running.
    /// `TestDefaults.make` is named after the test and wipes what an earlier call of the same
    /// test stored, so the one made by the test is the only one: the checkers and views share it.
    private func upToDateChecker(defaults: UserDefaults) async throws -> UpdateChecker {
        let checker = UpdateChecker(
            defaults: defaults,
            currentVersion: "1.5.0",
            now: { Date(timeIntervalSince1970: 1_800_000_000) },
            fetch: { "1.5.0" }
        )
        checker.setEnabled(true)
        await checker.pendingCheck?.value
        XCTAssertEqual(checker.status, .upToDate)
        return checker
    }

    func testTheLineEndsWithASmileyInEveryLanguageAndHasNoSemicolon() throws {
        for language in languages {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            let shown = bundle.localizedString(forKey: "dirtymac is up to date :)", value: "<missing>", table: "Localizable")
            XCTAssertNotEqual(shown, "<missing>", language)
            XCTAssertTrue(shown.hasSuffix(" :)"), "\(language): \(shown)")
            XCTAssertTrue(shown.contains("dirtymac"), language)
            XCTAssertFalse(shown.contains(";"), language)
            if language != "en" {
                XCTAssertNotEqual(shown, "dirtymac is up to date :)", "\(language) is still English")
            }
        }
    }

    func testTheOldPlainLineIsGoneFromTheCatalog() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("dirtymac/Localizable.xcstrings")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        XCTAssertNil(strings["dirtymac is up to date."], "an unused key is clutter")
        XCTAssertNotNil(strings["dirtymac is up to date :)"])
    }

    /// The view as drawn, to compare pictures.
    private func pixels(of view: NSView) -> Data? {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }

    private func settings(_ checker: UpdateChecker, defaults: UserDefaults, language: String) -> NSView {
        ViewHost.host(
            SettingsView(isPresented: .constant(true), updateChecksOn: true, maxContentHeight: 10_000)
                .defaultAppStorage(defaults)
                .environmentObject(KeyboardBlocker())
                .environmentObject(checker)
                .environment(\.locale, Locale(identifier: language))
        )
    }

    /// The text itself is checked against the compiled tables above. Here it is the drawing: with
    /// a check that found nothing newer Settings differ from the same Settings before any check,
    /// in every language, and the view keeps its width.
    func testSettingsDrawTheFriendlyLineOnlyAfterACheckThatFoundNothingNewer() async throws {
        let defaults = try TestDefaults.make(self)
        let checked = try await upToDateChecker(defaults: defaults)
        // Same stored switch, nothing asked yet: no status to show.
        let unchecked = UpdateChecker(defaults: defaults, currentVersion: "1.5.0", now: { Date() }, fetch: { "1.5.0" })
        XCTAssertTrue(unchecked.isEnabled)
        XCTAssertEqual(unchecked.status, .idle)
        XCTAssertEqual(checked.status, .upToDate)

        for language in languages {
            let before = settings(unchecked, defaults: defaults, language: language)
            let after = settings(checked, defaults: defaults, language: language)
            ViewHost.snapshot(after, named: "uptodate-settings-\(language)")
            XCTAssertEqual(after.frame.width, 300, accuracy: 0.5, language)
            let beforePixels = try XCTUnwrap(pixels(of: before), language)
            let afterPixels = try XCTUnwrap(pixels(of: after), language)
            XCTAssertNotEqual(beforePixels, afterPixels, "\(language): the status line is drawn")
        }
    }
}
