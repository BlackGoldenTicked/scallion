import SwiftUI
import AppKit

struct ClipboardView: View {
    @EnvironmentObject var router: AppRouter
    @ObservedObject var store: ClipboardStore
    @State private var selectedID: UUID?
    @State private var hoverID: UUID?
    /// Materialized filtered list. Updated only when the query or the
    /// underlying entry count changes — NOT on every body render. With
    /// thousands of entries this avoids an O(N) scan per keystroke/hover.
    @State private var filtered: [ClipboardEntry] = []
    @Environment(\.colorScheme) private var cs

    var body: some View {
        HStack(spacing: 0) {
            list
                .frame(width: 320)
            Rectangle()
                .fill(Theme.divider(for: cs))
                .frame(width: 1)
            detail
        }
        .onAppear {
            recomputeFilter()
            selectFirst()
            publishActions()
        }
        .onChange(of: router.query) { _, _ in
            recomputeFilter()
            selectFirst()
            publishActions()
        }
        .onChange(of: store.entries.count) { _, _ in
            recomputeFilter()
        }
        .onChange(of: selectedID) { _, _ in publishActions() }
        .onDisappear { router.currentActions = [] }
        .background(KeyHandler(onUp: select(-1),
                               onDown: select(+1),
                               onReturn: { performPrimary() },
                               onCmdDigit: { n in
                                   let arr = router.currentActions
                                   guard n >= 1, n <= arr.count else { return false }
                                   arr[n - 1].run()
                                   return true
                               },
                               onShortcut: { ev in
                                   for a in router.currentActions {
                                       if let sc = a.shortcut, sc.matches(ev) { a.run(); return true }
                                   }
                                   return false
                               },
                               isEnabled: { !router.showActionPanel }))
    }

    // MARK: List

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { e in rowFor(e) }
                    if filtered.isEmpty {
                        EmptyClipboardState(searching: !router.query.isEmpty)
                            .padding(.top, 60)
                    }
                }
                .padding(.vertical, 4)
            }
            .onChange(of: selectedID) { _, new in
                if let new { proxy.scrollTo(new, anchor: .center) }
            }
        }
    }

    @ViewBuilder
    private func rowFor(_ e: ClipboardEntry) -> some View {
        ClipboardRow(entry: e,
                     isSelected: selectedID == e.id,
                     isHovered: hoverID == e.id)
            .onHover { h in
                hoverID = h ? e.id : (hoverID == e.id ? nil : hoverID)
            }
            .onTapGesture {
                selectedID = e.id
                performPrimary()
            }
            .id(e.id)
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        if let id = selectedID, let entry = filtered.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 14) {
                detailHeader(entry)
                detailBody(entry)
                Spacer(minLength: 0)
                detailMeta(entry)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack {
                Spacer()
                Text("Select a clipboard entry")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func detailHeader(_ e: ClipboardEntry) -> some View {
        HStack(spacing: 10) {
            AppIconView(bundleID: e.sourceBundleID, fallback: payloadIcon(e))
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(e.sourceApp ?? "Unknown source")
                    .font(.system(size: 13, weight: .semibold))
                Text(e.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            TypePill(text: payloadKind(e))
        }
    }

    @ViewBuilder
    private func detailBody(_ e: ClipboardEntry) -> some View {
        switch e.payload {
        case .text(let s):
            LargeTextView(text: s)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.cardBG(for: cs))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Theme.cardStroke(for: cs), lineWidth: 0.5)
                )
                .frame(maxHeight: .infinity)
        case .image(let fn):
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.cardBG(for: cs))
                if let img = NSImage(contentsOf: store.imageURL(for: fn)) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Theme.cardStroke(for: cs), lineWidth: 0.5)
            )
            .frame(maxHeight: .infinity)
        }
    }

    private func detailMeta(_ e: ClipboardEntry) -> some View {
        HStack(spacing: 14) {
            metaItem(label: "Type", value: payloadKind(e))
            metaItem(label: "Size", value: sizeString(e))
            if case .text = e.payload {
                metaItem(label: "Characters", value: "\(charCount(e))")
            }
            Spacer()
        }
        .font(.system(size: 11))
    }

    private func metaItem(label: String, value: String) -> some View {
        HStack(spacing: 5) {
            Text(label.uppercased())
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(.tertiary)
            Text(value)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Helpers

    private func publishActions() {
        guard let id = selectedID,
              let entry = store.entries.first(where: { $0.id == id }) else {
            router.currentActions = []
            return
        }
        var actions: [Action] = []
        actions.append(.init(id: "paste", title: "Paste",
                             icon: "doc.on.clipboard", shortcut: nil, isPrimary: true,
                             run: { performPrimary() }))
        actions.append(.init(id: "copy", title: "Copy",
                             icon: "doc.on.doc",
                             shortcut: .cmd("C", 0x08), isPrimary: false,
                             run: { store.copyToPasteboard(entry) }))
        if entry.kind == .link, case .text(let s) = entry.payload,
           let url = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines)) {
            actions.append(.init(id: "openURL", title: "Open in Browser",
                                 icon: "safari",
                                 shortcut: .cmdShift("O", 0x1F), isPrimary: false,
                                 run: { NSWorkspace.shared.open(url) }))
        }
        actions.append(.init(id: "delete", title: "Delete",
                             icon: "trash",
                             shortcut: .cmdShift("⌫", 0x33), isPrimary: false,
                             run: { store.remove(entry.id) }))
        actions.append(.init(id: "clearAll", title: "Clear All History",
                             icon: "trash.slash",
                             shortcut: nil, isPrimary: false,
                             run: { store.clearAll() }))
        router.currentActions = actions
    }

    private func selectFirst() {
        selectedID = filtered.first?.id
    }

    private func recomputeFilter() {
        let q = router.query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty {
            filtered = store.entries
        } else {
            // Use literal compare with `.caseInsensitive` only; locale-aware
            // matching is significantly slower on large datasets.
            filtered = store.entries.filter {
                $0.preview.range(of: q, options: [.caseInsensitive, .literal]) != nil
            }
        }
    }

    private func select(_ delta: Int) -> () -> Void {
        return {
            let arr = filtered
            guard !arr.isEmpty else { return }
            if let cur = selectedID, let i = arr.firstIndex(where: { $0.id == cur }) {
                let n = max(0, min(arr.count - 1, i + delta))
                selectedID = arr[n].id
            } else {
                selectedID = arr.first?.id
            }
        }
    }

    private func performPrimary() {
        guard let id = selectedID,
              let entry = store.entries.first(where: { $0.id == id }) else { return }
        store.copyToPasteboard(entry)
        if let delegate = NSApp.delegate as? AppDelegate {
            delegate.hidePanelAndRestoreFocus { Pasting.fireCmdV() }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { Pasting.fireCmdV() }
        }
    }

    private func payloadKind(_ e: ClipboardEntry) -> String {
        switch e.kind {
        case .text:  return "Text"
        case .image: return "Image"
        case .link:  return "Link"
        case .color: return "Color"
        }
    }

    private func payloadIcon(_ e: ClipboardEntry) -> String {
        switch e.kind {
        case .text:  return "doc.plaintext"
        case .image: return "photo"
        case .link:  return "link"
        case .color: return "paintpalette"
        }
    }

    private func charCount(_ e: ClipboardEntry) -> Int {
        if case .text(let s) = e.payload { return s.count }
        return 0
    }

    private func sizeString(_ e: ClipboardEntry) -> String {
        switch e.payload {
        case .text(let s):
            return ByteCountFormatter.string(fromByteCount: Int64(s.utf8.count), countStyle: .file)
        case .image(let fn):
            let url = store.imageURL(for: fn)
            if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? Int64 {
                return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
            }
            return "—"
        }
    }
}

// MARK: - Row

private struct ClipboardRow: View {
    let entry: ClipboardEntry
    let isSelected: Bool
    let isHovered: Bool
    @Environment(\.colorScheme) private var cs

    var body: some View {
        HStack(spacing: 9) {
            leadingIcon
                .frame(width: 18, height: 18)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.preview.replacingOccurrences(of: "\n", with: " "))
                    .lineLimit(1)
                    .font(.system(size: 12.5))
                HStack(spacing: 6) {
                    if let app = entry.sourceApp, !app.isEmpty {
                        Text(app).lineLimit(1)
                    }
                    Text("·")
                    Text(relative(entry.createdAt))
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            TypePill(text: payloadKind)
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: Theme.rowCornerRadius, style: .continuous)
                .fill(rowFill)
        )
        .padding(.horizontal, 8)
        .animation(Theme.selectSpring, value: isSelected)
        .animation(.easeOut(duration: 0.10), value: isHovered)
        .contentShape(Rectangle())
    }

    private var rowFill: Color {
        if isSelected { return Theme.selectedBG(for: cs) }
        if isHovered  { return Theme.hoverBG(for: cs) }
        return .clear
    }

    @ViewBuilder
    private var leadingIcon: some View {
        if entry.kind == .color, let c = entry.colorValue {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(nsColor: c))
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5)
            }
        } else {
            AppIconView(bundleID: entry.sourceBundleID, fallback: payloadIcon)
        }
    }

    private var payloadIcon: String {
        switch entry.kind {
        case .text:  return "doc.plaintext"
        case .image: return "photo"
        case .link:  return "link"
        case .color: return "paintpalette"
        }
    }

    private var payloadKind: String {
        switch entry.kind {
        case .text:  return "Text"
        case .image: return "Image"
        case .link:  return "Link"
        case .color: return "Color"
        }
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    private func relative(_ d: Date) -> String {
        Self.relativeFormatter.localizedString(for: d, relativeTo: Date())
    }
}

// MARK: - App icon resolution

private struct AppIconView: View {
    let bundleID: String?
    /// SF Symbol shown when we can't resolve an app icon.
    let fallback: String
    @Environment(\.colorScheme) private var cs

    var body: some View {
        if let img = Self.icon(for: bundleID) {
            Image(nsImage: img)
                .resizable()
                .scaledToFit()
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Theme.pillBG(for: cs))
                Image(systemName: fallback)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static var cache: [String: NSImage] = [:]
    private static func icon(for bundleID: String?) -> NSImage? {
        guard let bid = bundleID, !bid.isEmpty else { return nil }
        if let hit = cache[bid] { return hit }
        let ws = NSWorkspace.shared
        guard let url = ws.urlForApplication(withBundleIdentifier: bid) else { return nil }
        let icon = ws.icon(forFile: url.path)
        icon.size = NSSize(width: 64, height: 64)
        cache[bid] = icon
        return icon
    }
}

// MARK: - Empty state

private struct EmptyClipboardState: View {
    let searching: Bool
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: searching ? "magnifyingglass" : "doc.on.clipboard")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.tertiary)
            Text(searching ? "No matching entries" : "Clipboard history is empty")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            if !searching {
                Text("Copy something and it'll appear here.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// NSTextView-backed text view for the detail panel. TextKit lays out glyphs
/// lazily as the user scrolls, so this stays responsive on payloads SwiftUI's
/// `Text` chokes on (megabytes of code/SQL/logs).
struct LargeTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = false
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.textContainerInset = NSSize(width: 6, height: 8)
        textView.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        textView.textColor = .labelColor
        // Wrap to viewport width; don't grow horizontally.
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.autoresizingMask = [.width]
        textView.string = text
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            textView.string = text
            // Reset scroll to top when switching entries.
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
    }
}

/// Synthesizes ⌘V to paste into the app that owned focus before the panel
/// appeared. Requires Accessibility permission for the first use.
enum Pasting {
    static func fireCmdV() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let cmdDown = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: true) // cmd
        let vDown   = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: true) // v
        let vUp     = CGEvent(keyboardEventSource: src, virtualKey: 0x09, keyDown: false)
        let cmdUp   = CGEvent(keyboardEventSource: src, virtualKey: 0x37, keyDown: false)
        cmdDown?.flags = .maskCommand
        vDown?.flags = .maskCommand
        vUp?.flags = .maskCommand
        cmdDown?.post(tap: .cghidEventTap)
        vDown?.post(tap: .cghidEventTap)
        vUp?.post(tap: .cghidEventTap)
        cmdUp?.post(tap: .cghidEventTap)
    }
}
