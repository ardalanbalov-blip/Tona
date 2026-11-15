// Mönster från Misoki: Misoki/Features/Home/HomeRootView.swift @ 2c4107c7
import SwiftUI

/// The app's root view. For now a calm start screen in Tona's palette; the
/// first-run flow (onboarding, matching, the paywall) and the tabs take its
/// place later.
struct RootView: View {
    @Environment(\.tona) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Environment(TonaPlusStore.self) private var plus

    var body: some View {
        ZStack {
            palette.bg.ignoresSafeArea()
            VStack(spacing: TonaSpace.s) {
                Image(systemName: "waveform")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(palette.accentText)
                    .accessibilityHidden(true)
                Text(verbatim: "Tona")
                    .font(palette.heading(.largeTitle))
                    .foregroundStyle(palette.text)
                Text("Ljud för tinnitus")
                    .font(.body)
                    .foregroundStyle(palette.text2)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
        }
        .task(id: scenePhase) {
            // Renewals, expiry and codes redeemed outside the app.
            if scenePhase == .active { await plus.refresh() }
        }
        // TestFlight or App Store from Apple's signed app transaction (no prompt); until it answers, and on any
        // error, the receipt check.
        .task { await ListeningBuildFeatures.resolveEnvironment() }
    }
}

#Preview {
    RootView()
        .environment(TonaPlusStore())
        .tonaAppearance()
}
