import XCTest
import SwiftUI
@testable import dirtymac

/// The permission macOS 27.3 split in two, and the older systems, where
/// nothing may change.
@MainActor
final class PermissionStyleTests: XCTestCase {
    private let languages = LanguagePreference.allCases.filter { $0 != .system }.map(\.rawValue)

    private func style(_ major: Int, _ minor: Int) -> PermissionStyle {
        .style(for: OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0))
    }

    private func blocker(_ permission: FakePermission, opened: @escaping () -> Void = {}) -> KeyboardBlocker {
        KeyboardBlocker(
            tap: FakeEventTap(), permission: permission, scheduler: ManualScheduler(),
            secureInput: FakeSecureInput(), sounds: FakeSounds(), displayWake: FakeDisplayWake(),
            shield: FakeShield(), gestures: FakeGestures(), openSettings: opened
        )
    }

    func testOnlyMacOS273AndLaterUseTheNewList() {
        for (major, minor) in [(14, 0), (15, 7), (26, 6), (27, 0), (27, 2)] {
            XCTAssertEqual(style(major, minor), .accessibility, "\(major).\(minor)")
        }
        for (major, minor) in [(27, 3), (27, 4), (28, 0)] {
            XCTAssertEqual(style(major, minor), .protectionOverride, "\(major).\(minor)")
        }
    }

    func testOlderSystemsResetOnlyTheServiceTheyKnow() {
        XCTAssertEqual(PermissionStyle.accessibility.services, ["Accessibility"])
        XCTAssertEqual(PermissionStyle.protectionOverride.services, ["Accessibility", "AccessibilityPerTarget"])
    }

    func testOlderSystemsNeverReportLimitedAccess() {
        XCTAssertFalse(SystemAccessibility(style: .accessibility).isLimited)
    }

    func testAFailedLockAsksButKeepsTheEntry() {
        for style in [PermissionStyle.accessibility, .protectionOverride] {
            let permission = FakePermission()
            permission.style = style
            permission.trusted = false
            XCTAssertFalse(blocker(permission).start(LockConfiguration.load(from: .init())))
            XCTAssertEqual(permission.requests, 1)
            XCTAssertEqual(permission.resets, 0)
        }
    }

    func testGrantAccessOpensSettingsOnlyOnTheNewSystem() {
        for (style, expected) in [(PermissionStyle.accessibility, 0), (.protectionOverride, 1)] {
            let permission = FakePermission()
            permission.style = style
            permission.trusted = false
            var opened = 0
            blocker(permission) { opened += 1 }.requestPermission()
            XCTAssertEqual(opened, expected)
            XCTAssertEqual(permission.resets, 1)
        }
    }

    func testLimitedAccessWarnsStillLocksAndCanBeReplaced() {
        let permission = FakePermission()
        permission.style = .protectionOverride
        permission.limited = true
        var opened = 0
        let blocker = blocker(permission) { opened += 1 }
        XCTAssertTrue(blocker.hasLimitedPermission)
        blocker.requestPermission()
        XCTAssertEqual(permission.resets, 1)
        XCTAssertEqual(opened, 1)
        XCTAssertTrue(blocker.start(LockConfiguration.load(from: .init())))
        blocker.stop(reason: .clicked)
        permission.limited = false
        blocker.refreshPermission()
        XCTAssertFalse(blocker.hasLimitedPermission)
    }

    func testFullAccessLeavesTheEntryAndSettingsAlone() {
        let permission = FakePermission()
        permission.style = .protectionOverride
        var opened = 0
        blocker(permission) { opened += 1 }.requestPermission()
        XCTAssertEqual(permission.resets, 0)
        XCTAssertEqual(opened, 0)
    }

    /// Every state of the new texts fits the panel and the fixed-size setup window.
    func testTheNewTextsAreLaidOutInEveryLanguage() throws {
        let defaults = try TestDefaults.make(self)
        for language in languages {
            for (name, trusted, limited) in [("missing", false, false), ("limited", true, true)] {
                let permission = FakePermission()
                permission.style = .protectionOverride
                permission.trusted = trusted
                permission.limited = limited
                let view = ViewHost.host(
                    MainView(showingSettings: .constant(false))
                        .environmentObject(blocker(permission))
                        .environmentObject(UpdateChecker(defaults: defaults, currentVersion: "1.5.3"))
                        .environment(\.locale, Locale(identifier: language))
                )
                ViewHost.snapshot(view, named: "permission-\(name)-\(language)")
                XCTAssertEqual(view.frame.width, 300, accuracy: 0.5, language)
                XCTAssertLessThan(view.frame.height, 760, "\(name) \(language)")
            }
        }
    }

    /// The setup window has a fixed height, so its texts must not need more. Pictures only show
    /// it, the size is measured on the same texts at the width the window gives them.
    func testTheSetupWindowHasRoomForTheNewTexts() {
        for language in languages {
            let permission = FakePermission()
            permission.style = .protectionOverride
            permission.trusted = false
            let window = ViewHost.host(
                OnboardingView(step: .permission, onFinish: {})
                    .environmentObject(blocker(permission))
                    .environment(\.locale, Locale(identifier: language)),
                width: 460
            )
            ViewHost.snapshot(window, named: "setup-permission-\(language)")

            func height(_ style: PermissionStyle) -> CGFloat {
                ViewHost.host(
                    VStack(spacing: 18) {
                        Text(style.reason).font(.body)
                        Text(style.hint).font(.caption).padding(.horizontal, 12)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.locale, Locale(identifier: language)),
                    width: 388
                ).frame.height
            }
            // At most one caption line more than the texts that were there before.
            XCTAssertLessThanOrEqual(height(.protectionOverride), height(.accessibility) + 16, language)
        }
    }

    /// Given and taken back in System Settings while the panel stays open.
    func testAnOpenPanelFollowsThePermission() throws {
        let permission = FakePermission()
        permission.trusted = false
        let blocker = blocker(permission)
        let view = ViewHost.host(
            MainView(showingSettings: .constant(false))
                .environmentObject(blocker)
                .environmentObject(UpdateChecker(defaults: try TestDefaults.make(self), currentVersion: "1.5.3"))
        )
        XCTAssertFalse(blocker.hasPermission)
        for granted in [true, false] {
            // Past the one-time check when the panel appears.
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            permission.trusted = granted
            let deadline = Date().addingTimeInterval(3)
            while blocker.hasPermission != granted, Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
            XCTAssertEqual(blocker.hasPermission, granted)
        }
        withExtendedLifetime(view) {}
    }
}
