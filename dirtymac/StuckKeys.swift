import CoreGraphics
import Foundation

// After a lock macOS can go on believing a modifier key is held although
// it came up long ago. Seen with Fn after many keys were pressed at once:
// every letter then acts as a shortcut, until the key is pressed once more.

/// A modifier key by its virtual key code, left and right apart.
enum ModifierKey: UInt16, CaseIterable {
    case rightCommand = 54, command = 55, shift = 56, option = 58, control = 59
    case rightShift = 60, rightOption = 61, rightControl = 62, function = 63

    /// As it is printed on the key, the same in every language.
    var symbol: String {
        switch self {
        case .command, .rightCommand: return "⌘"
        case .shift, .rightShift: return "⇧"
        case .option, .rightOption: return "⌥"
        case .control, .rightControl: return "⌃"
        case .function: return "Fn"
        }
    }

    var flag: CGEventFlags {
        switch self {
        case .command, .rightCommand: return .maskCommand
        case .shift, .rightShift: return .maskShift
        case .option, .rightOption: return .maskAlternate
        case .control, .rightControl: return .maskControl
        case .function: return .maskSecondaryFn
        }
    }

    /// The symbols of `keys` for the panel, each one once.
    static func symbols(of keys: Set<ModifierKey>) -> String {
        var seen: [String] = []
        for key in allCases where keys.contains(key) && !seen.contains(key.symbol) { seen.append(key.symbol) }
        return seen.joined(separator: " ")
    }
}

protocol ModifierKeyReading {
    /// The modifier keys macOS takes for pressed right now.
    func pressed() -> Set<ModifierKey>
    /// Tells macOS that `key` came up.
    func release(_ key: ModifierKey)
}

struct SystemModifierKeys: ModifierKeyReading {
    func pressed() -> Set<ModifierKey> {
        Set(ModifierKey.allCases.filter { CGEventSource.keyState(.hidSystemState, key: $0.rawValue) })
    }

    func release(_ key: ModifierKey) {
        guard let event = CGEvent(
            keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: key.rawValue, keyDown: false
        ) else { return }
        event.type = .flagsChanged
        // The other side of a pair may really be held: its flag stays.
        let others = pressed().subtracting([key])
        if !others.contains(where: { $0.flag == key.flag }) {
            event.flags = CGEventSource.flagsState(.hidSystemState).subtracting(key.flag)
        }
        event.post(tap: .cghidEventTap)
    }
}
