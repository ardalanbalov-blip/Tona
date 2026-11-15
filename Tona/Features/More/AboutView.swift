import SwiftUI

/// Mer › Om appen: what Tona is, the three texts the app must show (it does not replace care; when to see the
/// healthcare services; a comfortable level), where the sounds come from, the version and who makes Tona.
struct AboutView: View {
    @Environment(\.tona) private var palette

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TonaSpace.l) {
                intro
                goodToKnow
                sounds
                versionCard
            }
            .padding(.horizontal, TonaSpace.m)
            .padding(.vertical, TonaSpace.l)
        }
        .background(palette.bg.ignoresSafeArea())
        .navigationTitle("Om appen")
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            Text(verbatim: "Tona")
                .font(palette.heading(.largeTitle))
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            Text("Ljud som gör tinnitus lättare att leva med.")
                .font(palette.heading(.title3))
                .foregroundStyle(palette.text)
            Text("Tona spelar ett ljud som är anpassat efter hur din tinnitus låter: ett naturljud och ett brusband runt din egen ton. Det finns lägen för när det tjuter, för att somna och för att fokusera.")
                .font(.body)
                .foregroundStyle(palette.text2)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var goodToKnow: some View {
        VStack(alignment: .leading, spacing: TonaSpace.m) {
            heading("Bra att veta")
            MoreInfoRow(symbol: "stethoscope", text: String(localized: "Tona ersätter inte vård. Har du frågor om din tinnitus eller din hörsel, kontakta vården."))
            MoreInfoRow(symbol: "ear", text: String(localized: "Ny, ensidig eller pulserande tinnitus och plötslig hörselnedsättning ska undersökas av vården. Hör du plötsligt sämre, sök vård så snart du kan."))
            MoreInfoRow(symbol: "speaker.wave.2", text: String(localized: "Håll ljudet på en bekväm nivå. Det ska aldrig kännas obehagligt eller göra ont."))
        }
        .tonaCard()
    }

    /// The sound credits in short form; every recording's title, author and link ships in
    /// Soundscapes/Lab/CREDITS.txt and docs/third-party/MaskingSounds-NOTICE.txt.
    private var sounds: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            heading("Ljuden")
            Text("Naturljuden kommer från Freesound, där de är märkta CC0 1.0, och från Mixkit, enligt Mixkit Sound Effects Free License.")
                .font(.body)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .tonaCard()
    }

    private var versionCard: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            LabeledContent("Version", value: appVersion)
                .foregroundStyle(palette.text)
            Text("Tona görs av Enovira AB.")
                .font(.body)
                .foregroundStyle(palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .tonaCard()
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(palette.heading(.title3))
            .foregroundStyle(palette.text)
            .accessibilityAddTraits(.isHeader)
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = (info?["CFBundleShortVersionString"] as? String) ?? "–"
        let build = (info?["CFBundleVersion"] as? String) ?? "–"
        return "\(version) (\(build))"
    }
}

#Preview {
    NavigationStack { AboutView() }
        .tonaAppearance()
}
