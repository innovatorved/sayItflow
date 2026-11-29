import AppKit
import Carbon
import CoreGraphics
import Foundation

/// Simulates native keystrokes for dictation injection and hold-space passthrough.
@MainActor
enum KeystrokeEmitter {
    /// Tag on all simulated CGEvents so HotkeyEngine ignores them.
    nonisolated static let simulatedEventTag: Int64 = 998_877

    private static let interKeyDelay: useconds_t = 1_000
    private static let eventPostLocation: CGEventTapLocation = .cgSessionEventTap

    nonisolated static func isSimulated(_ event: NSEvent) -> Bool {
        event.cgEvent.map {
            $0.getIntegerValueField(.eventSourceUserData) == simulatedEventTag
        } ?? false
    }

    /// One UTF-16 unit array per grapheme so non-BMP characters and combining sequences stay intact.
    static func graphemeUnits(for text: String) -> [[UniChar]] {
        text.map { Array(String($0).utf16) }
    }

    @discardableResult
    static func typeText(_ text: String) -> Bool {
        guard !text.isEmpty else { return true }
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }

        let safeText = text.replacingOccurrences(of: "\r\n", with: " ")
                           .replacingOccurrences(of: "\n", with: " ")
                           .replacingOccurrences(of: "\r", with: " ")
        guard !safeText.isEmpty else { return true }

        for unit in graphemeUnits(for: safeText) {
            var chars = unit
            guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else {
                return false
            }
            keyDown.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: &chars)
            keyUp.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: &chars)
            tag(keyDown)
            tag(keyUp)
            keyDown.post(tap: eventPostLocation)
            keyUp.post(tap: eventPostLocation)
            usleep(interKeyDelay)
        }
        return true
    }

    @discardableResult
    static func deleteSelection() -> Bool {
        postKey(keyCode: CGKeyCode(kVK_Delete), flags: [])
    }

    @discardableResult
    static func postSpace() -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Space), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Space), keyDown: false) else {
            return false
        }
        keyDown.flags = []
        keyUp.flags = []
        tag(keyDown)
        tag(keyUp)
        keyDown.post(tap: eventPostLocation)
        usleep(1_000)
        keyUp.post(tap: eventPostLocation)
        return true
    }

    @discardableResult
    static func postCommandV() -> Bool {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return false }
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        tag(keyDown)
        tag(keyUp)

        keyDown.post(tap: eventPostLocation)
        usleep(20_000) // 20ms dwell time for target app to register key down with Command flag
        keyUp.post(tap: eventPostLocation)
        return true
    }

    private static func tag(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: simulatedEventTag)
    }

    private static func postKey(keyCode: CGKeyCode, flags: CGEventFlags) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return false
        }
        keyDown.flags = flags
        keyUp.flags = flags
        tag(keyDown)
        tag(keyUp)

        keyDown.post(tap: eventPostLocation)
        usleep(5_000) // 5ms dwell time
        keyUp.post(tap: eventPostLocation)
        usleep(interKeyDelay)
        return true
    }
}
