// Kopierad från Misoki: Misoki/Core/Audio/MaskV5/HearThroughDynamics.swift @ 2c4107c7
import Foundation

/// The last stage of Tona's output: a peak limiter that cannot be turned
/// off, only its threshold set. Nothing louder than the threshold leaves it.
///
/// Instant attack and exponential release: the envelope jumps at once to the
/// sample's peak (a limiter with an attack time lets the first transient's
/// peak through) and then falls exponentially. Gain is threshold/envelope
/// while the envelope is above the threshold, otherwise 1. Both channels get
/// the same gain (one envelope of max(|L|, |R|)), so the stereo image does
/// not move when only one channel is limited.
///
/// Instant attack gives steeper gain changes than a look-ahead limiter, but at
/// 48 kHz that is a one-sample discontinuity in the gain's slope: inaudible,
/// and better than letting the peak through. A hard clamp at ±1.0 comes last
/// as an absolute guarantee (rounding errors, non-finite input).
///
/// A plain value type with scalar state only: no allocation, no locks, callable
/// per sample on the render thread. `reset()` clears its state. Tested in
/// `TonaTests/PeakLimiterTests.swift`.
struct PeakLimiter {

    /// Threshold, dBFS (−60 ... 0). The default −3 leaves full headroom for
    /// normal material while a full-scale transient is pushed down; the owner
    /// sets Tona's own threshold.
    var thresholdDB: Float = -3 {
        didSet { thresholdLinear = powf(10, (thresholdDB.isFinite ? min(0, max(-60, thresholdDB)) : -3) / 20) }
    }
    private(set) var thresholdLinear: Float = powf(10, -3.0 / 20)

    /// Release time constant, ms. 60 ms: fast enough not to pump after a
    /// loud peak, slow enough not to distort the bass.
    var releaseMs: Double = 60

    /// The envelope, shared by left and right. Render-thread state.
    private var envelope: Float = 0
    private var releaseCoef: Float = 0.9997
    /// Diagnostics: the number of samples where the limiter lowered the gain.
    private(set) var limitedSamples: Int = 0

    mutating func prepare(sampleRate: Double) {
        // envelope *= coef per sample, so coef = exp(−1/(τ·sr))
        let tau = max(0.001, releaseMs / 1000)
        releaseCoef = Float(exp(-1.0 / (tau * max(8_000, sampleRate))))
        thresholdLinear = powf(10, (thresholdDB.isFinite ? min(0, max(-60, thresholdDB)) : -3) / 20)
    }

    mutating func reset() {
        envelope = 0
        limitedSamples = 0
    }

    /// Processes one stereo sample and returns the limited (L, R).
    @inline(__always)
    mutating func process(_ l: Float, _ r: Float) -> (Float, Float) {
        let left = l.isFinite ? l : 0
        let right = r.isFinite ? r : 0
        let peak = max(abs(left), abs(right))
        // Instant attack: the envelope is never below the current peak.
        envelope = max(peak, envelope * releaseCoef)
        var gain: Float = 1
        if envelope > thresholdLinear, envelope > 0 {
            gain = thresholdLinear / envelope
            limitedSamples &+= 1
        }
        // Hard clamp last: an absolute ceiling whatever happened before.
        let outL = min(1, max(-1, left * gain))
        let outR = min(1, max(-1, right * gain))
        return (outL, outR)
    }
}
