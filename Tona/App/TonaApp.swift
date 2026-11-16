// Kopierad (utdrag) från Misoki: Misoki/App/MisokiApp.swift @ 2c4107c7
import SwiftUI

@main
struct TonaApp: App {
    /// Created at launch so StoreKit transaction updates are heard from the start. The one store
    /// (`TonaPlusStore.shared`), which `AccessGate` also brings up to date.
    @State private var plus = TonaPlusStore.shared

    init() {
        // The sound session, the saved profiles and the diary exist from launch, before any screen, so the
        // sound can be started without a view (Siri, widgets, the lock screen) and a night with sound is
        // noted even when no screen was opened.
        _ = TonaCommands.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(TonaCommands.shared.session)
                .environment(TonaCommands.shared.profiles)
                .environment(TonaCommands.shared.diary)
                .environment(plus)
                .tonaAppearance()
        }
    }
}
