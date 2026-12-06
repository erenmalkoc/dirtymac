import AppKit

/// Keeping the screen on from the menu bar's right-click menu: a submenu of
/// lengths while it is off, one item that ends it while it runs.
@MainActor
final class ScreenStayMenuController: NSObject {
    private let stay: ScreenStay

    init(stay: ScreenStay = .shared) {
        self.stay = stay
    }

    @objc func startFromMenu(_ sender: NSMenuItem) {
        stay.start(seconds: sender.tag)
    }

    @objc func stopFromMenu(_ sender: NSMenuItem) {
        stay.stop()
    }

    /// "Keep screen awake for ▸ 15 min, 30 min …", or while it runs the item that ends it.
    /// A lock keeps the screen on by itself and is the one thing happening then, so the
    /// lengths are not offered during one (`allowStart`), but ending a stay always is.
    func makeMenuItem(startTitle: String, stopTitle: String, locale: Locale, allowStart: Bool) -> NSMenuItem? {
        if stay.isActive {
            let item = NSMenuItem(title: stopTitle, action: #selector(stopFromMenu(_:)), keyEquivalent: "")
            item.target = self
            return item
        }
        guard allowStart else { return nil }
        let submenu = NSMenu(title: startTitle)
        for seconds in ScreenStay.durations {
            let item = NSMenuItem(
                title: LockConfiguration.unlockChoiceTitle(seconds, locale: locale),
                action: #selector(startFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = seconds
            submenu.addItem(item)
        }
        let parent = NSMenuItem(title: startTitle, action: nil, keyEquivalent: "")
        parent.submenu = submenu
        return parent
    }
}

extension ScreenStay {
    /// The time it ends, as a person reads a clock: "15:30" or "3:30 PM".
    static func endTimeText(_ end: Date, locale: Locale) -> String {
        end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
    }
}
