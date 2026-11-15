import Foundation
import Testing
@testable import Tona

/// log2(hz / 250) × 24 is a whole number: the frequency is on the 1/24-octave grid.
private func isOnGrid(_ hz: Double) -> Bool {
    let steps = log2(hz / MatchingScale.minimumHz) * Double(MatchingScale.stepsPerOctave)
    return abs(steps - steps.rounded()) < 1e-9
}

private func isInRange(_ hz: Double) -> Bool {
    hz.isFinite && hz >= MatchingScale.minimumHz && hz <= MatchingScale.maximumHz
}

struct MatchingScaleTests {
    @Test func rangeFollowsTheGenerator() {
        #expect(MatchingScale.minimumHz == ToneGenerator.minimumHz)
        #expect(MatchingScale.maximumHz == ToneGenerator.maximumHz)
        #expect(MatchingScale.minimumHz == 250)
        #expect(MatchingScale.maximumHz == 14_000)
        #expect(MatchingScale.stepsPerOctave == 24)
    }

    @Test func endpointsMapToZeroAndOne() {
        #expect(MatchingScale.position(forHz: 250) == 0)
        #expect(MatchingScale.position(forHz: 14_000) == 1)
        #expect(MatchingScale.position(forHz: 100) == 0)
        #expect(MatchingScale.position(forHz: 20_000) == 1)
        #expect(MatchingScale.hz(atPosition: 0) == 250)
        let top = MatchingScale.hz(atPosition: 1)
        #expect(top <= 14_000)
        #expect(top > 14_000 / pow(2, 1.0 / 24))   // the last grid step under the top
        #expect(isOnGrid(top))
    }

    @Test func positionIsLogarithmic() {
        // Each octave is the same distance on the slider.
        let a = MatchingScale.position(forHz: 500) - MatchingScale.position(forHz: 250)
        let b = MatchingScale.position(forHz: 8_000) - MatchingScale.position(forHz: 4_000)
        #expect(abs(a - b) < 1e-12)
        #expect(MatchingScale.position(forHz: 1_000) < MatchingScale.position(forHz: 1_001))
    }

    @Test func everyPositionGivesAGridFrequencyInTheRange() {
        for index in 0...1_000 {
            let hz = MatchingScale.hz(atPosition: Double(index) / 1_000)
            #expect(isInRange(hz))
            #expect(isOnGrid(hz))
        }
    }

    @Test func gridIsAQuarterSemitoneFrom250Hz() {
        #expect(MatchingScale.snapped(250) == 250)
        #expect(abs(MatchingScale.snapped(500) - 500) < 1e-9)
        #expect(abs(MatchingScale.snapped(1_000) - 1_000) < 1e-9)
        for hz in [261.0, 440, 1_234, 3_000, 4_000, 6_789, 9_999, 12_345, 13_900] {
            let snapped = MatchingScale.snapped(hz)
            #expect(isOnGrid(snapped))
            #expect(isInRange(snapped))
            // Never more than half a step away.
            #expect(abs(log2(snapped / hz)) <= 0.5 / 24 + 1e-9)
        }
    }

    @Test func positionAndFrequencyRoundTripOnTheGrid() {
        for step in 0...MatchingScale.maximumStep {
            let hz = MatchingScale.gridHz(step: step)
            #expect(isOnGrid(hz))
            #expect(MatchingScale.hz(atPosition: MatchingScale.position(forHz: hz)) == hz)
            #expect(MatchingScale.snapped(hz) == hz)
            #expect(MatchingScale.step(of: hz) == step)
        }
    }

    @Test func stepMovesOneTwentyFourthOctaveAndClampsAtBothEnds() {
        let start = MatchingScale.snapped(1_000)
        let up = MatchingScale.step(start, by: 1)
        let down = MatchingScale.step(start, by: -1)
        #expect(abs(log2(up / start) - 1.0 / 24) < 1e-9)
        #expect(abs(log2(start / down) - 1.0 / 24) < 1e-9)
        #expect(abs(MatchingScale.step(start, by: 24) - 2 * start) < 1e-6)

        #expect(MatchingScale.step(250, by: -1) == 250)
        #expect(MatchingScale.step(250, by: -1_000) == 250)
        #expect(MatchingScale.step(250, by: Int.min) == 250)
        let top = MatchingScale.hz(atPosition: 1)
        #expect(MatchingScale.step(top, by: 1) == top)
        #expect(MatchingScale.step(14_000, by: 1_000) == top)
        #expect(MatchingScale.step(14_000, by: Int.max) == top)
        #expect(MatchingScale.step(top, by: -MatchingScale.maximumStep) == 250)
    }

    @Test func octaveChoicesKeepOnlyTheRangeAndAscend() {
        #expect(MatchingScale.octaveChoices(around: 1_000) == [500, 1_000, 2_000])
        // 250 Hz has no octave under it, and 8 kHz none over it.
        #expect(MatchingScale.octaveChoices(around: 250) == [250, 500])
        #expect(MatchingScale.octaveChoices(around: 8_000) == [4_000, 8_000])
        #expect(MatchingScale.octaveChoices(around: 400) == [400, 800])
        #expect(MatchingScale.octaveChoices(around: 7_500) == [3_750, 7_500])
        #expect(MatchingScale.octaveChoices(around: 500) == [250, 500, 1_000])
        #expect(MatchingScale.octaveChoices(around: 7_000) == [3_500, 7_000, 14_000])
        for step in 0...MatchingScale.maximumStep {
            let choices = MatchingScale.octaveChoices(around: MatchingScale.gridHz(step: step))
            #expect(!choices.isEmpty)
            #expect(choices == choices.sorted())
            #expect(choices.allSatisfy { isInRange($0) })
        }
    }

    @Test func highNoteOnlyAbove12kHz() {
        #expect(!MatchingScale.showsHighNote(11_999))
        #expect(!MatchingScale.showsHighNote(12_000))
        #expect(MatchingScale.showsHighNote(12_001))
        #expect(MatchingScale.showsHighNote(MatchingScale.hz(atPosition: 1)))
        #expect(!MatchingScale.showsHighNote(MatchingScale.hz(atPosition: 0)))
        #expect(!MatchingScale.showsHighNote(.nan))
    }

    @Test func notANumberAndInfinityNeverEscapeTheRange() {
        let oneKHz = MatchingScale.position(forHz: 1_000)
        #expect(MatchingScale.position(forHz: .nan) == oneKHz)
        #expect(MatchingScale.position(forHz: .infinity) == 1)
        #expect(MatchingScale.position(forHz: -.infinity) == 0)
        #expect(MatchingScale.position(forHz: 0) == 0)
        #expect(MatchingScale.position(forHz: -5) == 0)

        let odd: [Double] = [.nan, .infinity, -.infinity, 0, -1, .greatestFiniteMagnitude, .leastNonzeroMagnitude]
        for value in odd {
            #expect(isInRange(MatchingScale.hz(atPosition: value)))
            #expect(isInRange(MatchingScale.snapped(value)))
            #expect(isInRange(MatchingScale.step(value, by: 1)))
            #expect(isInRange(MatchingScale.step(value, by: -1)))
            let position = MatchingScale.position(forHz: value)
            #expect(position >= 0 && position <= 1)
            let choices = MatchingScale.octaveChoices(around: value)
            #expect(!choices.isEmpty)
            #expect(choices.allSatisfy { isInRange($0) })
        }
        #expect(abs(MatchingScale.hz(atPosition: .nan) - 1_000) < 1e-9)
        #expect(abs(MatchingScale.snapped(.nan) - 1_000) < 1e-9)
    }
}
