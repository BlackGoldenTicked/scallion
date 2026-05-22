import SwiftUI
import AppKit

/// Invisible NSView-backed key handler. Lets us catch ↑ ↓ Return inside
/// SwiftUI without interfering with the search TextField focus.
struct KeyHandler: NSViewRepresentable {
    var onUp: () -> Void
    var onDown: () -> Void
    var onReturn: () -> Void
    /// Optional: invoked when ⌘1..⌘9 is pressed. Receives the digit (1-9).
    /// Return true to mark the event as handled.
    var onCmdDigit: ((Int) -> Bool)? = nil
    /// Optional: catch arbitrary key events (e.g. matched action shortcuts).
    /// Return true to swallow the event.
    var onShortcut: ((NSEvent) -> Bool)? = nil
    /// When false, the handler passes events through untouched. Lets a parent
    /// suspend underlying lists while an overlay (action panel) is active.
    var isEnabled: () -> Bool = { true }

    func makeNSView(context: Context) -> NSView {
        let v = MonitorView()
        v.apply(self)
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? MonitorView)?.apply(self)
    }

    final class MonitorView: NSView {
        var onUp: (() -> Void)?
        var onDown: (() -> Void)?
        var onReturn: (() -> Void)?
        var onCmdDigit: ((Int) -> Bool)?
        var onShortcut: ((NSEvent) -> Bool)?
        private var monitor: Any?

        var isEnabled: () -> Bool = { true }

        func apply(_ h: KeyHandler) {
            onUp = h.onUp
            onDown = h.onDown
            onReturn = h.onReturn
            onCmdDigit = h.onCmdDigit
            onShortcut = h.onShortcut
            isEnabled = h.isEnabled
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
                return
            }
            if monitor != nil { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
                guard let self, self.window?.isKeyWindow == true else { return ev }
                if self.isEnabled() == false { return ev }

                if ev.modifierFlags.contains(.command),
                   !ev.modifierFlags.contains(.shift),
                   !ev.modifierFlags.contains(.option),
                   let chars = ev.charactersIgnoringModifiers,
                   chars.count == 1, let scalar = chars.unicodeScalars.first,
                   let digit = Int(String(scalar)), (1...9).contains(digit) {
                    if self.onCmdDigit?(digit) == true { return nil }
                }
                if let onShortcut = self.onShortcut, onShortcut(ev) { return nil }

                switch ev.keyCode {
                case 126: self.onUp?();    return nil   // ↑
                case 125: self.onDown?();  return nil   // ↓
                case 36, 76:                              // Return / Enter
                    self.onReturn?()
                    return nil
                default: return ev
                }
            }
        }

        deinit {
            if let m = monitor { NSEvent.removeMonitor(m) }
        }
    }
}
