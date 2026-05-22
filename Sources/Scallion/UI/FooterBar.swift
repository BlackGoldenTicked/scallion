import SwiftUI

struct FooterBar: View {
    let primaryLabel: String
    let hasActions: Bool
    let onPrimary: () -> Void
    let onToggleActions: () -> Void
    @Environment(\.colorScheme) private var cs

    var body: some View {
        HStack(spacing: 12) {
            BrandMark()

            Spacer()

            FooterButton(label: primaryLabel, action: onPrimary) {
                KeyCap(text: "↩")
            }

            if hasActions {
                Rectangle()
                    .fill(Theme.divider(for: cs))
                    .frame(width: 1, height: 16)

                FooterButton(label: "Actions", action: onToggleActions) {
                    HStack(spacing: 3) {
                        KeyCap(text: "⌘")
                        KeyCap(text: "K")
                    }
                }
            }
        }
        .padding(.horizontal, 14)
    }
}

private struct BrandMark: View {
    var body: some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 1.00, green: 0.42, blue: 0.36),
                                              Color(red: 0.95, green: 0.27, blue: 0.23)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 14, height: 14)
                .overlay(
                    Text("Q")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                )
            Text("Scallion")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

private struct FooterButton<Trailing: View>: View {
    let label: String
    let action: () -> Void
    @ViewBuilder var trailing: () -> Trailing
    @State private var hover = false
    @Environment(\.colorScheme) private var cs

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                trailing()
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hover ? Theme.hoverBG(for: cs) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.10), value: hover)
    }
}

struct KeyCap: View {
    let text: String
    @Environment(\.colorScheme) private var cs
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.keyCapFG(for: cs))
            .frame(minWidth: 17, minHeight: 17)
            .padding(.horizontal, 3)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Theme.keyCapBG(for: cs))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Theme.keyCapStroke(for: cs), lineWidth: 0.5)
            )
    }
}
