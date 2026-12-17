// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/MaskV5/TriggerLevelMeter.swift @ 2c4107c7
import Foundation

/// One RBJ biquad section, Q 0.707, in transposed direct form II. The
/// coefficients are computed in Double and stored as Float. Scalar state
/// only: `process` allocates nothing and can run per sample on an audio
/// thread. The default value passes its input through unchanged.
struct BandSection {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    var z1: Float = 0, z2: Float = 0

    /// High-pass at `cutoff` Hz (at least 20 Hz) for sample rate `rate`.
    static func highpass(_ cutoff: Double, _ rate: Double) -> BandSection {
        let w0 = 2 * Double.pi * max(20, cutoff) / rate
        let cosw = cos(w0), alpha = sin(w0) / (2 * 0.707), a0 = 1 + alpha
        return BandSection(b0: Float((1 + cosw) / 2 / a0), b1: Float(-(1 + cosw) / a0), b2: Float((1 + cosw) / 2 / a0),
                           a1: Float(-2 * cosw / a0), a2: Float((1 - alpha) / a0))
    }

    /// Low-pass at `cutoff` Hz (at most 100 Hz under half the rate) for sample rate `rate`.
    static func lowpass(_ cutoff: Double, _ rate: Double) -> BandSection {
        let w0 = 2 * Double.pi * min(rate / 2 - 100, cutoff) / rate
        let cosw = cos(w0), alpha = sin(w0) / (2 * 0.707), a0 = 1 + alpha
        return BandSection(b0: Float((1 - cosw) / 2 / a0), b1: Float((1 - cosw) / a0), b2: Float((1 - cosw) / 2 / a0),
                           a1: Float(-2 * cosw / a0), a2: Float((1 - alpha) / a0))
    }

    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

/// An offline, one-shot level comparison in a band: how far a sound stands
/// out from the sound just before it. Band-pass (`BandSection` high-pass then
/// low-pass), mean square per 10 ms block, the median block as the level
/// before. Levels are dB of mean-square power relative to digital full scale
/// (dBFS), not dB SPL. `measure` allocates and sorts: never call it on an
/// audio thread.
enum BandLevelMeter {
    /// The sound's own level over the sound before it, dB: power above the
    /// background, so the background is not counted twice.
    struct Reading: Equatable, Sendable {
        var aboveDB: Float
        /// The sound's level: the mean of its three loudest blocks.
        var soundDB: Float
        /// The level before the sound: the median block.
        var backgroundDB: Float
    }

    /// Levels are compared in blocks of 10 ms.
    static let blockSeconds = 0.01
    /// The sound before: the median block of this much just before the sound.
    static let backgroundSeconds = 0.8
    /// Left out between the background and the sound, for an early onset estimate.
    static let guardSeconds = 0.06
    /// Lets the band filter settle before the background is measured.
    static let settleSeconds = 0.05
    /// The longest part of the sound a caller should pass.
    static let soundSeconds = 0.4

    /// `samples` begin `settleSeconds + backgroundSeconds + guardSeconds`
    /// before the sound, which runs from `soundStart` to the end. Nil
    /// without enough material before the sound or of the sound itself.
    static func measure(_ samples: [Float], sampleRate: Double, lowHz: Double, highHz: Double,
                        soundStart: Int) -> Reading? {
        samples.withUnsafeBufferPointer {
            BandLevelMeter.measure($0, sampleRate: sampleRate, lowHz: lowHz, highHz: highHz, soundStart: soundStart)
        }
    }

    /// The same, read from a buffer.
    static func measure(_ samples: UnsafeBufferPointer<Float>, sampleRate: Double, lowHz: Double, highHz: Double,
                        soundStart: Int) -> Reading? {
        guard sampleRate > 0, soundStart > 0, soundStart < samples.count else { return nil }
        var highpass = BandSection.highpass(lowHz, sampleRate)
        var lowpass = BandSection.lowpass(highHz, sampleRate)
        let block = max(1, Int(sampleRate * blockSeconds))
        let settle = Int(sampleRate * settleSeconds)
        let backgroundEnd = soundStart - Int(sampleRate * guardSeconds)
        var background: [Float] = [], sound: [Float] = []
        var sum: Float = 0, filled = 0
        for i in 0..<samples.count {
            let x = samples[i].isFinite ? samples[i] : 0
            let y = lowpass.process(highpass.process(x))
            guard i >= settle else { continue }
            sum += y * y
            filled += 1
            guard filled == block else { continue }
            let start = i + 1 - block
            if i < backgroundEnd { background.append(sum / Float(block)) }
            else if start >= soundStart { sound.append(sum / Float(block)) }
            sum = 0; filled = 0
        }
        guard background.count >= 10, !sound.isEmpty else { return nil }
        background.sort()
        let backgroundPower = max(background[background.count / 2], 1e-12)
        let loudest = sound.sorted(by: >).prefix(3)
        let soundPower = max(loudest.reduce(0, +) / Float(loudest.count), 1e-12)
        let own = max(soundPower - backgroundPower, backgroundPower * 1e-4)
        return Reading(aboveDB: 10 * log10f(own / backgroundPower),
                       soundDB: 10 * log10f(soundPower),
                       backgroundDB: 10 * log10f(backgroundPower))
    }
}
