import SwiftUI

/// Mer: Matcha om and the earlier matchings, the subscription (Tona Plus), language and appearance, Integritet and
/// Om appen. RootView puts it in Mer's NavigationStack, where the rows push their pages.
struct MoreView: View {
    @Environment(ProfileStore.self) private var profileStore
    @Environment(TonaPlusStore.self) private var plus
    @AppStorage(TonaAppearance.key) private var appearance = TonaAppearance.system
    /// The language chosen in Tona, read each time Mer shows; nil follows the phone.
    @State private var appLanguage: AppLanguage.Choice? = nil
    @State private var rematching = false

    init() {}

    var body: some View {
        List {
            Group {
                matchingSection
                TonaPlusSection()
                settingsSection
                aboutSection
            }
            .tonaRows()
        }
        .tonaListBackground()
        .navigationTitle("Mer")
        .task { appLanguage = AppLanguage().current }
        // Matcha om adds a new profile and keeps the earlier ones; the flow ends with Ditt ljud.
        .fullScreenCover(isPresented: $rematching) {
            MatchingFlowView(isFirstRun: false, onFinish: { rematching = false })
        }
        // A cover sits above RootView's paywall overlay: when Tona Plus ends while Matcha om is open (a refund,
        // or an expiry seen on return to the front), Matcha om closes so the paywall is what shows. Closing it
        // stops its sound (`MatchingFlowView`'s onDisappear).
        .onChange(of: plus.needsPaywall) { _, needs in
            if needs { rematching = false }
        }
    }

    private var matchingSection: some View {
        Section {
            Button { rematching = true } label: {
                Label("Matcha om", systemImage: "slider.horizontal.3")
            }
            .accessibilityHint("Lägger till en ny matchning. De tidigare sparas.")
            .accessibilityIdentifier("more.rematch")
            NavigationLink {
                MatchHistoryView()
            } label: {
                LabeledContent {
                    Text(profileStore.profiles.count, format: .number)
                } label: {
                    Label("Tidigare matchningar", systemImage: "clock.arrow.circlepath")
                }
            }
            .accessibilityIdentifier("more.history")
        } header: {
            Text("Matchning")
        } footer: {
            if profileStore.latest == nil {
                Text("Tills du matchar din ton spelar Tona ett brett standardljud.")
            } else {
                Text("Ditt ljud följer din senaste matchning.")
            }
        }
    }

    private var settingsSection: some View {
        Section {
            // The value is the choice, which applies the next time Tona starts.
            NavigationLink {
                MoreLanguageView(choice: $appLanguage)
            } label: {
                LabeledContent {
                    Text(appLanguage?.nativeName ?? String(localized: "Samma som telefonen"))
                } label: {
                    Label("Språk", systemImage: "globe")
                }
            }
            .accessibilityIdentifier("more.language")
            Picker(selection: $appearance) {
                ForEach(TonaAppearance.allCases) { option in
                    Text(option.title).tag(option)
                }
            } label: {
                Label("Utseende", systemImage: "circle.lefthalf.filled")
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("more.appearance")
        } header: {
            Text("Inställningar")
        } footer: {
            Text("Automatiskt: Tona följer iPhonens inställning för ljust och mörkt.")
        }
    }

    private var aboutSection: some View {
        Section {
            NavigationLink {
                PrivacyView()
            } label: {
                Label("Integritet", systemImage: "hand.raised")
            }
            .accessibilityIdentifier("more.privacy")
            NavigationLink {
                AboutView()
            } label: {
                Label("Om appen", systemImage: "info.circle")
            }
            .accessibilityIdentifier("more.about")
        }
    }
}

#Preview {
    NavigationStack { MoreView() }
        .environment(TonaCommands.shared.session)
        .environment(TonaCommands.shared.profiles)
        .environment(TonaPlusStore())
        .tonaAppearance()
}
