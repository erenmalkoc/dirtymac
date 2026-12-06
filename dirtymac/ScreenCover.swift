import SwiftUI
import AppKit

/// What the screens show while the keyboard is locked.
///
/// A plain white or black screen makes smudges and dust easy to see while
/// cleaning, and keeps a cat or a child from touching anything that is
/// open. `off` leaves the screens as they are, which is how every lock
/// worked before 1.5.
enum LockScreenCover: String, CaseIterable, Identifiable {
    case off, white, black

    var id: Self { self }

    var label: LocalizedStringKey {
        switch self {
        case .off: "Unchanged"
        case .white: "White"
        case .black: "Black"
        }
    }

    /// The colour of the cover, nil when nothing covers the screen.
    var color: NSColor? {
        switch self {
        case .off: nil
        case .white: .white
        case .black: .black
        }
    }
}

/// Covers every screen with one plain colour for the length of a lock. It
/// stops below the menu bar, like the pointer shield, so the menu bar icon
/// and the panel stay reachable and the lock can always be ended.
protocol ScreenCovering: AnyObject {
    /// Covers every screen with `cover`. Safe to call again: it starts over.
    /// `.off` takes any cover away.
    func show(_ cover: LockScreenCover)
    /// Takes the cover away. Safe to call when it is not there.
    func hide()
}

final class ScreenCover: ScreenCovering {
    private(set) var windows: [NSWindow] = []
    private(set) var shown: LockScreenCover = .off
    private var screenObserver: NSObjectProtocol?

    func show(_ cover: LockScreenCover) {
        hide()
        guard cover.color != nil else { return }
        shown = cover
        build()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.build() }
        }
    }

    func hide() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        close(windows)
        windows = []
        shown = .off
    }

    /// One window per screen, rebuilt when the screens change (a monitor
    /// plugged in during a lock must not show the desktop).
    private func build() {
        guard let color = shown.color else { return }
        close(windows)
        windows = NSScreen.screens.map { makeWindow(for: $0, color: color) }
        windows.forEach { $0.orderFrontRegardless() }
    }

    private func close(_ windows: [NSWindow]) {
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
    }

    private func makeWindow(for screen: NSScreen, color: NSColor) -> NSWindow {
        let frame = ShieldGeometry.frame(
            screenFrame: screen.frame, visibleFrame: screen.visibleFrame,
            menuBarThickness: NSStatusBar.system.thickness
        )
        let window = ShieldWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.setFrame(frame, display: false)
        // The pointer shield's level, so a click on the cover is no click on
        // dirtymac (see OwnWindowHitTest) and the icon and panel stay above.
        window.level = ShieldGeometry.level
        window.isOpaque = true
        window.backgroundColor = color
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.canHide = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.contentView = ShieldView(frame: NSRect(origin: .zero, size: frame.size))
        return window
    }

    deinit {
        MainActor.assumeIsolated { hide() }
    }
}
