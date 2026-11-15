// Kopierad från Misoki: Misoki/DesignSystem/MisokiComponents.swift @ 2c4107c7
import SwiftUI

/// Shared measures for every screen: spacing, radii and a serif heading
/// scale on iOS text styles, so headings follow Dynamic Type.
enum TonaSpace {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
}

enum TonaRadius {
    /// Buttons, segmented controls and fields.
    static let control: CGFloat = 12
    /// Cards and sheets.
    static let card: CGFloat = 20
}

extension TonaPalette {
    /// A serif heading at an iOS text style; scales with Dynamic Type, unlike `display(_:)`.
    func heading(_ textStyle: Font.TextStyle) -> Font {
        .system(textStyle, design: .serif, weight: .medium)
    }
}

/// A card: surface fill, hairline edge and the card radius.
struct TonaCardModifier: ViewModifier {
    @Environment(\.tona) private var palette
    var padding: CGFloat = TonaSpace.m

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: TonaRadius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: TonaRadius.card, style: .continuous).strokeBorder(palette.hairline))
    }
}

extension View {
    func tonaCard(padding: CGFloat = TonaSpace.m) -> some View {
        modifier(TonaCardModifier(padding: padding))
    }
}

/// A capsule chip: an SF Symbol and one or two words, without an action, so a
/// Menu or a Button with its own accessibility wraps it. `selected` uses the
/// accent; `warning` draws it in the warning colour, for example Anslut hörlurar.
struct TonaChipLabel: View {
    @Environment(\.tona) private var palette
    let title: String
    let symbol: String
    var selected = false
    var warning = false

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .foregroundStyle(warning ? palette.warning : (selected ? palette.accentText : palette.text))
            .background(Capsule().fill(selected ? palette.accentFaint : palette.surface))
            .overlay(Capsule().strokeBorder(warning ? palette.warning.opacity(0.6) : (selected ? palette.accent : palette.hairline)))
            .contentShape(Capsule())
    }
}

/// Chips that wrap onto as many rows as they need, so every chip is always
/// whole on screen. A chip wider than the row gets the row's width, and its
/// title then truncates.
struct TonaFlow: Layout {
    var spacing: CGFloat = TonaSpace.xs
    var lineSpacing: CGFloat = TonaSpace.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(subviews, width: bounds.width).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    /// Left to right, a new row whenever the next chip would pass the width.
    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if width.isFinite && size.width > width {
                size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
                size.width = min(size.width, width)
            }
            if x > 0 && width.isFinite && x + size.width > width {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: widest, height: frames.isEmpty ? 0 : y + rowHeight), frames)
    }
}

/// The tab bar across the whole width, in place of iOS 26's floating bar. The
/// host keeps the system bar hidden and sets this one under its pages with
/// `.safeAreaInset(edge: .bottom, spacing: 0)`: equal widths, its surface
/// reaching the bottom edge under the home indicator, a hairline on top, the
/// chosen tab in the accent.
struct TonaTabBar: View {
    struct Item: Identifiable {
        let id: Int
        let title: String
        let symbol: String
        let selectedSymbol: String
        let identifier: String
    }

    @Environment(\.tona) private var palette
    @Binding var selection: Int
    let items: [Item]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let chosen = selection == item.id
                Button { selection = item.id } label: {
                    VStack(spacing: 3) {
                        Image(systemName: chosen ? item.selectedSymbol : item.symbol)
                            .font(.system(size: 21, weight: .medium))
                            .frame(height: 26)
                        Text(item.title)
                            .font(.caption2.weight(chosen ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 49)
                    .foregroundStyle(chosen ? palette.accentText : palette.text2)
                    .contentShape(Rectangle())
                    // A fixed height like the system bar's; the largest sizes use the large content viewer instead.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .buttonStyle(.plain)
                .accessibilityShowsLargeContentViewer {
                    Label(item.title, systemImage: item.selectedSymbol)
                }
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier(item.identifier)
            }
        }
        .padding(.top, 6)
        .padding(.horizontal, TonaSpace.xs)
        .frame(maxWidth: .infinity)
        // VoiceOver reads the items as tabs ("flik, 1 av 3"), as on the system bar.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .background(palette.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(palette.hairline).frame(height: 0.5) }
        .sensoryFeedback(.selection, trigger: selection)
    }
}
