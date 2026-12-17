// Kopierad (utdrag) från Misoki: Misoki/DesignSystem/MisokiTheme.swift @ 2c4107c7
import SwiftUI
import UIKit

/// Light, dark or whatever iOS uses, chosen under Mer › Utseende.
enum TonaAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let key = "tona.appearance"

    var id: Self { self }

    var title: String {
        switch self {
        case .system: return String(localized: "Automatiskt")
        case .light: return String(localized: "Ljust")
        case .dark: return String(localized: "Mörkt")
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Tona's one palette: a deep blue-green accent on warm neutral paper, in a
/// light and a dark variant. The colours resolve per trait, so a view only
/// reads the palette from the environment and follows light/dark on its own.
struct TonaPalette {
    /// Page background.
    let bg: Color
    /// Cards and list rows.
    let surface: Color
    /// Unselected chips and pressed rows, one step above surface.
    let raised: Color
    let hairline: Color
    let text: Color
    let text2: Color
    /// Hints and inactive marks. Not for body text.
    let text3: Color
    let accent: Color
    /// Accent used as text or icon on the page background.
    let accentText: Color
    /// Text on an accent fill.
    let onAccent: Color
    let accentSoft: Color
    let accentFaint: Color
    /// The main button: the accent, filled.
    let action: Color
    let onAction: Color
    let success: Color
    let warning: Color
    let danger: Color

    /// Headings in a soft serif (New York), body text in the system sans.
    /// A fixed size that does not follow Dynamic Type; prefer `heading(_:)`.
    func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .serif)
    }

    static let standard = TonaPalette(
        bg: Color(light: 0xF4F1EA, dark: 0x141311),
        surface: Color(light: 0xFCFAF6, dark: 0x1D1C1A),
        raised: Color(light: 0xE8E4DA, dark: 0x282624),
        hairline: Color(light: 0x1D2422, dark: 0xEEEAE2, alpha: 0.13),
        text: Color(light: 0x1D2422, dark: 0xEEEAE2),
        text2: Color(light: 0x56625F, dark: 0xA9A69E),
        text3: Color(light: 0x7A8380, dark: 0x7B7871),
        accent: Color(light: 0x1F6F6B, dark: 0x6FBFB4),
        accentText: Color(light: 0x1A615D, dark: 0x86CFC4),
        onAccent: Color(light: 0xFFFFFF, dark: 0x0F1413),
        accentSoft: Color(light: 0x1F6F6B, dark: 0x6FBFB4, alpha: 0.16),
        accentFaint: Color(light: 0x1F6F6B, dark: 0x6FBFB4, alpha: 0.08),
        action: Color(light: 0x1F6F6B, dark: 0x6FBFB4),
        onAction: Color(light: 0xFFFFFF, dark: 0x0F1413),
        success: Color(light: 0x3D7A55, dark: 0x8CC49C),
        warning: Color(light: 0x94621F, dark: 0xD9A866),
        danger: Color(light: 0xB0413E, dark: 0xE88A7F)
    )
}

private struct TonaPaletteKey: EnvironmentKey {
    static let defaultValue = TonaPalette.standard
}

extension EnvironmentValues {
    var tona: TonaPalette {
        get { self[TonaPaletteKey.self] }
        set { self[TonaPaletteKey.self] = newValue }
    }
}

/// Applied once at the app root: the palette, tint and light/dark.
/// Light/dark is set on the windows rather than with preferredColorScheme,
/// which does not reliably return to the system setting once overridden.
private struct TonaAppearanceRoot: ViewModifier {
    @AppStorage(TonaAppearance.key) private var appearance = TonaAppearance.system

    func body(content: Content) -> some View {
        content
            .environment(\.tona, TonaPalette.standard)
            .tint(TonaPalette.standard.accent)
            .onChange(of: appearance, initial: true) { _, value in
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    for window in scene.windows { window.overrideUserInterfaceStyle = value.interfaceStyle }
                }
            }
    }
}

private struct TonaListBackground: ViewModifier {
    @Environment(\.tona) private var palette

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(palette.bg)
    }
}

private struct TonaRowBackground: ViewModifier {
    @Environment(\.tona) private var palette

    func body(content: Content) -> some View {
        content.listRowBackground(palette.surface)
    }
}

private struct TonaSecondaryText: ViewModifier {
    @Environment(\.tona) private var palette

    func body(content: Content) -> some View {
        content.foregroundStyle(palette.text2)
    }
}

extension View {
    func tonaAppearance() -> some View { modifier(TonaAppearanceRoot()) }
    /// A list or form on the palette's page colour instead of system grey.
    func tonaListBackground() -> some View { modifier(TonaListBackground()) }
    /// Rows on the palette's surface. Apply to sections, or to a Group of them.
    func tonaRows() -> some View { modifier(TonaRowBackground()) }
    func tonaSecondaryText() -> some View { modifier(TonaSecondaryText()) }
}

private extension Color {
    init(light: UInt32, dark: UInt32, alpha: CGFloat = 1) {
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light, alpha: alpha)
        })
    }
}

private extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: alpha)
    }
}
