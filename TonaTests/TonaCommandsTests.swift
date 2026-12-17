import Foundation
import Testing
@testable import Tona

/// TonaCommands' pure rules: what the controls and the lock-screen widget
/// are told, when that counts as a change, Somna's remembered length and the
/// one-button toggle. `TonaCommands.shared` is never made here (it would
/// start the sound session).
@MainActor
struct TonaCommandsTests {
    private let now = Date(timeIntervalSinceReferenceDate: 812_000_000)

    @Test func stoppedSaysOnlyThatItIsStopped() {
        let state = TonaCommands.widgetState(running: false, mode: nil, timer: nil, now: now)
        #expect(!state.running)
        #expect(state.modeID == nil)
        #expect(state.modeTitle == nil)
        #expect(state.modeSymbol == nil)
        #expect(state.timerStart == nil)
        #expect(state.timerEnd == nil)
        #expect(state.updated == now)
    }

    @Test func notRunningHidesAModeAndATimer() {
        // Matching and the previews are not running.
        let timer = SleepTimer(start: now, duration: 20)
        let state = TonaCommands.widgetState(running: false, mode: .yourSound, timer: timer, now: now)
        #expect(!state.running)
        #expect(state.modeID == nil)
        #expect(state.timerEnd == nil)
    }

    @Test func playingNamesTheMode() {
        for mode in SoundMode.allCases {
            let state = TonaCommands.widgetState(running: true, mode: mode, timer: nil, now: now)
            #expect(state.running)
            #expect(state.modeID == mode.rawValue)
            #expect(state.modeID == TonaModeOption(mode).rawValue)
            #expect(state.modeTitle == mode.title)
            #expect(state.modeSymbol == mode.symbol)
            #expect(state.timerStart == nil)
            #expect(state.timerEnd == nil)
        }
    }

    @Test func aTimerGivesItsStartAndEnd() {
        let timer = SleepTimer(start: now, duration: 1_800)
        let state = TonaCommands.widgetState(running: true, mode: .sleep, timer: timer, now: now)
        #expect(state.timerStart == now)
        #expect(state.timerEnd == now.addingTimeInterval(1_800))
        let empty = SleepTimer(start: now, duration: 0)
        let none = TonaCommands.widgetState(running: true, mode: .sleep, timer: empty, now: now)
        #expect(none.timerStart == nil)
        #expect(none.timerEnd == nil)
    }

    /// `publishWidgetState` writes (and reloads the controls) only on a
    /// change: the same mode a minute later is none, another mode, a stop or
    /// a timer is one.
    @Test func onlyWhatIsShownCountsAsAChange() {
        let first = TonaCommands.widgetState(running: true, mode: .focus, timer: nil, now: now)
        let later = TonaCommands.widgetState(running: true, mode: .focus, timer: nil, now: now.addingTimeInterval(60))
        #expect(first.showsSame(as: later))
        let other = TonaCommands.widgetState(running: true, mode: .sleep, timer: nil, now: now)
        #expect(!first.showsSame(as: other))
        let stopped = TonaCommands.widgetState(running: false, mode: nil, timer: nil, now: now)
        #expect(!first.showsSame(as: stopped))
        let timed = TonaCommands.widgetState(running: true, mode: .focus, timer: SleepTimer(start: now, duration: 600),
                                             now: now)
        #expect(!first.showsSame(as: timed))
    }

    @Test func theStateSurvivesTheAppGroupRoundTrip() throws {
        let suite = "TonaCommandsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = TonaCommands.widgetState(running: true, mode: .ringingNow,
                                             timer: SleepTimer(start: now, duration: 600), now: now)
        state.save(to: defaults)
        let loaded = TonaWidgetState.load(from: defaults)
        #expect(loaded == state)
        #expect(loaded.isRunning(.ringingNow))
        #expect(!loaded.isRunning(.yourSound))
    }

    @Test func somnaWithoutALengthUsesTheRememberedOne() {
        #expect(TonaCommands.playLength(for: .sleep, requested: nil, sleepChoice: { .minutes(45) }) == .minutes(45))
        #expect(TonaCommands.playLength(for: .sleep, requested: nil, sleepChoice: { .wholeNight }) == .wholeNight)
        #expect(TonaCommands.playLength(for: .sleep, requested: .minutes(15), sleepChoice: { .minutes(45) })
            == .minutes(15))
    }

    @Test func otherModesKeepTheirOwnDefault() {
        for mode in [SoundMode.yourSound, .ringingNow, .focus] {
            #expect(TonaCommands.playLength(for: mode, requested: nil, sleepChoice: { .minutes(45) }) == nil)
            #expect(TonaCommands.playLength(for: mode, requested: .minutes(5), sleepChoice: { .minutes(45) })
                == .minutes(5))
        }
    }

    @Test func theOneButtonStopsWhatPlaysAndRestartsAModeLeftAfterACall() {
        #expect(TonaCommands.toggleStops(isRunning: true, waitsForStart: false))
        #expect(!TonaCommands.toggleStops(isRunning: true, waitsForStart: true))
        #expect(!TonaCommands.toggleStops(isRunning: false, waitsForStart: false))
    }
}
