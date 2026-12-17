import Foundation

/// Tona's fixed sound limits, in one place. Levels are dB relative to digital
/// full scale (dBFS), not dB SPL: Tona does not know how loud the headphones
/// play, so it never says it does.
enum SoundSafety {
    /// The engine's sample rate, Hz.
    static let sampleRate: Double = 48_000
    /// The peak limiter's threshold, dBFS peak. The limiter is the last stage:
    /// nothing louder ever leaves Tona.
    static let limiterThresholdDB: Float = -6
    /// The RMS ceiling for any single layer's requested level, dBFS.
    static let layerCeilingDBFS: Double = -18
    /// The matching sound's level range, dBFS RMS (`ToneGenerator`).
    static let matchingLevelRange: ClosedRange<Double> = -80 ... -20
    /// Matching starts quiet; the user raises the level.
    static let matchingStartDBFS: Double = -70
    /// The master volume's range, dB: the same range as the saved setting.
    static let volumeRange: ClosedRange<Double> = SoundSettings.volumeRange

    /// A layer's level at or under `layerCeilingDBFS` and at or over −100 dBFS
    /// (silence); a value that is not a number becomes −100.
    static func clampedLayer(_ dbfs: Double) -> Double {
        dbfs.isNaN ? -100 : min(layerCeilingDBFS, max(-100, dbfs))
    }

    /// A matching level inside `matchingLevelRange`; a value that is not a
    /// number becomes the quietest level.
    static func clampedMatching(_ dbfs: Double) -> Double {
        dbfs.isNaN
            ? matchingLevelRange.lowerBound
            : min(matchingLevelRange.upperBound, max(matchingLevelRange.lowerBound, dbfs))
    }
}
