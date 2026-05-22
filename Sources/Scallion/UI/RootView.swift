import SwiftUI

/// Top-level view that swaps between root list, clipboard, AI chat.
struct RootView: View {
    @StateObject var router: AppRouter
    @StateObject var appIndex: AppIndex
    @ObservedObject var clipboard: ClipboardStore
    @StateObject var usage: UsageTracker
    @Environment(\.colorScheme) private var cs

    init(router: AppRouter, appIndex: AppIndex, clipboard: ClipboardStore, usage: UsageTracker) {
        _router = StateObject(wrappedValue: router)
        _appIndex = StateObject(wrappedValue: appIndex)
        _clipboard = ObservedObject(wrappedValue: clipboard)
        _usage = StateObject(wrappedValue: usage)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 0) {
                SearchBar(
                    query: $router.query,
                    placeholder: placeholder,
                    breadcrumb: breadcrumb
                )
                .frame(height: Theme.searchHeight)

                Rectangle().fill(Theme.divider(for: cs)).frame(height: 1)

                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle().fill(Theme.divider(for: cs)).frame(height: 1)

                FooterBar(primaryLabel: primaryActionLabel,
                          hasActions: !router.currentActions.isEmpty,
                          onPrimary: { performPrimary() },
                          onToggleActions: { router.toggleActionPanel() })
                    .frame(height: Theme.footerHeight)
            }

            // Action panel overlay
            if router.showActionPanel {
                Color.black.opacity(0.001)
                    .onTapGesture { router.showActionPanel = false }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ActionPanel(actions: router.currentActions,
                            onDismiss: { router.showActionPanel = false })
                    .padding(.trailing, 10)
                    .padding(.bottom, Theme.footerHeight + 6)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.96, anchor: .bottomTrailing)
                            .combined(with: .opacity),
                        removal: .opacity
                    ))
            }
        }
        .animation(Theme.panelSpring, value: router.showActionPanel)
        .environmentObject(router)
        .environmentObject(appIndex)
        .frame(width: 750, height: 475)
    }

    @ViewBuilder
    private var content: some View {
        switch router.current {
        case .root:
            RootListView(appIndex: appIndex, clipboard: clipboard, usage: usage,
                         onActivate: handleRootSelection)
        case .clipboard:
            ClipboardView(store: clipboard)
                .environmentObject(router)
        }
    }

    private var placeholder: String {
        switch router.current {
        case .root:      return "Search apps and commands…"
        case .clipboard: return "Search clipboard…"
        }
    }

    private var breadcrumb: String? {
        switch router.current {
        case .root: return nil
        case .clipboard: return "Clipboard History"
        }
    }

    private var primaryActionLabel: String {
        switch router.current {
        case .root: return "Open"
        case .clipboard: return "Paste"
        }
    }

    private func handleRootSelection(_ item: CommandItem) {
        usage.record(item.id)
        switch item.kind {
        case .app(let url):
            appIndex.launch(url)
            (NSApp.delegate as? AppDelegate)?.hidePanel()
        case .builtin(let id):
            if id == "clipboard" { router.push(.clipboard) }
        }
    }

    private func performPrimary() {
        // The list/chat/clipboard views handle their own Return via key monitor.
        // This is the footer-click fallback — synthesize Return:
        let src = CGEventSource(stateID: .combinedSessionState)
        CGEvent(keyboardEventSource: src, virtualKey: 0x24, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: src, virtualKey: 0x24, keyDown: false)?.post(tap: .cghidEventTap)
    }
}
