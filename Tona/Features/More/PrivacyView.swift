import SwiftUI
import UIKit

/// Mer › Integritet: what Tona keeps and what it never does, in plain words. Nothing leaves the phone: no
/// account, no server; the microphone only measures how loud the room is; the diary (health data in the GDPR
/// sense) is kept on the phone, never with us, and Tona never sends it. Like the profiles it is part of the
/// phone's own iCloud backup, so neither row says "bara på telefonen".
struct PrivacyView: View {
    @Environment(\.tona) private var palette

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TonaSpace.l) {
                Text("Ingenting lämnar telefonen")
                    .font(palette.heading(.title2))
                    .foregroundStyle(palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: TonaSpace.m) {
                    MoreInfoRow(symbol: "iphone", text: String(localized: "Tona har inget konto och ingen server. Inga uppgifter om dig samlas in."))
                    MoreInfoRow(symbol: "mic", text: String(localized: "Mikrofonen mäter bara hur högt det är i rummet, så att Följ rummet kan anpassa ljudet. Inget ljud spelas in, sparas eller skickas."))
                    MoreInfoRow(symbol: "headphones", text: String(localized: "Naturlig rymd använder hörlurarnas rörelsesensorer för att hålla ljudbilden stilla när du vrider på huvudet. Inget sparas eller skickas."))
                    MoreInfoRow(symbol: "lock", text: String(localized: "Dina matchningar och inställningar sparas på telefonen, aldrig hos oss. Tar du bort appen raderas de."))
                    MoreInfoRow(symbol: "book", text: String(localized: "Dagboken, med dina skattningar, anteckningar och nätter med ljud, sparas på telefonen, aldrig hos oss. Tona skickar den aldrig. Tar du bort appen raderas den."))
                    MoreInfoRow(symbol: "ladybug", text: String(localized: "Kraschrapporter kommer bara via Apple, och bara om du har valt att dela dem med apputvecklare."))
                }
                .tonaCard()
                VStack(alignment: .leading, spacing: TonaSpace.xs) {
                    Text("Utan mikrofonen fungerar allt utom Följ rummet. Du kan ändra det när du vill i Inställningar.")
                        .font(.body)
                        .foregroundStyle(palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Öppna Inställningar") { openSettings() }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.accentText)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("more.privacy.settings")
                }
                .tonaCard()
            }
            .padding(.horizontal, TonaSpace.m)
            .padding(.vertical, TonaSpace.l)
        }
        .background(palette.bg.ignoresSafeArea())
        .navigationTitle("Integritet")
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

#Preview {
    NavigationStack { PrivacyView() }
        .tonaAppearance()
}
