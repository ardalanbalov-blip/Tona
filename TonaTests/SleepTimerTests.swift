import Foundation
import Testing
@testable import Tona

struct SleepTimerTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func gainIsOneBeforeTheFade() {
        let timer = SleepTimer(start: start, duration: 1_800)
        #expect(timer.fade == SleepTimer.fadeSeconds)
        #expect(timer.gain(at: start.addingTimeInterval(-10)) == 1)
        #expect(timer.gain(at: start) == 1)
        #expect(timer.gain(at: start.addingTimeInterval(1_000)) == 1)
        #expect(timer.gain(at: start.addingTimeInterval(1_800 - 300)) == 1)
    }

    @Test func gainFallsStrictlyInsideTheFade() {
        let timer = SleepTimer(start: start, duration: 1_800)
        var previous = timer.gain(at: start.addingTimeInterval(1_500))
        var falling = true
        for tenth in 1..<3_000 {
            let gain = timer.gain(at: start.addingTimeInterval(1_500 + Double(tenth) / 10))
            if !(gain < previous) { falling = false }
            previous = gain
        }
        #expect(falling)
        #expect(previous > 0)
        #expect(abs(timer.gain(at: start.addingTimeInterval(1_650)) - 0.25) < 1e-9)
    }

    @Test func gainIsExactlyZeroAtAndAfterTheEnd() {
        let timer = SleepTimer(start: start, duration: 1_800)
        #expect(timer.gain(at: timer.end) == 0)
        #expect(timer.gain(at: timer.end.addingTimeInterval(0.001)) == 0)
        #expect(timer.gain(at: timer.end.addingTimeInterval(3_600)) == 0)
        #expect(timer.isFinished(at: timer.end))
        #expect(!timer.isFinished(at: timer.end.addingTimeInterval(-1)))
        #expect(timer.remaining(at: timer.end.addingTimeInterval(10)) == 0)
        #expect(timer.remaining(at: start) == 1_800)
    }

    @Test func shortTimerFadesOverHalfItsLength() {
        let timer = SleepTimer(start: start, duration: 120)
        #expect(timer.fade == 60)
        #expect(timer.gain(at: start.addingTimeInterval(59)) == 1)
        #expect(timer.gain(at: start.addingTimeInterval(61)) < 1)
        #expect(abs(timer.gain(at: start.addingTimeInterval(90)) - 0.25) < 1e-9)
        #expect(timer.gain(at: start.addingTimeInterval(120)) == 0)
    }

    @Test func zeroOrInvalidDurationEndsAtOnce() {
        for duration in [0, -60, Double.nan, Double.infinity] {
            let timer = SleepTimer(start: start, duration: duration)
            #expect(timer.end == start)
            #expect(timer.gain(at: start) == 0)
            #expect(timer.isFinished(at: start))
        }
    }

    @Test func extendedKeepsStart() {
        let timer = SleepTimer(start: start, duration: 900)
        let longer = timer.extended(by: 600)
        #expect(longer.start == timer.start)
        #expect(longer.end == timer.end.addingTimeInterval(600))
        #expect(longer.remaining(at: start) == 1_500)
        #expect(longer.fade == SleepTimer.fadeSeconds)
        #expect(timer.extended(by: -60).end == timer.end)
    }

    @Test func aTimerCanFadeOverAShorterTime() {
        let timer = SleepTimer(start: start, duration: 600, fadeSeconds: 30)
        #expect(timer.fade == 30)
        #expect(timer.gain(at: start.addingTimeInterval(569)) == 1)
        #expect(timer.gain(at: start.addingTimeInterval(571)) < 1)
        #expect(abs(timer.gain(at: start.addingTimeInterval(585)) - 0.25) < 1e-9)
        #expect(timer.gain(at: start.addingTimeInterval(600)) == 0)
        // An extension keeps the fade.
        let longer = timer.extended(by: 300)
        #expect(longer.fade == 30)
        #expect(longer.gain(at: start.addingTimeInterval(600)) == 1)
        // A short timer still fades over at most half its length.
        #expect(SleepTimer(start: start, duration: 20, fadeSeconds: 30).fade == 10)
        #expect(SleepTimer(start: start, duration: 600, fadeSeconds: .nan).fade == SleepTimer.fadeSeconds)
        #expect(SleepTimer(start: start, duration: 600).fade == SleepTimer.fadeSeconds)
    }

    @Test func ringingNowFadesOnlyAtItsEndAndSleepOverFiveMinutes() {
        #expect(SoundMode.ringingNow.timerFadeSeconds == 30)
        #expect(SoundMode.sleep.timerFadeSeconds == SleepTimer.fadeSeconds)
        let seconds = SoundMode.ringingNow.defaultDuration?.seconds ?? 0
        #expect(seconds == 600)
        let ringing = SleepTimer(start: start, duration: seconds, fadeSeconds: SoundMode.ringingNow.timerFadeSeconds)
        #expect(ringing.gain(at: start.addingTimeInterval(seconds - 60)) == 1)
        let sleep = SleepTimer(start: start, duration: 1_800, fadeSeconds: SoundMode.sleep.timerFadeSeconds)
        #expect(sleep.gain(at: start.addingTimeInterval(1_800 - 301)) == 1)
        #expect(sleep.gain(at: start.addingTimeInterval(1_800 - 299)) < 1)
    }

    @Test func durations() {
        #expect(SleepDuration.minutes(15).seconds == 900)
        #expect(SleepDuration.minutes(60).seconds == 3_600)
        #expect(SleepDuration.wholeNight.seconds == nil)
        #expect(SleepDuration.sleepChoices == [.minutes(15), .minutes(30), .minutes(45), .minutes(60), .wholeNight])
        #expect(SleepTimer.starting(.wholeNight, at: start) == nil)
        #expect(SleepTimer.starting(.minutes(30), at: start)?.end == start.addingTimeInterval(1_800))
        #expect(Set(SleepDuration.sleepChoices.map(\.id)).count == SleepDuration.sleepChoices.count)
    }
}
