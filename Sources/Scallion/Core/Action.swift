import SwiftUI

/// A single action shown in the ⌘K action panel.
struct Action: Identifiable {
    let id: String
    let title: String
    let icon: String                  // SF Symbol
    let shortcut: KeyShortcut?        // optional non-primary shortcut
    let isPrimary: Bool               // true = bound to plain ↩
    let run: () -> Void
}

struct KeyShortcut: Equatable {
    let modifiers: [Modifier]
    let key: String                   // display key, e.g. "↩", "C", "."
    let keyCode: UInt16               // virtual key code for matching events
    let needsCommand: Bool
    let needsShift: Bool
    let needsOption: Bool

    enum Modifier: String { case cmd = "⌘", shift = "⇧", option = "⌥", control = "⌃" }

    static func cmd(_ key: String, _ code: UInt16) -> KeyShortcut {
        .init(modifiers: [.cmd], key: key, keyCode: code,
              needsCommand: true, needsShift: false, needsOption: false)
    }
    static func cmdShift(_ key: String, _ code: UInt16) -> KeyShortcut {
        .init(modifiers: [.cmd, .shift], key: key, keyCode: code,
              needsCommand: true, needsShift: true, needsOption: false)
    }

    func matches(_ ev: NSEvent) -> Bool {
        guard ev.keyCode == keyCode else { return false }
        let f = ev.modifierFlags
        if needsCommand && !f.contains(.command) { return false }
        if !needsCommand && f.contains(.command) { return false }
        if needsShift && !f.contains(.shift) { return false }
        if needsOption && !f.contains(.option) { return false }
        return true
    }
}

import AppKit
