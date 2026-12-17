import SwiftUI

/// Mer › Tidigare matchningar: every saved matching, newest first, with its date, kind, pitch and ear. Matcha
/// om adds a new one and keeps the earlier ones; Ditt ljud follows the newest. Nothing here is a hearing
/// measurement, so the level is not shown.
struct MatchHistoryView: View {
    @Environment(\.tona) private var palette
    @Environment(ProfileStore.self) private var profileStore

    init() {}

    var body: some View {
        List {
            Section {
                if profileStore.profiles.isEmpty {
                    Text("Ingen sparad matchning än. Tills du matchar spelar Tona ett brett standardljud.")
                        .foregroundStyle(palette.text2)
                } else {
                    ForEach(Array(profileStore.profiles.reversed())) { profile in
                        row(profile, inUse: profile.id == profileStore.latest?.id)
                    }
                }
            } footer: {
                Text("Matcha om lägger till en ny matchning och behåller de tidigare. Ditt ljud följer den senaste.")
            }
            .tonaRows()
        }
        .tonaListBackground()
        .navigationTitle("Tidigare matchningar")
    }

    private func row(_ profile: TinnitusProfile, inUse: Bool) -> some View {
        VStack(alignment: .leading, spacing: TonaSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: TonaSpace.xs) {
                Text(profile.date.formatted(date: .long, time: .shortened))
                    .font(.headline)
                    .foregroundStyle(palette.text)
                Spacer(minLength: 0)
                if inUse {
                    Text("Används nu")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.accentText)
                }
            }
            Text(details(profile))
                .font(.subheadline)
                .foregroundStyle(palette.text2)
        }
        .padding(.vertical, TonaSpace.xxs)
        .accessibilityElement(children: .combine)
    }

    /// "Brus · 4 kHz · Båda öronen": kind, pitch and ear, written as Hem writes them (Sus "från 4 kHz").
    private func details(_ profile: TinnitusProfile) -> String {
        HomeFormat.profileDetails(profile.sanitized)
    }
}

#Preview {
    NavigationStack { MatchHistoryView() }
        .environment(TonaCommands.shared.profiles)
        .tonaAppearance()
}
