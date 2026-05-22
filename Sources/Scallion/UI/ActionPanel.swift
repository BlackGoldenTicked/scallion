import SwiftUI
import AppKit

/// ⌘K secondary action panel. Renders as a popover anchored to the
/// bottom-right of the main panel, just like Raycast.
struct ActionPanel: View {
    let actions: [Action]
    let onDismiss: () -> Void
    @State private var query: String = ""
    @State private var selectedID: String?
    @State private var hoverID: String?
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var cs

    private var filtered: [Action] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return actions }
        return actions.compactMap { a -> (Int, Action)? in
            guard let s = Fuzzy.score(a.title, pattern: q) else { return nil }
            return (s, a)
        }
        .sorted { $0.0 > $1.0 }
        .map { $0.1 }
    }

    var body: some View {
        VStack(spacing: 0) {
            list

            Rectangle()
                .fill(Theme.divider(for: cs))
                .frame(height: 1)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 11))
                TextField("Search for actions…", text: $query)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .font(.system(size: 12))
                    .onSubmit(run)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: 320, height: 300)
        .background(
            ZStack {
                VisualEffect(material: .menu, blending: .behindWindow)
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(cs == .dark ? 0.10 : 0.06), lineWidth: 1)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.36), radius: 18, x: 0, y: 8)
        .onAppear {
            selectedID = filtered.first?.id
            DispatchQueue.main.async { focused = true }
        }
        .onChange(of: query) { _, _ in
            selectedID = filtered.first?.id
        }
        .background(KeyHandler(
            onUp: { move(-1) },
            onDown: { move(+1) },
            onReturn: run,
            onCmdDigit: { n in
                let arr = filtered
                guard n >= 1, n <= arr.count else { return false }
                onDismiss()
                let a = arr[n - 1]
                DispatchQueue.main.async { a.run() }
                return true
            }
        ))
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "Actions")
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, a in
                        ActionRow(action: a,
                                  hintIndex: idx < 9 ? idx + 1 : nil,
                                  isSelected: selectedID == a.id,
                                  isHovered: hoverID == a.id)
                            .id(a.id)
                            .onHover { h in
                                hoverID = h ? a.id : (hoverID == a.id ? nil : hoverID)
                            }
                            .onTapGesture {
                                selectedID = a.id
                                run()
                            }
                    }
                    if filtered.isEmpty {
                        Text("No actions")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                }
                .padding(.bottom, 6)
            }
            .onChange(of: selectedID) { _, new in
                if let new { proxy.scrollTo(new, anchor: .center) }
            }
        }
    }

    private func move(_ delta: Int) {
        let arr = filtered
        guard !arr.isEmpty else { return }
        if let cur = selectedID, let i = arr.firstIndex(where: { $0.id == cur }) {
            selectedID = arr[max(0, min(arr.count - 1, i + delta))].id
        } else {
            selectedID = arr.first?.id
        }
    }

    private func run() {
        guard let id = selectedID,
              let a = actions.first(where: { $0.id == id }) else { return }
        onDismiss()
        DispatchQueue.main.async { a.run() }
    }
}

private struct ActionRow: View {
    let action: Action
    let hintIndex: Int?
    let isSelected: Bool
    let isHovered: Bool
    @Environment(\.colorScheme) private var cs

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: action.icon)
                .frame(width: 16)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Text(action.title)
                .font(.system(size: 12))
                .lineLimit(1)
            Spacer()
            if let sc = action.shortcut {
                ShortcutChips(shortcut: sc)
            } else if action.isPrimary {
                ShortcutChips(shortcut: .init(modifiers: [], key: "↩", keyCode: 36,
                                              needsCommand: false, needsShift: false, needsOption: false))
            } else if let n = hintIndex {
                ShortcutChips(shortcut: .init(modifiers: [.cmd], key: "\(n)", keyCode: 0,
                                              needsCommand: true, needsShift: false, needsOption: false))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(rowFill)
        )
        .padding(.horizontal, 6)
        .animation(Theme.selectSpring, value: isSelected)
        .animation(.easeOut(duration: 0.10), value: isHovered)
        .contentShape(Rectangle())
    }

    private var rowFill: Color {
        if isSelected { return Theme.selectedBG(for: cs) }
        if isHovered  { return Theme.hoverBG(for: cs) }
        return .clear
    }
}

struct ShortcutChips: View {
    let shortcut: KeyShortcut
    var body: some View {
        HStack(spacing: 3) {
            ForEach(shortcut.modifiers, id: \.rawValue) { m in
                KeyCap(text: m.rawValue)
            }
            KeyCap(text: shortcut.key)
        }
    }
}

/// NSVisualEffectView passthrough so the popover inherits the system blur.
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blending: NSVisualEffectView.BlendingMode
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blending
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blending
    }
}
