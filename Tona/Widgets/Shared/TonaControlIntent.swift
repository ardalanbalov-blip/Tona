// Mönster från Misoki: Misoki/Widgets/Shared/MisokiControlIntent.swift @ 2c4107c7
import AppIntents
import Foundation

/// The action of the controls (Control Center, the lock screen, the Action
/// Button): `mode` on or off. Compiled into the app and the widget extension,
/// as Apple requires. As an AudioPlaybackIntent and a LiveActivityIntent it
/// runs in the app's process, which may start audio and a Live Activity in
/// the background, so a start needs no trip to the app (the sound plays
/// without the microphone then). TonaCommands writes the shared state before
/// returning, so the control does not flip back. In the extension perform
/// does nothing. Unbuilt and not device-tested.
struct SetTonaRunningIntent: SetValueIntent, AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Tona på eller av"
    /// Only the controls use it; Shortcuts has its own start and stop intents.
    static let isDiscoverable: Bool = false

    @Parameter(title: LocalizedStringResource("Läge"), default: .yourSound)
    var mode: TonaModeOption

    @Parameter(title: LocalizedStringResource("Spelar"))
    var value: Bool

    /// Both initialisers are needed: with only `init(mode:)` the type would
    /// not satisfy AppIntent's `init()`.
    init() {}

    init(mode: TonaModeOption) {
        self.mode = mode
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !TONA_WIDGET_EXTENSION
        if value {
            // As Siri's start: nothing plays before the welcome pages and the
            // advice about a comfortable level (TonaIntentRefusal, app only).
            try TonaIntentRefusal.checkFirstRun()
            do {
                try TonaCommands.shared.start(mode.soundMode)
            } catch {
                // Said in Tona's words, as Siri's start says it.
                throw TonaIntentRefusal(error)
            }
        } else {
            TonaCommands.shared.stop()
        }
        #endif
        return .result()
    }
}
