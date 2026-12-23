import Sparkle
import SwiftUI
import XCTest
@testable import dirtymac

/// The Update button, with Sparkle's part played by the test.
@MainActor
final class UpdateInstallerTests: XCTestCase {
    private struct Refused: Error {}

    private func downloading() -> UpdateInstaller {
        let installer = UpdateInstaller(begin: { $0.showUserInitiatedUpdateCheck(cancellation: {}) })
        installer.update()
        installer.showDownloadInitiated(cancellation: {})
        return installer
    }

    func testNothingStartsBeforeTheButtonAndOnlyOnceAfterIt() {
        var starts = 0
        let installer = UpdateInstaller(begin: { _ in starts += 1 })
        XCTAssertEqual(installer.phase, .idle)
        XCTAssertEqual(starts, 0)
        installer.update()
        installer.update()
        XCTAssertEqual(starts, 1)
        XCTAssertEqual(installer.phase, .checking)
    }

    func testTheProgressIsAPercentageThatNeverPassesAHundred() {
        let installer = downloading()
        XCTAssertEqual(installer.phase, .downloading(nil))
        installer.showDownloadDidReceiveExpectedContentLength(200)
        installer.showDownloadDidReceiveData(ofLength: 50)
        XCTAssertEqual(installer.phase, .downloading(25))
        installer.showDownloadDidReceiveData(ofLength: 400)
        XCTAssertEqual(installer.phase, .downloading(100))
        installer.showDownloadDidStartExtractingUpdate()
        XCTAssertEqual(installer.phase, .preparing)
    }

    func testAReadyUpdateIsInstalledAtOnceWithoutALock() {
        let installer = downloading()
        var answers: [SPUUserUpdateChoice] = []
        installer.showReady(toInstallAndRelaunch: { answers.append($0) })
        XCTAssertEqual(answers, [.install])
        XCTAssertEqual(installer.phase, .installing)
    }

    func testALockIsNeverInterruptedByTheRestart() {
        let installer = downloading()
        installer.isLocked = true
        var answers: [SPUUserUpdateChoice] = []
        installer.showReady(toInstallAndRelaunch: { answers.append($0) })
        XCTAssertEqual(answers, [])
        XCTAssertEqual(installer.phase, .waitingForUnlock)
        installer.isLocked = false
        installer.isLocked = false
        XCTAssertEqual(answers, [.install])
    }

    func testCancelCallsOffTheDownloadOrTheWaitingUpdate() {
        var stopped = 0
        let installer = UpdateInstaller(begin: { _ in })
        installer.update()
        installer.showDownloadInitiated(cancellation: { stopped += 1 })
        installer.cancel()
        installer.cancel()
        XCTAssertEqual(stopped, 1)
        XCTAssertEqual(installer.phase, .idle)

        let waiting = downloading()
        waiting.isLocked = true
        var answers: [SPUUserUpdateChoice] = []
        waiting.showReady(toInstallAndRelaunch: { answers.append($0) })
        waiting.cancel()
        waiting.isLocked = false
        XCTAssertEqual(answers, [.dismiss])
    }

    func testAFailureStaysVisibleAndCanBeTriedAgain() {
        var starts = 0
        let installer = UpdateInstaller(begin: { _ in starts += 1; if starts == 1 { throw Refused() } })
        installer.update()
        XCTAssertEqual(installer.phase, .failed)
        installer.dismissUpdateInstallation()
        XCTAssertEqual(installer.phase, .failed)
        installer.update()
        XCTAssertEqual(installer.phase, .checking)
        var acknowledged = false
        installer.showUpdaterError(Refused(), acknowledgement: { acknowledged = true })
        XCTAssertTrue(acknowledged)
        XCTAssertEqual(installer.phase, .failed)
    }

    func testTheButtonsFollowThePhase() {
        func actions(_ phase: UpdateInstaller.Phase, homebrew: Bool = false) -> [UpdateNoticeAction] {
            UpdateNoticeAction.actions(for: .available("1.6.0"), homebrew: homebrew, phase: phase)
        }
        XCTAssertEqual(actions(.downloading(4)), [.cancelUpdate])
        XCTAssertEqual(actions(.waitingForUnlock), [.cancelUpdate])
        XCTAssertEqual(actions(.installing), [])
        XCTAssertEqual(actions(.failed), [.update, .download("1.6.0")])
        XCTAssertEqual(actions(.failed, homebrew: true), [.releaseNotes("1.6.0"), .copyBrewCommand])
    }

    /// Nothing may be asked of the network, or installed, on Sparkle's own initiative.
    func testTheAppShipsWithSparklesAutomaticPartsOff() {
        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertEqual(info["SUEnableAutomaticChecks"] as? Bool, false)
        XCTAssertEqual(info["SUAllowsAutomaticUpdates"] as? Bool, false)
        XCTAssertEqual(info["SUAllowsPackageUpdates"] as? Bool, false)
        XCTAssertEqual(info["SUVerifyUpdateBeforeExtraction"] as? Bool, true)
        XCTAssertEqual(info["SURequireSignedFeed"] as? Bool, true)
        XCTAssertNil(info["SUEnableSystemProfiling"])
        XCTAssertEqual(Data(base64Encoded: info["SUPublicEDKey"] as? String ?? "")?.count, 32)
        let feed = URL(string: info["SUFeedURL"] as? String ?? "")
        XCTAssertEqual(feed?.scheme, "https")
        XCTAssertEqual(feed?.host, "github.com")
        XCTAssertEqual(feed?.path, "/erenmalkoc/dirtymac/releases/latest/download/appcast.xml")
    }

    func testEveryPhaseFitsThePanelInEveryLanguage() throws {
        let defaults = try TestDefaults.make(self)
        defaults.set(true, forKey: UpdateCheck.Key.enabled)
        defaults.set("1.7.0", forKey: UpdateCheck.Key.latestVersion)
        let checker = UpdateChecker(defaults: defaults, currentVersion: "1.6.0")
        let phases: [(String, (UpdateInstaller) -> Void)] = [
            ("idle", { _ in }),
            ("downloading", { $0.update(); $0.showDownloadInitiated(cancellation: {})
                $0.showDownloadDidReceiveExpectedContentLength(100); $0.showDownloadDidReceiveData(ofLength: 42) }),
            ("waiting", { $0.isLocked = true; $0.showReady(toInstallAndRelaunch: { _ in }) }),
            ("installing", { $0.showReady(toInstallAndRelaunch: { _ in }) }),
            ("failed", { $0.showUpdaterError(Refused(), acknowledgement: {}) }),
        ]
        for language in LanguagePreference.allCases.filter({ $0 != .system }).map(\.rawValue) {
            for (name, enter) in phases {
                let installer = UpdateInstaller(begin: { _ in })
                enter(installer)
                let view = ViewHost.host(
                    UpdateNoticeView(installer: installer, homebrew: false, openSettings: {})
                        .environmentObject(checker)
                        .environment(\.locale, Locale(identifier: language))
                        .frame(width: 300)
                )
                XCTAssertGreaterThan(view.frame.height, 30, "\(language) \(name)")
                XCTAssertLessThan(view.frame.height, 160, "\(language) \(name): \(view.frame.height) pt tall")
                if ["tr", "en", "de"].contains(language) { ViewHost.snapshot(view, named: "update-\(name)-\(language)") }
            }
        }
    }
}
