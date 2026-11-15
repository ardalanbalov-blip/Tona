import Foundation

/// The matching slider's maths: a logarithmic scale from 250 Hz to 14 kHz
/// with fine steps of 1/24 octave counted from 250 Hz. Every frequency it
/// returns lies on that grid and inside the range, so the top value is the
/// last grid step under 14 kHz (about 13.85 kHz). Values that are not a
/// number never leave the range: NaN counts as 1 kHz.
enum MatchingScale {
    static let minimumHz: Double = ToneGenerator.minimumHz
    static let maximumHz: Double = ToneGenerator.maximumHz
    static let stepsPerOctave = 24
    /// Above this the matching screen says that headphones and hearing vary
    /// up there, and offers Sus.
    static let highNoteHz = 12_000.0
    /// What NaN counts as.
    static let fallbackHz = 1_000.0

    /// The range in octaves (about 5.81).
    static let octaves: Double = log2(maximumHz / minimumHz)

    /// The highest grid step inside the range (139).
    static let maximumStep: Int = Int((octaves * Double(stepsPerOctave) + 1e-9).rounded(.down))

    /// 0 at `minimumHz`, 1 at `maximumHz`, logarithmic in between. NaN gives
    /// the position of 1 kHz; values outside the range give 0 or 1.
    static func position(forHz hz: Double) -> Double {
        let value = clampedHz(hz)
        return min(1, max(0, log2(value / minimumHz) / octaves))
    }

    /// The grid frequency nearest to `position` (clamped to 0...1). NaN
    /// gives 1 kHz on the grid.
    static func hz(atPosition position: Double) -> Double {
        guard !position.isNaN else { return snapped(fallbackHz) }
        let clamped = min(1, max(0, position))
        return gridHz(step: Int((clamped * octaves * Double(stepsPerOctave)).rounded()))
    }

    /// The grid frequency nearest to `hz` (on the log scale), inside the range.
    static func snapped(_ hz: Double) -> Double {
        gridHz(step: step(of: hz))
    }

    /// `steps` grid steps (1/24 octave each) up or down from `hz` snapped,
    /// held inside the range.
    static func step(_ hz: Double, by steps: Int) -> Double {
        let bound = maximumStep + 1
        let move = min(bound, max(-bound, steps))
        return gridHz(step: step(of: hz) + move)
    }

    /// The octave check: an octave under, the choice and an octave over,
    /// keeping only those inside the range, lowest first. `hz` itself is
    /// held inside the range first, so the list is never empty.
    static func octaveChoices(around hz: Double) -> [Double] {
        let centre = clampedHz(hz)
        let tolerance = 1e-9
        return [centre / 2, centre, centre * 2].filter {
            $0 >= minimumHz * (1 - tolerance) && $0 <= maximumHz * (1 + tolerance)
        }
        .map { min(maximumHz, max(minimumHz, $0)) }
    }

    /// Above 12 kHz: the screen shows the note about high pitches.
    static func showsHighNote(_ hz: Double) -> Bool {
        !hz.isNaN && hz > highNoteHz
    }

    // MARK: - Grid

    /// The frequency of grid step `step` (0 is `minimumHz`), the step held in 0...maximumStep.
    static func gridHz(step: Int) -> Double {
        let index = min(maximumStep, max(0, step))
        return minimumHz * pow(2, Double(index) / Double(stepsPerOctave))
    }

    /// The grid step nearest to `hz`, in 0...maximumStep.
    static func step(of hz: Double) -> Int {
        let value = clampedHz(hz)
        let raw = (log2(value / minimumHz) * Double(stepsPerOctave)).rounded()
        return min(maximumStep, max(0, Int(raw)))
    }

    /// `hz` inside the range: NaN is 1 kHz, +infinity the top, anything at
    /// or under zero (and -infinity) the bottom.
    private static func clampedHz(_ hz: Double) -> Double {
        if hz.isNaN { return fallbackHz }
        return min(maximumHz, max(minimumHz, hz))
    }
}
