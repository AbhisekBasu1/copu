import AppKit
import ApplicationServices

/// Auto-paste: after a snippet is copied and the panel closes, synthesize ⌘V
/// into the app that has focus. Requires the one-time Accessibility grant.
enum Paster {
    static let autoPasteDefaultsKey = "autoPaste"

    static var autoPasteEnabled: Bool {
        UserDefaults.standard.bool(forKey: autoPasteDefaultsKey)
    }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system Accessibility prompt (no-op if already decided).
    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Call only after the panel has closed, so keyboard focus is back in the
    /// target app.
    static func sendCommandV() {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let keyV: CGKeyCode = 9
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false)
        else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
