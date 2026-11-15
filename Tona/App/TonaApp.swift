// Kopierad (utdrag) från Misoki: Misoki/App/MisokiApp.swift @ 2c4107c7
import SwiftUI

@main
struct TonaApp: App {
    /// Created at launch so StoreKit transaction updates are heard from the start.
    @State private var plus = TonaPlusStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(plus)
                .tonaAppearance()
        }
    }
}
