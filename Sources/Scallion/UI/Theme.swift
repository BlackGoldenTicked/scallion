import SwiftUI

/// Centralized visual tokens.
enum Theme {
    // Window
    static let windowCornerRadius: CGFloat = 14

    // Rows
    static let rowCornerRadius: CGFloat = 8
    static let iconCornerRadius: CGFloat = 6
    static let rowHeight: CGFloat = 36
    static let rowIconSize: CGFloat = 22
    static let rowHInset: CGFloat = 8         // outer horizontal margin of the row's selection box

    // Layout
    static let footerHeight: CGFloat = 36
    static let searchHeight: CGFloat = 46
    static let sectionHeaderHeight: CGFloat = 22

    // Legacy (kept for callers)
    static let cornerRadius: CGFloat = rowCornerRadius

    // Colors
    static let accent  = Color(nsColor: .controlAccentColor)
    static let bgDim   = Color.white.opacity(0.04)
    static let bgHi    = Color.white.opacity(0.10)
    static let stroke  = Color.white.opacity(0.08)
    static let textPri = Color.primary
    static let textSec = Color.secondary

    /// Adaptive surfaces.
    static func surface(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.04)
    }
    static func surfaceStrong(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07)
    }

    /// Subtle selection — Raycast uses a low-opacity neutral, NOT a saturated accent.
    static func selectedBG(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.075)
    }
    static func hoverBG(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.035)
    }
    static func selectedFG(for cs: ColorScheme) -> Color { .primary }
    static func subtitleFG(selected _: Bool, cs _: ColorScheme) -> Color { .secondary }

    /// Section header text ("SUGGESTIONS", "APPLICATIONS"…)
    static func sectionHeaderFG(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.45) : Color.black.opacity(0.50)
    }

    /// KeyCap pill bg (Raycast's chips: subtle filled + thin stroke).
    static func keyCapBG(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }
    static func keyCapStroke(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.06)
    }
    static func keyCapFG(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.78) : Color.black.opacity(0.70)
    }

    /// Type pill (Application / Command / Image / Text…)
    static func pillBG(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05)
    }

    /// Inset content card (clipboard preview body, etc.)
    static func cardBG(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.black.opacity(0.18) : Color.black.opacity(0.04)
    }
    static func cardStroke(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.05)
    }

    static func divider(for cs: ColorScheme) -> Color {
        cs == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.07)
    }

    // Animations
    static let selectSpring: Animation = .spring(response: 0.22, dampingFraction: 0.85)
    static let panelSpring: Animation  = .spring(response: 0.28, dampingFraction: 0.86)
}

extension Color {
    static let qbBackground = Color(nsColor: .windowBackgroundColor)
}
