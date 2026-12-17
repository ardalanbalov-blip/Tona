// Kopierad (utdrag) från Misoki: Misoki/Widgets/Shared/MisokiActivityIntents.swift @ 2c4107c7
import ActivityKit
import AppIntents
import Foundation

/// Stoppa in the Live Activity. Live Activity buttons need their intent in the
/// widget extension too, so the type is compiled into both targets; as a
/// LiveActivityIntent it runs in the app's process and stops the sound
/// through TonaCommands, without opening the app. In the extension perform
/// does nothing. Unbuilt and not device-tested.
struct StopFromActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stoppa Tona"
    /// Only the Live Activity uses it; Shortcuts has its own stop intent.
    static let isDiscoverable: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !TONA_WIDGET_EXTENSION
        let commands = TonaCommands.shared
        // Nothing plays in this process: the app was closed (or killed) while
        // the activity was shown, so it is a leftover; Stoppa removes it.
        // While sound plays, stop() ends the activity through TonaCommands.
        let leftover = !commands.session.isPlaying
        commands.stop()
        if leftover {
            for activity in Activity<TonaActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
        return .result()
    }
}
