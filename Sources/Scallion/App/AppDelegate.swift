import AppKit
import SwiftUI
import Carbon.HIToolbox

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: MainPanel?
    private var hotKey: HotKey?
    private var clipboardHotKey: HotKey?
    let router = AppRouter()
    let appIndex = AppIndex()
    let clipboard = ClipboardStore()
    let usage = UsageTracker()

    nonisolated func applicationDidFinishLaunching(_ notification: Notification) {
        // Hotkey must be live before this method returns — otherwise the very
        // first ⌥Space press right after launch is silently dropped. Remaining
        // setup (clipboard polling, app index scan, panel prewarm) can defer.
        MainActor.assumeIsolated { self.installHotKey() }
        Task { @MainActor in
            self.appIndex.start()
            self.clipboard.start()
            self.prewarmPanel()
        }
    }

    /// macOS sends "reopen" to accessory apps on second-launch / dock-click;
    /// the default behavior can pop a window. We never want that — the only
    /// way to summon the panel is the hotkey.
    nonisolated func applicationShouldHandleReopen(_ sender: NSApplication,
                                                    hasVisibleWindows flag: Bool) -> Bool {
        return false
    }

    /// Build the panel ahead of time and run a single layout pass so the
    /// SwiftUI hierarchy is allocated before the user first invokes it. We
    /// deliberately do NOT order-front here — doing so would mark the panel
    /// visible and let the first hotkey press toggle it off.
    private func prewarmPanel() {
        if panel != nil { return }
        let p = MainPanel(router: router,
                          appIndex: appIndex,
                          clipboard: clipboard,
                          usage: usage)
        p.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        p.contentView?.layoutSubtreeIfNeeded()
        panel = p
    }

    // MARK: - Global HotKey

    private func installHotKey() {
        // ⌥Space: toggle Scallion.  (Space = 0x31)
        hotKey = HotKey(keyCode: 0x31, modifiers: .option, name: "⌥Space") { [weak self] in
            self?.togglePanel()
        }
        // ⌘⇧H: jump to Clipboard History.  (H = 0x04)
        clipboardHotKey = HotKey(keyCode: 0x04, modifiers: [.command, .shift], name: "⌘⇧H") { [weak self] in
            self?.openRoute(.clipboard)
        }
    }

    @objc private func togglePanel() {
        if panel?.isVisible == true { hidePanel() } else { showPanel() }
    }

    /// Show panel and navigate directly to a route. Pressing the same shortcut
    /// while already on the route hides the panel (toggle behavior).
    func openRoute(_ route: Route) {
        let visible = panel?.isVisible == true
        if visible && router.current == route {
            hidePanel()
            return
        }
        if !visible { showPanel() }
        router.reset()
        router.push(route)
    }

    // MARK: - Panel

    /// Bundle ID of the app that owned focus right before our panel opened.
    /// Used to restore focus on hide so paste/launch lands in the right place.
    private var previousFrontmost: NSRunningApplication?

    func showPanel() {
        if panel == nil {
            panel = MainPanel(router: router,
                              appIndex: appIndex,
                              clipboard: clipboard,
                              usage: usage)
        }
        let bundleID = Bundle.main.bundleIdentifier
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.bundleIdentifier != bundleID {
            previousFrontmost = frontmost
        }
        panel?.show()
    }

    func hidePanel() {
        panel?.hide()
        router.reset()
        restoreFocus()
    }

    private func restoreFocus() {
        guard let prev = previousFrontmost, !prev.isTerminated else { return }
        previousFrontmost = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            prev.activate(options: [])
        }
    }

    func hidePanelAndRestoreFocus(then action: @escaping @Sendable () -> Void) {
        panel?.hide()
        router.reset()
        let prev = previousFrontmost
        previousFrontmost = nil
        if let prev, !prev.isTerminated {
            prev.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: action)
        } else {
            DispatchQueue.main.async(execute: action)
        }
    }
}
