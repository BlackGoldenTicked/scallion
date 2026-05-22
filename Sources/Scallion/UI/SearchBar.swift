import SwiftUI

struct SearchBar: View {
    @Binding var query: String
    let placeholder: String
    let breadcrumb: String?
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var cs

    var body: some View {
        HStack(spacing: 12) {
            if let crumb = breadcrumb {
                BreadcrumbChip(text: crumb)
            }
            TextField(placeholder, text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .regular))
                .focused($focused)
                .onAppear { DispatchQueue.main.async { focused = true } }
        }
        .padding(.horizontal, 14)
    }
}

private struct BreadcrumbChip: View {
    let text: String
    @Environment(\.colorScheme) private var cs
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Theme.accent)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.pillBG(for: cs))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Theme.keyCapStroke(for: cs), lineWidth: 0.5)
        )
    }
}
