import SwiftUI
import AppKit

/// A grouping shown as a labeled section in the root list.
private struct ResultSection: Identifiable {
    let id: String
    let title: String
    let items: [CommandItem]
}

/// The mixed-results view shown at the root level.
struct RootListView: View {
    @ObservedObject var appIndex: AppIndex
    @ObservedObject var clipboard: ClipboardStore
    @ObservedObject var usage: UsageTracker
    @EnvironmentObject var router: AppRouter
    @State private var selectedID: String?
    @State private var hoverID: String?
    let onActivate: (CommandItem) -> Void

    private var sections: [ResultSection] {
        let q = router.query.trimmingCharacters(in: .whitespaces)

        if q.isEmpty {
            let scored = appIndex.apps.map { ($0, usage.score(for: $0.id)) }
            let used   = scored.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.map { $0.0 }
            let unused = scored.filter { $0.1 == 0 }
                .map { $0.0 }
                .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            var out: [ResultSection] = []
            if !used.isEmpty {
                out.append(.init(id: "suggestions", title: "Suggestions", items: used))
            }
            if !unused.isEmpty {
                out.append(.init(id: "applications", title: "Applications", items: unused))
            }
            return out
        }

        let pool = BuiltinCommands.all + appIndex.apps
        let scored = pool.compactMap { item -> (Int, CommandItem)? in
            let fields = [item.title] + item.keywords
            guard let fuzzy = Fuzzy.best(fields, pattern: q) else { return nil }
            let total = fuzzy * 10 + min(usage.score(for: item.id), 150)
            return (total, item)
        }
        let ranked = scored.sorted { $0.0 > $1.0 }.map { $0.1 }

        let cmds = ranked.filter { if case .builtin = $0.kind { return true } else { return false } }
        let apps = ranked.filter { if case .app    = $0.kind { return true } else { return false } }
        var out: [ResultSection] = []
        if !cmds.isEmpty { out.append(.init(id: "commands",     title: "Commands",     items: cmds)) }
        if !apps.isEmpty { out.append(.init(id: "applications", title: "Applications", items: apps)) }
        return out
    }

    private var flatResults: [CommandItem] { sections.flatMap { $0.items } }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(sections) { section in
                        SectionHeader(title: section.title)
                        ForEach(section.items) { item in
                            RowView(item: item,
                                    isSelected: selectedID == item.id,
                                    isHovered: hoverID == item.id,
                                    appIndex: appIndex)
                                .id(item.id)
                                .contentShape(Rectangle())
                                .onHover { hovering in
                                    hoverID = hovering ? item.id : (hoverID == item.id ? nil : hoverID)
                                }
                                .onTapGesture {
                                    selectedID = item.id
                                    onActivate(item)
                                }
                        }
                    }
                    if flatResults.isEmpty {
                        Text("No results")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                    }
                }
                .padding(.vertical, 4)
            }
            .onAppear {
                ensureSelection()
                publishActions()
            }
            .onChange(of: router.query) { _, _ in
                ensureSelection()
                if let first = flatResults.first {
                    proxy.scrollTo(first.id, anchor: .top)
                }
                publishActions()
            }
            .onChange(of: selectedID) { _, new in
                if let new { proxy.scrollTo(new, anchor: .center) }
                publishActions()
            }
            .background(KeyHandler(
                onUp: move(-1),
                onDown: move(+1),
                onReturn: activate,
                onCmdDigit: runNthAction,
                onShortcut: matchAndRunActionShortcut,
                isEnabled: { !router.showActionPanel }
            ))
        }
    }

    private var selectedItem: CommandItem? {
        guard let id = selectedID else { return nil }
        return flatResults.first(where: { $0.id == id })
    }

    private func publishActions() {
        guard let item = selectedItem else {
            router.currentActions = []
            return
        }
        var actions: [Action] = []
        switch item.kind {
        case .app(let url):
            let name = url.deletingPathExtension().lastPathComponent
            let bid = Bundle(url: url)?.bundleIdentifier
            let running: NSRunningApplication? = bid.flatMap { id in
                NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == id }
            }
            actions.append(.init(id: "open", title: running != nil ? "Activate" : "Open",
                                 icon: "play.fill",
                                 shortcut: nil, isPrimary: true,
                                 run: { appIndex.launch(url)
                                        (NSApp.delegate as? AppDelegate)?.hidePanel() }))
            actions.append(.init(id: "reveal", title: "Show in Finder", icon: "folder",
                                 shortcut: .cmdShift("R", 0x0F), isPrimary: false,
                                 run: { NSWorkspace.shared.activateFileViewerSelecting([url])
                                        (NSApp.delegate as? AppDelegate)?.hidePanel() }))
            actions.append(.init(id: "copyName", title: "Copy Name", icon: "textformat",
                                 shortcut: .cmdShift(",", 0x2B), isPrimary: false,
                                 run: { NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(name, forType: .string) }))
            actions.append(.init(id: "copyPath", title: "Copy Path", icon: "doc.on.doc",
                                 shortcut: .cmdShift(".", 0x2F), isPrimary: false,
                                 run: { NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(url.path, forType: .string) }))
            if let running {
                actions.append(.init(id: "quit", title: "Quit Application",
                                     icon: "power",
                                     shortcut: .cmdShift("Q", 0x0C), isPrimary: false,
                                     run: { running.terminate()
                                            (NSApp.delegate as? AppDelegate)?.hidePanel() }))
            }
        case .builtin:
            actions.append(.init(id: "open", title: "Open", icon: "arrow.right",
                                 shortcut: nil, isPrimary: true,
                                 run: { onActivate(item) }))
        }
        router.currentActions = actions
    }

    private func ensureSelection() {
        if let cur = selectedID, flatResults.contains(where: { $0.id == cur }) { return }
        selectedID = flatResults.first?.id
    }

    private func move(_ delta: Int) -> () -> Void {
        return {
            let arr = flatResults
            guard !arr.isEmpty else { return }
            if let cur = selectedID, let i = arr.firstIndex(where: { $0.id == cur }) {
                let n = max(0, min(arr.count - 1, i + delta))
                selectedID = arr[n].id
            } else {
                selectedID = arr.first?.id
            }
        }
    }

    private func activate() {
        guard let id = selectedID, let item = flatResults.first(where: { $0.id == id }) else { return }
        onActivate(item)
    }

    private func runNthAction(_ n: Int) -> Bool {
        let arr = router.currentActions
        guard n >= 1, n <= arr.count else { return false }
        arr[n - 1].run()
        return true
    }

    private func matchAndRunActionShortcut(_ ev: NSEvent) -> Bool {
        for a in router.currentActions {
            if let sc = a.shortcut, sc.matches(ev) {
                a.run()
                return true
            }
        }
        return false
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    @Environment(\.colorScheme) private var cs
    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(Theme.sectionHeaderFG(for: cs))
            .padding(.horizontal, Theme.rowHInset + 6)
            .padding(.top, 6)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Row

private struct RowView: View {
    let item: CommandItem
    let isSelected: Bool
    let isHovered: Bool
    let appIndex: AppIndex
    @Environment(\.colorScheme) private var cs

    var body: some View {
        HStack(spacing: 10) {
            iconView
                .frame(width: Theme.rowIconSize, height: Theme.rowIconSize)
                .clipShape(RoundedRectangle(cornerRadius: Theme.iconCornerRadius, style: .continuous))

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(item.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            TypePill(text: badgeText)
        }
        .padding(.horizontal, 10)
        .frame(height: Theme.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: Theme.rowCornerRadius, style: .continuous)
                .fill(rowFill)
        )
        .padding(.horizontal, Theme.rowHInset)
        .contentShape(Rectangle())
        .animation(Theme.selectSpring, value: isSelected)
        .animation(.easeOut(duration: 0.10), value: isHovered)
    }

    private var rowFill: Color {
        if isSelected { return Theme.selectedBG(for: cs) }
        if isHovered  { return Theme.hoverBG(for: cs) }
        return .clear
    }

    @ViewBuilder
    private var iconView: some View {
        switch item.kind {
        case .app(let url):
            Image(nsImage: appIndex.icon(for: url))
                .resizable()
                .scaledToFit()
        case .builtin:
            ZStack {
                RoundedRectangle(cornerRadius: Theme.iconCornerRadius, style: .continuous)
                    .fill((item.tint ?? .gray).opacity(0.22))
                Image(systemName: builtinIcon)
                    .foregroundStyle(item.tint ?? .gray)
                    .font(.system(size: 14, weight: .semibold))
            }
        }
    }

    private var builtinIcon: String {
        switch item.id {
        case "builtin.clipboard": return "doc.on.clipboard"
        case "builtin.ai":        return "sparkles"
        case "builtin.settings":  return "gearshape"
        default:                  return "command"
        }
    }

    private var badgeText: String {
        switch item.kind {
        case .app:     return "Application"
        case .builtin: return "Command"
        }
    }
}

/// Small rounded pill used as a kind tag on the right side of a row.
struct TypePill: View {
    let text: String
    @Environment(\.colorScheme) private var cs
    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Theme.pillBG(for: cs))
            )
    }
}
