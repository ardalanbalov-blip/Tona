// Mönster från Misoki: Misoki/Features/Home/ProtectionLiveActivity.swift @ 2c4107c7
import ActivityKit
import Foundation
import UIKit

/// Starts, updates and ends the Live Activity (lock screen and Dynamic
/// Island) from the sound session, also in the background. `TonaCommands`
/// calls `refresh(session:)` after every change of the session, never a view.
///
/// iOS lets an app start a Live Activity with the app in front, or inside an
/// intent that is a `LiveActivityIntent` (Siri, Shortcuts, the control). A
/// start iOS refuses is logged; the next change, or the app coming to the
/// front, tries again. Updates (mode, timer, a pause by a call) are sent at
/// most once a second. While the activity lives, a heartbeat sends it again
/// every minute with a later stale date, so an activity whose app was closed
/// goes stale (it then says stopped) instead of showing sound that no longer
/// plays. A paused activity gets an hour (`pausedStaleAfter`): during a call
/// nothing plays and iOS suspends the app, so the heartbeat stops, yet the
/// sound is only paused and says Pausad for the whole call. With a timer
/// (Somna, Det tjuter nu) it goes stale at the timer's end at the latest:
/// the sound cannot resume after it, and the widget and the controls show
/// stopped there. An app that iOS ends while paused leaves it Pausad for up
/// to that hour (or that end), then Stoppad; the next launch ends it.
/// Unbuilt and not device-tested.
@MainActor final class TonaLiveActivityController {
    static let shared = TonaLiveActivityController()

    /// What is shown counts as stale this long after the app last sent it.
    static let staleAfter: TimeInterval = 120
    /// The same for a paused activity, which a suspended app cannot keep fresh.
    static let pausedStaleAfter: TimeInterval = 60 * 60
    /// While the activity lives, the app sends it again this often, well inside `staleAfter`.
    static let heartbeatEvery: TimeInterval = 60
    /// Updates closer together than this wait for the rest of the second.
    static let updateInterval: TimeInterval = 1

    /// What the Live Activity shows; nil when nothing plays (no activity
    /// then). Playing and paused show the mode; a timer with a length gives
    /// the countdown, a timer that ends at or before its start gives none.
    static func make(running: Bool, mode: SoundMode?, timer: SleepTimer?, paused: Bool) -> TonaActivityAttributes.ContentState? {
        guard running, let mode else { return nil }
        var countdown: SleepTimer? = nil
        if let timer, timer.end > timer.start { countdown = timer }
        return TonaActivityAttributes.ContentState(modeTitle: mode.title, modeSymbol: mode.symbol,
                                                   timerStart: countdown?.start, timerEnd: countdown?.end,
                                                   paused: paused)
    }

    /// When what is sent at `now` goes stale: `staleAfter` ahead, or paused
    /// `pausedStaleAfter` ahead but no later than the timer's end (not before
    /// `now`). The sound cannot resume after that end: the session stops there
    /// as soon as the app runs, and the widget and the controls show stopped.
    static func staleDate(now: Date, paused: Bool = false, timerEnd: Date? = nil) -> Date {
        guard paused else { return now.addingTimeInterval(staleAfter) }
        let hour = now.addingTimeInterval(pausedStaleAfter)
        guard let timerEnd else { return hour }
        return min(hour, max(now, timerEnd))
    }

    enum Step: Equatable { case unchanged, start, update, end }

    /// From what the Live Activity shows to what it should show.
    static func step(from shown: TonaActivityAttributes.ContentState?,
                     to next: TonaActivityAttributes.ContentState?) -> Step {
        switch (shown, next) {
        case (nil, nil): return .unchanged
        case (nil, .some): return .start
        case (.some, nil): return .end
        case let (.some(old), .some(new)): return old == new ? .unchanged : .update
        }
    }

    /// Seconds an update waits so updates come at most `updateInterval` apart; 0 sends now.
    static func updateDelay(lastSent: Date?, now: Date) -> TimeInterval {
        guard let lastSent else { return 0 }
        let wait = updateInterval - now.timeIntervalSince(lastSent)
        return wait > 0.01 ? wait : 0
    }

    /// The session's status as the Live Activity shows it: paused by a call,
    /// another app's sound or headphones taken out.
    static func isPaused(_ status: SoundSession.Status) -> Bool {
        if case .interrupted = status { return true }
        return false
    }

    /// What the Live Activity shows now; nil when there is none.
    private(set) var shown: TonaActivityAttributes.ContentState?
    private var activity: Activity<TonaActivityAttributes>?
    /// The session the last refresh read, for the delayed update and the return to the front.
    private weak var session: SoundSession?
    private var lastSent: Date?
    /// The last update or end sent to ActivityKit; the next one waits for it, so they never arrive out of order.
    private var lastTask: Task<Void, Never>?
    private var pendingUpdate: Timer?
    private var heartbeat: Timer?
    private var activeObserver: NSObjectProtocol?

    /// Ends every activity a previous launch left behind: this launch has
    /// not started any sound yet.
    private init() {
        endLeftovers()
        activeObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.becameActive()
            }
        }
    }

    /// Starts, updates or ends the Live Activity so it shows what `session` plays now.
    func refresh(session: SoundSession) {
        self.session = session
        // iOS ends every Live Activity after eight hours: forget it and remove
        // its card, so a mode that still plays gets a new one (iOS may refuse
        // that in the background; the app in front tries again).
        if activity?.activityState == .ended { end() }
        let next = Self.make(running: session.isPlaying, mode: session.mode, timer: session.timer,
                             paused: Self.isPaused(session.status))
        switch Self.step(from: shown, to: next) {
        case .unchanged:
            break
        case .start:
            if let next { start(next) }
        case .update:
            guard let next else { return }
            let now = Date()
            let wait = Self.updateDelay(lastSent: lastSent, now: now)
            if wait > 0 {
                scheduleUpdate(after: wait)
            } else {
                update(next, now: now)
            }
        case .end:
            end()
        }
    }

    // MARK: - ActivityKit

    private func start(_ state: TonaActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let now = Date()
        do {
            activity = try Activity<TonaActivityAttributes>.request(
                attributes: TonaActivityAttributes(),
                content: ActivityContent(state: state, staleDate: Self.staleDate(now: now, paused: state.paused,
                                                                                 timerEnd: state.timerEnd)),
                pushType: nil)
            shown = state
            lastSent = now
            startHeartbeat()
        } catch {
            // In the background iOS refuses a new activity outside a
            // LiveActivityIntent; the next change or the app in front tries again.
            shown = nil
            TonaLog.app.info("Live Activity not started: \(String(describing: error), privacy: .public)")
        }
    }

    private func update(_ state: TonaActivityAttributes.ContentState, now: Date) {
        cancelPendingUpdate()
        guard let activity else {
            shown = nil
            return
        }
        shown = state
        send(state, to: activity, now: now)
    }

    private func end() {
        cancelPendingUpdate()
        stopHeartbeat()
        shown = nil
        lastSent = nil
        guard let ending = activity else { return }
        activity = nil
        let previous = lastTask
        lastTask = Task {
            _ = await previous?.value
            await ending.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func send(_ state: TonaActivityAttributes.ContentState, to activity: Activity<TonaActivityAttributes>,
                      now: Date) {
        let content = ActivityContent(state: state, staleDate: Self.staleDate(now: now, paused: state.paused,
                                                                              timerEnd: state.timerEnd))
        lastSent = now
        let previous = lastTask
        lastTask = Task {
            _ = await previous?.value
            await activity.update(content)
        }
    }

    /// An activity from a launch that ended without stopping it.
    private func endLeftovers() {
        for leftover in Activity<TonaActivityAttributes>.activities where leftover.id != activity?.id {
            Task { await leftover.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // MARK: - Timers on the main run loop

    /// The rest of the second after an update: then the session as it is by then.
    private func scheduleUpdate(after seconds: TimeInterval) {
        guard pendingUpdate == nil else { return }
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pendingUpdateFired()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pendingUpdate = timer
    }

    private func pendingUpdateFired() {
        pendingUpdate = nil
        guard let session else { return }
        refresh(session: session)
    }

    private func cancelPendingUpdate() {
        pendingUpdate?.invalidate()
        pendingUpdate = nil
    }

    /// Once a minute, also in the background while the sound keeps the app
    /// running: what is shown again with a new stale date. A closed app sends
    /// none, so its activity goes stale.
    private func startHeartbeat() {
        stopHeartbeat()
        let timer = Timer(timeInterval: Self.heartbeatEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.beat()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
    }

    private func stopHeartbeat() {
        heartbeat?.invalidate()
        heartbeat = nil
    }

    private func beat() {
        guard let shown, let activity, activity.activityState != .dismissed else {
            // Dismissed by the listener: nothing to keep fresh, and it stays away.
            stopHeartbeat()
            return
        }
        if activity.activityState == .ended {
            // Ended by iOS after eight hours: `refresh` replaces it.
            if let session {
                refresh(session: session)
            } else {
                end()
            }
            return
        }
        send(shown, to: activity, now: Date())
    }

    /// Back in front: an activity iOS refused in the background, or one iOS
    /// ended after eight hours while the sound plays, starts now.
    private func becameActive() {
        guard let session else { return }
        refresh(session: session)
    }
}
