import SwiftUI

/// One fact on Integritet and Om appen: a symbol beside a short paragraph that wraps at every text size. The
/// caller passes the text already localized (`String(localized:)`).
struct MoreInfoRow: View {
    @Environment(\.tona) private var palette
    /// The symbol column grows with Dynamic Type, so the paragraphs stay lined up.
    @ScaledMetric(relativeTo: .body) private var symbolWidth: CGFloat = 28
    let symbol: String
    let text: String

    init(symbol: String, text: String) {
        self.symbol = symbol
        self.text = text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TonaSpace.s) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(palette.accentText)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            Text(text)
                .font(.body)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
