import Foundation

/// Whether a start from outside the app's screens may play: Siri, Shortcuts,
/// the Action Button and the controls. Such a start can launch Tona in the
/// background without any scene, so RootView's paywall lock
/// (`TonaCommands.setLocked`) never runs then; every app-side start of an
/// intent asks here first. A stop never does. Unbuilt and not device-tested.
enum AccessGate {
    /// Throws `TonaIntentRefusal.firstRunUnfinished` until the first run is
    /// done (`FirstRun.key`), then `TonaIntentRefusal.needsPlus` without
    /// access (`TonaPlusStore.hasAccess()`: a verified, unrevoked Tona Plus
    /// entitlement, or the test bypass). StoreKit is asked only once the
    /// first run is over.
    ///
    /// With access while the sound is still locked (the app was suspended
    /// with the paywall up, and Tona Plus came outside the app: Settings, an
    /// offer code in the App Store, an Ask to Buy approval), the app's store
    /// is brought up to date and the lock released before the start that
    /// follows, so it plays instead of throwing `.locked`. The store goes
    /// first: with `isSubscribed` still false RootView would stop the sound.
    @MainActor static func check(defaults: UserDefaults = .standard) async throws {
        let firstRunDone = defaults.bool(forKey: FirstRun.key)
        var hasAccess = false
        if firstRunDone {
            hasAccess = await TonaPlusStore.hasAccess()
        }
        if let reason = Self.refusal(firstRunDone: firstRunDone, hasAccess: hasAccess) {
            throw reason
        }
        let commands = TonaCommands.shared
        guard commands.session.locked else { return }
        let store = TonaPlusStore.shared
        await store.refreshEntitlement()
        if store.isSubscribed == true {
            commands.setLocked(false)
        }
    }

    /// Why a start may not play, or nil when it may. The first run comes
    /// first: until it is over the listener is sent there, whatever the
    /// subscription says.
    static func refusal(firstRunDone: Bool, hasAccess: Bool) -> TonaIntentRefusal? {
        if !firstRunDone { return .firstRunUnfinished }
        if !hasAccess { return .needsPlus }
        return nil
    }
}
