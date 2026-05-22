import AppKit
import SwiftUI

/// A row that shows up in the root list. Either an application or a built-in
/// command (Clipboard History, AI Chat, etc).
struct CommandItem: Identifiable, Hashable {
    enum Kind: Hashable {
        case app(url: URL)
        case builtin(id: String)
    }
    let id: String
    let title: String
    let subtitle: String
    let kind: Kind
    let keywords: [String]

    /// Optional accent for icon when there's no system icon.
    let tint: Color?

    static func == (l: CommandItem, r: CommandItem) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Built-in commands available in the root list.
enum BuiltinCommands {
    static let clipboard = CommandItem(
        id: "builtin.clipboard",
        title: "Clipboard History",
        subtitle: "Browse and paste copied items",
        kind: .builtin(id: "clipboard"),
        keywords: ["clipboard", "history", "paste", "剪切板", "粘贴", "复制"],
        tint: .orange
    )
    static let all: [CommandItem] = [clipboard]
}
