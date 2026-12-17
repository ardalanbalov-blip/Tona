// Mönster från Misoki: MisokiTests/ProtectionLiveActivityTests.swift @ 2c4107c7
import Foundation
import Testing
@testable import Tona

/// What the Live Activity shows, and when it starts, updates and ends. Pure:
/// no ActivityKit, no sound. The controller itself is unbuilt and not
/// device-tested.
@MainActor
struct TonaLiveActivityControllerTests {
    private let start = Date(timeIntervalSinceReferenceDate: 812_000_000)

    @Test func stoppedHasNoActivity() {
        #expect(TonaLiveActivityController.make(running: false, mode: nil, timer: nil, paused: false) == nil)
        // Not running counts even with a mode and a timer (matching, a preview).
        let timer = SleepTimer(start: start, duration: 600)
        #expect(TonaLiveActivityController.make(running: false, mode: .sleep, timer: timer, paused: false) == nil)
        #expect(TonaLiveActivityController.make(running: true, mode: nil, timer: nil, paused: false) == nil)
    }

    @Test func playingWithoutATimerShowsTheModeAndNoCountdown() throws {
        let shown = try #require(TonaLiveActivityController.make(running: true, mode: .yourSound, timer: nil,
                                                                 paused: false))
        #expect(shown.modeTitle == SoundMode.yourSound.title)
        #expect(shown.modeSymbol == SoundMode.yourSound.symbol)
        #expect(shown.timerStart == nil)
        #expect(shown.timerEnd == nil)
        #expect(!shown.paused)
    }

    @Test func playingWithATimerShowsTheCountdown() throws {
        let timer = SleepTimer(start: start, duration: 1_800)
        let shown = try #require(TonaLiveActivityController.make(running: true, mode: .sleep, timer: timer,
                                                                 paused: false))
        #expect(shown.modeTitle == SoundMode.sleep.title)
        #expect(shown.modeSymbol == SoundMode.sleep.symbol)
        #expect(shown.timerStart == start)
        #expect(shown.timerEnd == start.addingTimeInterval(1_800))
        #expect(!shown.paused)
    }

    @Test func pausedByACallKeepsTheModeAndTheTimer() throws {
        let timer = SleepTimer(start: start, duration: 600)
        let shown = try #require(TonaLiveActivityController.make(running: true, mode: .ringingNow, timer: timer,
                                                                 paused: true))
        #expect(shown.paused)
        #expect(shown.modeTitle == SoundMode.ringingNow.title)
        #expect(shown.timerEnd == timer.end)
        #expect(TonaLiveActivityController.isPaused(.interrupted(.ringingNow)))
        #expect(!TonaLiveActivityController.isPaused(.playing(.ringingNow)))
        #expect(!TonaLiveActivityController.isPaused(.stopped))
        #expect(!TonaLiveActivityController.isPaused(.matching))
        #expect(!TonaLiveActivityController.isPaused(.previewing))
    }

    /// A timer that ends at (or, asked for, before) its start gives no
    /// countdown: `Text(timerInterval:)` needs an end after the start.
    @Test func anEndBeforeTheStartGivesNoCountdown() throws {
        let backwards = SleepTimer(start: start, duration: -60)
        #expect(backwards.end <= backwards.start)
        let shown = try #require(TonaLiveActivityController.make(running: true, mode: .focus, timer: backwards,
                                                                 paused: false))
        #expect(shown.timerStart == nil)
        #expect(shown.timerEnd == nil)
        let empty = SleepTimer(start: start, duration: 0)
        let none = try #require(TonaLiveActivityController.make(running: true, mode: .focus, timer: empty, paused: false))
        #expect(none.timerStart == nil)
        #expect(none.timerEnd == nil)
    }

    @Test func startUpdateOnlyOnChangeAndEnd() {
        let first = TonaLiveActivityController.make(running: true, mode: .yourSound, timer: nil, paused: false)
        let paused = TonaLiveActivityController.make(running: true, mode: .yourSound, timer: nil, paused: true)
        let other = TonaLiveActivityController.make(running: true, mode: .focus, timer: nil, paused: false)
        #expect(TonaLiveActivityController.step(from: nil, to: nil) == .unchanged)
        #expect(TonaLiveActivityController.step(from: nil, to: first) == .start)
        #expect(TonaLiveActivityController.step(from: first, to: first) == .unchanged)
        #expect(TonaLiveActivityController.step(from: first, to: paused) == .update)
        #expect(TonaLiveActivityController.step(from: first, to: other) == .update)
        #expect(TonaLiveActivityController.step(from: other, to: nil) == .end)
    }

    @Test func aLongerTimerIsAnUpdate() {
        let timer = SleepTimer(start: start, duration: 600)
        let before = TonaLiveActivityController.make(running: true, mode: .ringingNow, timer: timer, paused: false)
        let after = TonaLiveActivityController.make(running: true, mode: .ringingNow, timer: timer.extended(by: 300),
                                                    paused: false)
        #expect(TonaLiveActivityController.step(from: before, to: after) == .update)
        #expect(after?.timerStart == before?.timerStart)
        #expect(after?.timerEnd == timer.end.addingTimeInterval(300))
    }

    @Test func updatesComeAtMostOnceASecond() {
        #expect(TonaLiveActivityController.updateInterval == 1)
        #expect(TonaLiveActivityController.updateDelay(lastSent: nil, now: start) == 0)
        #expect(TonaLiveActivityController.updateDelay(lastSent: start, now: start.addingTimeInterval(2)) == 0)
        #expect(TonaLiveActivityController.updateDelay(lastSent: start, now: start.addingTimeInterval(1)) == 0)
        let wait = TonaLiveActivityController.updateDelay(lastSent: start, now: start.addingTimeInterval(0.25))
        #expect(abs(wait - 0.75) < 1e-6)
    }

    /// An activity whose app was closed says stopped two minutes after the
    /// app last sent it; the app sends it again every minute while it lives.
    @Test func staleTwoMinutesAfterTheLastUpdateWithAHeartbeatBefore() {
        #expect(TonaLiveActivityController.staleAfter == 120)
        #expect(TonaLiveActivityController.staleDate(now: start) == start.addingTimeInterval(120))
        #expect(TonaLiveActivityController.heartbeatEvery == 60)
        #expect(TonaLiveActivityController.heartbeatEvery * 2 <= TonaLiveActivityController.staleAfter)
    }

    /// Paused by a call, the app is suspended and sends no heartbeat: the
    /// activity says Pausad for an hour before it goes stale.
    @Test func aPausedActivityStaysFreshForAnHour() {
        #expect(TonaLiveActivityController.pausedStaleAfter == 3_600)
        #expect(TonaLiveActivityController.staleDate(now: start, paused: true) == start.addingTimeInterval(3_600))
        #expect(TonaLiveActivityController.staleDate(now: start, paused: false) == start.addingTimeInterval(120))
    }

    /// Paused with a timer, it says Pausad until the timer's end at the
    /// latest: the sound cannot resume after it, and the widget and the
    /// controls show stopped there.
    @Test func aPausedActivityWithATimerGoesStaleAtTheTimersEnd() throws {
        let timer = SleepTimer(start: start, duration: 600)
        let shown = try #require(TonaLiveActivityController.make(running: true, mode: .ringingNow, timer: timer,
                                                                 paused: true))
        let pausedAt = start.addingTimeInterval(120)
        #expect(TonaLiveActivityController.staleDate(now: pausedAt, paused: shown.paused, timerEnd: shown.timerEnd)
                == timer.end)
        #expect(TonaLiveActivityController.staleDate(now: start, paused: true, timerEnd: start.addingTimeInterval(300))
                == start.addingTimeInterval(300))
        // A timer that ends after the hour leaves the hour; one already over goes stale now.
        #expect(TonaLiveActivityController.staleDate(now: start, paused: true, timerEnd: start.addingTimeInterval(7_200))
                == start.addingTimeInterval(3_600))
        #expect(TonaLiveActivityController.staleDate(now: start, paused: true, timerEnd: start.addingTimeInterval(-60))
                == start)
        // Playing, the timer changes nothing: the heartbeat keeps it fresh.
        #expect(TonaLiveActivityController.staleDate(now: start, paused: false, timerEnd: start.addingTimeInterval(60))
                == start.addingTimeInterval(120))
    }
}
