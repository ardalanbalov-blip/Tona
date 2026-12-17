import Foundation
import UIKit

/// The app's one sound session, profile store and diary, created once at
/// launch and never by a view, so Siri and the widgets can start the sound
/// while the app is in the background. Screens read `session`, `profiles` and
/// `diary` from the environment and play and stop through here.
///
/// Every change of the session (a start, a stop, a timer, a call) is
/// published to the controls, the lock-screen widget and the Live Activity,
/// also in the background. Starts and stops also publish before they return,
/// so a control that runs an intent reads the new state at once.
@MainActor final class TonaCommands {
    static let shared = TonaCommands()

    let session: SoundSession
    let profiles: ProfileStore
    /// The diary; a Somna session of at least ten minutes is saved as a night with sound.
    let diary: DiaryStore

    /// `UIApplication.willTerminateNotification` (`appWillTerminate`).
    private var terminateObserver: NSObjectProtocol?
    /// A Live Activity refresh waits for the next turn of the main actor (`sessionChanged`).
    private var activityRefreshQueued = false

    private init() {
        session = SoundSession()
        profiles = ProfileStore()
        diary = DiaryStore()
        session.onSleepSessionEnded = { [weak self] start, duration in
            self?.diary.recordNight(start: start, duration: duration)
        }
        // Saved while Somna is still on, so the night counts even when iOS
        // ends the app, it crashes or the battery runs out before the end.
        session.onSleepSessionProgress = { [weak self] start, duration in
            self?.diary.recordNight(start: start, duration: duration)
        }
        session.onChange = { [weak self] in
            self?.sessionChanged()
        }
        // Nothing plays yet: ends a Live Activity a previous launch left
        // behind, and corrects a widget state that still says playing.
        TonaLiveActivityController.shared.refresh(session: session)
        publishWidgetState()
        // Queue nil: the block runs at once on the posting thread (main),
        // so the stop is written before the process exits.
        terminateObserver = NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification,
                                                                   object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.appWillTerminate()
            }
        }
    }

    /// Plays `mode` with the newest match (or the standard profile); while
    /// another mode plays, the new one crossfades in. `duration` nil: the
    /// mode's default (Det tjuter nu ten minutes, Somna the length the
    /// listener chose last, the others until stopped).
    func start(_ mode: SoundMode, duration: SleepDuration? = nil) throws {
        defer { publishAll() }
        try session.play(mode, profile: profiles.current, duration: Self.playLength(for: mode, requested: duration))
    }

    /// The mode's button: stops the mode when it is the one playing (or
    /// paused by a call), else starts it, switching from any other mode. A
    /// mode left paused after a call (`waitsForStart`) starts again.
    func toggle(_ mode: SoundMode) throws {
        defer { publishWidgetState() }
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

    /// One button for everything (Siri, Shortcuts, the Action Button): stops
    /// whatever plays, also a mode paused by a call that will resume; else
    /// starts `mode`. A mode left paused after a call starts again as `mode`.
    func toggleRunning(_ mode: SoundMode) throws {
        defer { publishWidgetState() }
        let waiting = session.mode.map { waitsForStart($0) } ?? false
        if Self.toggleStops(isRunning: isRunning, waitsForStart: waiting) {
            stop()
        } else {
            try start(mode)
        }
    }

    func stop() {
        defer { publishAll() }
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

    /// A mode plays, or is paused by a call or by headphones taken out.
    var isRunning: Bool { session.isPlaying }

    // MARK: - Widgets and the Live Activity

    /// Writes what the controls and the lock-screen widget show into the App
    /// Group, only when it changed, and then asks iOS to reload both controls
    /// and the widget (`TonaWidgetState.publish`). Synchronous: a control that
    /// runs an intent reads the new state as soon as the intent returns.
    /// Without the App Group (an unsigned build) nothing is written.
    func publishWidgetState() {
        Self.widgetState(running: session.isPlaying, mode: session.mode, timer: session.timer, now: Date()).publish()
    }

    /// After every change of the session's status or timer. The Live
    /// Activity waits for the next turn of the main actor, so it sees the
    /// change complete: a switch of mode sets the new timer before the new
    /// status, and a refresh in between would send the old mode with the new
    /// countdown. Several changes in one turn give one refresh.
    private func sessionChanged() {
        publishWidgetState()
        guard !activityRefreshQueued else { return }
        activityRefreshQueued = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.activityRefreshQueued = false
            TonaLiveActivityController.shared.refresh(session: self.session)
        }
    }

    /// The end of `start` and `stop`: the widget state and the Live Activity
    /// at once, while an intent's perform still runs (iOS lets a
    /// LiveActivityIntent start an activity in the background only then).
    /// The refresh `sessionChanged` queued then finds nothing new.
    private func publishAll() {
        publishWidgetState()
        TonaLiveActivityController.shared.refresh(session: session)
    }

    /// iOS ends the app while it runs, for example the listener swipes it
    /// away while sound plays in the background: the sound ends with the
    /// process. Stopping first saves a Somna night with its real length and
    /// writes the stopped state, so the controls and the lock-screen widget
    /// do not show sound until the next launch. A suspended app (paused after
    /// a call) gets no notice; a timer's end covers that in the extension
    /// (`TonaWidgetState.showing(at:)`).
    private func appWillTerminate() {
        guard session.status != .stopped else { return }
        stop()
    }

    // MARK: - Pure rules (tested)

    /// The length a start plays: the one asked for; for Somna without one,
    /// the length the listener chose last (`SleepChoice`); else nil (the
    /// mode's own default).
    static func playLength(for mode: SoundMode, requested: SleepDuration?,
                           sleepChoice: () -> SleepDuration = { SleepChoice.load() }) -> SleepDuration? {
        if let requested { return requested }
        return mode == .sleep ? sleepChoice() : nil
    }

    /// `toggleRunning` stops: something plays (or is paused and will resume).
    /// A mode that waits for the listener after a call starts instead.
    static func toggleStops(isRunning: Bool, waitsForStart: Bool) -> Bool {
        isRunning && !waitsForStart
    }

    /// What the controls and the lock-screen widget show. Stopped: `running`
    /// false and `updated` only. Playing: the mode's id, title and symbol,
    /// and the timer when it has a length (its end after its start).
    static func widgetState(running: Bool, mode: SoundMode?, timer: SleepTimer?, now: Date) -> TonaWidgetState {
        let shownMode = running ? mode : nil
        var shownTimer: SleepTimer? = nil
        if running, let timer, timer.end > timer.start { shownTimer = timer }
        return TonaWidgetState(running: running,
                               modeID: shownMode.map { TonaModeOption($0).rawValue },
                               modeTitle: shownMode?.title,
                               modeSymbol: shownMode?.symbol,
                               timerStart: shownTimer?.start,
                               timerEnd: shownTimer?.end,
                               updated: now)
    }
}
