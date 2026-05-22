import AppKit
import SwiftUI

/// Borderless floating panel that hosts the SwiftUI root view.
/// Behaves like Raycast: appears in screen center, accepts key events,
/// auto-hides on resignKey.
final class MainPanel: NSPanel {
    private let router: AppRouter
    private let appIndex: AppIndex
    private let clipboard: ClipboardStore
    private let usage: UsageTracker

    init(router: AppRouter, appIndex: AppIndex, clipboard: ClipboardStore, usage: UsageTracker) {
        self.router = router
        self.appIndex = appIndex
        self.clipboard = clipboard
        self.usage = usage

        let size = NSSize(width: 750, height: 475)
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered,
                   defer: false)

        self.isFloatingPanel = true
        // `.floating` (raw=3) is not reliably above other-app fullscreen
        // windows. `.screenSaver` (raw=1000) sits above everything except
        // system UI, which is what an overlay launcher needs.
        self.level = .screenSaver
        self.hidesOnDeactivate = false
        self.becomesKeyOnlyIfNeeded = false
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true

        let root = RootView(router: router,
                            appIndex: appIndex,
                            clipboard: clipboard,
                            usage: usage)

        let host = NSHostingView(rootView: root)
        host.translatesAutoresizingMaskIntoConstraints = false
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor

        let container = PanelContainerView()
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(host)
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: container.topAnchor),
            host.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            host.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        self.contentView = container

        // Key handling — ESC to close, ⌘K to toggle action panel.
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            guard let self, self.isKeyWindow else { return ev }
            // ESC
            if ev.keyCode == 53 {
                if self.router.showActionPanel {
                    self.router.showActionPanel = false
                } else if !self.router.path.isEmpty {
                    self.router.pop()
                } else {
                    (NSApp.delegate as? AppDelegate)?.hidePanel()
                }
                return nil
            }
            // ⌘K
            if ev.keyCode == 0x28 && ev.modifierFlags.contains(.command) {
                self.router.toggleActionPanel()
                return nil
            }
            // Match action shortcuts (when panel is *not* open — open panel handles its own keys)
            if !self.router.showActionPanel {
                for action in self.router.currentActions {
                    if let sc = action.shortcut, sc.matches(ev) {
                        action.run()
                        return nil
                    }
                }
            }
            return ev
        }
        self.escMonitor = monitor
    }

    private var escMonitor: Any?

    deinit {
        if let escMonitor { NSEvent.removeMonitor(escMonitor) }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    func show() {
        centerOnActiveScreen()

        // Do NOT call NSApp.activate here. When the frontmost app is in
        // fullscreen, activating an .accessory app either triggers a Space
        // switch or is silently ignored — both prevent the panel from
        // appearing. `.nonactivatingPanel` + `.canJoinAllSpaces` +
        // `.fullScreenAuxiliary` already let makeKeyAndOrderFront grant key
        // status on the current Space without app activation.
        self.alphaValue = 0
        makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.animator().alphaValue = 1
        }
    }

    func hide() {
        orderOut(nil)
    }

    private func centerOnActiveScreen() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let size = frame.size
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2 + visible.height * 0.08
        )
        setFrameOrigin(origin)
    }

    override func resignKey() {
        super.resignKey()
        // Auto-hide when user clicks elsewhere
        (NSApp.delegate as? AppDelegate)?.hidePanel()
    }
}

/// Container that draws the rounded blurred background.
final class PanelContainerView: NSView {
    private let blur = NSVisualEffectView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        updateBorder()

        blur.translatesAutoresizingMaskIntoConstraints = false
        blur.material = .hudWindow
        blur.state = .active
        blur.blendingMode = .behindWindow
        addSubview(blur, positioned: .below, relativeTo: nil)
        NSLayoutConstraint.activate([
            blur.topAnchor.constraint(equalTo: topAnchor),
            blur.bottomAnchor.constraint(equalTo: bottomAnchor),
            blur.leadingAnchor.constraint(equalTo: leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    private func updateBorder() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let color = dark
            ? NSColor.white.withAlphaComponent(0.10)
            : NSColor.black.withAlphaComponent(0.08)
        layer?.borderColor = color.cgColor
    }
}
