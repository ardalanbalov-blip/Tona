import Foundation
import Testing
@testable import Tona

struct TonaWidgetStateTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "TonaWidgetStateTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func identifiersAreTonasOwn() {
        #expect(TonaWidgetState.key == "tona.widget.state")
        #expect(TonaWidgetState.appGroup == "group.com.enovira.tona")
        #expect(TonaWidgetState.controlKind == "com.enovira.tona.control")
        #expect(TonaWidgetState.ringingNowControlKind == "com.enovira.tona.control.ringingnow")
        #expect(TonaWidgetState.lockScreenKind == "com.enovira.tona.lockscreen")
    }

    @Test func saveAndLoadRoundTrip() throws {
        try withDefaults { defaults in
            let state = TonaWidgetState(running: true, modeID: "sleep", modeTitle: "Somna", modeSymbol: "moon.zzz",
                                        timerStart: start, timerEnd: start.addingTimeInterval(1_800), updated: start)
            state.save(to: defaults)
            #expect(defaults.data(forKey: TonaWidgetState.key) != nil)
            #expect(TonaWidgetState.load(from: defaults) == state)

            let stopped = TonaWidgetState(running: false, updated: start.addingTimeInterval(60))
            stopped.save(to: defaults)
            #expect(TonaWidgetState.load(from: defaults) == stopped)
        }
    }

    @Test func onlyRunningIsRequired() throws {
        try withDefaults { defaults in
            defaults.set(Data(#"{"running": true}"#.utf8), forKey: TonaWidgetState.key)
            let state = TonaWidgetState.load(from: defaults)
            #expect(state == TonaWidgetState(running: true))
            #expect(state.modeID == nil)
            #expect(state.modeTitle == nil)
            #expect(state.modeSymbol == nil)
            #expect(state.timerStart == nil)
            #expect(state.timerEnd == nil)
            #expect(state.updated == nil)
        }
    }

    @Test func unknownFieldsAreIgnored() throws {
        try withDefaults { defaults in
            let json = #"{"running": true, "modeID": "focus", "count": 3, "paused": true}"#
            defaults.set(Data(json.utf8), forKey: TonaWidgetState.key)
            #expect(TonaWidgetState.load(from: defaults) == TonaWidgetState(running: true, modeID: "focus"))
        }
    }

    @Test func nothingStoredLoadsStopped() throws {
        try withDefaults { defaults in
            #expect(TonaWidgetState.load(from: defaults) == TonaWidgetState(running: false))
        }
    }

    @Test func brokenValueLoadsStopped() throws {
        try withDefaults { defaults in
            for value in [#"not json"#, #"{"modeID": "yourSound"}"#, #"{"running": "yes"}"#, #"[true]"#] {
                defaults.set(Data(value.utf8), forKey: TonaWidgetState.key)
                #expect(TonaWidgetState.load(from: defaults).running == false)
            }
            defaults.set("running", forKey: TonaWidgetState.key)
            #expect(TonaWidgetState.load(from: defaults) == TonaWidgetState(running: false))
        }
    }

    @Test func nilDefaultsWriteNothing() {
        let before = UserDefaults.standard.object(forKey: TonaWidgetState.key) != nil
        TonaWidgetState(running: true, modeID: "yourSound").save(to: nil)
        #expect((UserDefaults.standard.object(forKey: TonaWidgetState.key) != nil) == before)
        #expect(TonaWidgetState.load(from: nil) == TonaWidgetState(running: false))
    }

    @Test func aModeIsOnOnlyWhileItPlays() {
        let playing = TonaWidgetState(running: true, modeID: TonaModeOption.ringingNow.rawValue)
        #expect(playing.isRunning(.ringingNow))
        #expect(!playing.isRunning(.yourSound))
        #expect(playing.mode == .ringingNow)
        let stopped = TonaWidgetState(running: false, modeID: TonaModeOption.ringingNow.rawValue)
        #expect(!stopped.isRunning(.ringingNow))
        #expect(TonaWidgetState(running: true, modeID: "unknown").mode == nil)
    }

    @Test func countdownNeedsAnEndAfterTheStart() {
        let end = start.addingTimeInterval(600)
        #expect(TonaWidgetState.countdown(start: start, end: end) == start...end)
        #expect(TonaWidgetState.countdown(start: start, end: start) == nil)
        #expect(TonaWidgetState.countdown(start: end, end: start) == nil)
        #expect(TonaWidgetState.countdown(start: nil, end: end) == nil)
        #expect(TonaWidgetState.countdown(start: start, end: nil) == nil)

        let content = TonaActivityAttributes.ContentState(modeTitle: "Somna", modeSymbol: "moon.zzz",
                                                          timerStart: end, timerEnd: start, paused: false)
        #expect(content.countdown == nil)
        let state = TonaWidgetState(running: true, timerStart: start, timerEnd: end)
        #expect(state.countdown == start...end)
    }

    @Test func aTimerThatHasRunOutShowsStopped() {
        let end = start.addingTimeInterval(600)
        let playing = TonaWidgetState(running: true, modeID: TonaModeOption.ringingNow.rawValue, modeTitle: "Det tjuter nu",
                                      modeSymbol: TonaModeOption.ringingNow.symbol, timerStart: start, timerEnd: end,
                                      updated: start)
        #expect(playing.showing(at: start.addingTimeInterval(599)) == playing)
        let after = playing.showing(at: end)
        #expect(!after.running)
        #expect(!after.isRunning(.ringingNow))
        #expect(after.countdown == nil)
        #expect(after.updated == start)
        // Without a timer nothing runs out.
        let untilStopped = TonaWidgetState(running: true, modeID: TonaModeOption.yourSound.rawValue)
        #expect(untilStopped.showing(at: .distantFuture) == untilStopped)
        let stopped = TonaWidgetState(running: false, updated: start)
        #expect(stopped.showing(at: .distantFuture) == stopped)
    }

    @Test func showsSameIgnoresOnlyTheWriteTime() {
        let state = TonaWidgetState(running: true, modeID: "yourSound", modeTitle: "Ditt ljud", modeSymbol: "waveform",
                                    updated: start)
        var later = state
        later.updated = start.addingTimeInterval(30)
        #expect(state.showsSame(as: later))
        var other = state
        other.timerEnd = start.addingTimeInterval(600)
        #expect(!state.showsSame(as: other))
        other = state
        other.running = false
        #expect(!state.showsSame(as: other))
    }

    @Test func modeOptionsMatchSoundModes() {
        #expect(TonaModeOption.allCases.count == SoundMode.allCases.count)
        for mode in SoundMode.allCases {
            let option = TonaModeOption(mode)
            #expect(option.rawValue == mode.rawValue)
            #expect(option.soundMode == mode)
            #expect(option.symbol == mode.symbol)
            #expect(TonaModeOption(rawValue: mode.rawValue) == option)
        }
    }
}
