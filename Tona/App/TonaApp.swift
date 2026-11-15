// Kopierad (utdrag) från Misoki: Misoki/App/MisokiApp.swift @ 2c4107c7
import SwiftUI

@main
struct TonaApp: App {
    /// Created at launch so StoreKit transaction updates are heard from the start.
    @State private var plus = TonaPlusStore()

    init() {
        // The sound session and the saved profiles exist from launch, before any screen, so the sound can be
        // started without a view (Siri, widgets, the lock screen).
        _ = TonaCommands.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(TonaCommands.shared.session)
                .environment(TonaCommands.shared.profiles)
                .environment(plus)
                .tonaAppearance()
        }
    }
}
