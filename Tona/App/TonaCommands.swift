import Foundation

/// The app's one sound session and profile store, created once at launch and
/// never by a view, so Siri and the widgets can start the sound while the app
/// is in the background. Screens read `session` and `profiles` from the
/// environment and play and stop through here.
@MainActor final class TonaCommands {
    static let shared = TonaCommands()

    let session: SoundSession
    let profiles: ProfileStore

    private init() {
        session = SoundSession()
        profiles = ProfileStore()
    }

    /// Plays `mode` with the newest match (or the standard profile); while
    /// another mode plays, the new one crossfades in. `duration` nil: the
    /// mode's default (Det tjuter nu ten minutes, the others until stopped).
    func start(_ mode: SoundMode, duration: SleepDuration? = nil) throws {
        try session.play(mode, profile: profiles.current, duration: duration)
    }

    /// The mode's button: stops the mode when it is the one playing (or
    /// paused by a call), else starts it, switching from any other mode. A
    /// mode left paused after a call (`waitsForStart`) starts again.
    func toggle(_ mode: SoundMode) throws {
        if waitsForStart(mode) {
            try start(mode)
            return
        }
        if isActive(mode) {
            stop()
        } else {
            try start(mode)
        }
    }

    func stop() {
        session.stop()
    }

    /// Set by the paywall: while locked nothing plays, and sound that plays stops.
    func setLocked(_ locked: Bool) {
        session.locked = locked
    }

    /// `mode` is the one playing, or paused by a call or by headphones taken out.
    func isActive(_ mode: SoundMode) -> Bool {
        session.isPlaying && session.mode == mode
    }

    /// `mode` is paused and nothing will resume it (iOS did not let it
    /// resume after a call): its button starts it again instead of stopping.
    func waitsForStart(_ mode: SoundMode) -> Bool {
        session.status == .interrupted(mode) && session.awaitsListener
    }
}
