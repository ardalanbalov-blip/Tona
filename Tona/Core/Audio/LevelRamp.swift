// Kopierad från Misoki: Misoki/Core/Audio/HearThroughPlaybackLevel.swift @ 2c4107c7
import Foundation

/// A one-pole gain ramp toward a level in dB, owned by the render thread:
/// scalar state only, no allocation or locks, so it can run per sample. The
/// same gain applies to both channels. The peak limiter comes after it.
struct LevelRamp {
    private var gain: Float = 1
    private var coefficient: Float = 0
    private var target: Float = 1

    /// The ramp's ceiling: it never makes the sound louder than it is.
    static let maxDB = 0.0
    /// The ramp's floor, dB.
    static let minDB = -48.0

    /// The level clamped to `minDB` ... `maxDB`; a value that is not a number
    /// becomes `minDB` (the quietest level, never full level).
    static func sanitizedDB(_ value: Double) -> Double {
        value.isNaN ? minDB : min(maxDB, max(minDB, value))
    }

    /// Sets the time constant and starts at unity gain. Call `jump()` after
    /// the first `configure` to start at the target instead of ramping to it.
    mutating func prepare(sampleRate: Double, rampMs: Double = 20) {
        setRamp(ms: rampMs, sampleRate: sampleRate)
        gain = 1
    }

    /// Time constant of the ramp, ms (1 ... 1000).
    mutating func setRamp(ms: Double, sampleRate: Double) {
        let rate = sampleRate.isFinite ? max(8_000, sampleRate) : 48_000
        let seconds = (ms.isFinite ? min(1_000, max(1, ms)) : 20) / 1000
        coefficient = Float(1 - exp(-1 / (seconds * rate)))
    }

    /// The level to ramp toward; `muted` ramps to silence.
    mutating func configure(db: Double, muted: Bool) {
        target = muted ? 0 : Float(pow(10, Self.sanitizedDB(db) / 20))
    }

    /// The gain jumps to the target at once, without a ramp.
    mutating func jump() {
        gain = target
    }

    /// The gain for the next sample, one step closer to the target.
    mutating func nextGain() -> Float {
        gain += (target - gain) * coefficient
        return gain
    }
}
