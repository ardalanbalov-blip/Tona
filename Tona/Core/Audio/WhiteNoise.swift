import Foundation

/// White noise for the render thread: Marsaglia's xorshift32, mapped to a
/// uniform value in −√3 ..< √3, which has mean 0 and variance 1. A plain value
/// type with one word of state: no allocation, no locks, and the same sequence
/// for the same seed (the tests rely on that).
struct WhiteNoise {
    private var state: UInt32

    /// Seed 0, xorshift's one fixed point, is replaced by a fixed non-zero seed.
    init(seed: UInt32 = 0x2545_F491) {
        state = seed == 0 ? 0x2545_F491 : seed
    }

    /// The next sample: uniform, mean 0, variance 1.
    @inline(__always)
    mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        // Int32 / 2^31 is uniform in −1 ..< 1 (variance 1/3); × √3 gives variance 1.
        return Float(Int32(bitPattern: state)) * (1.732_050_8 / 2_147_483_648)
    }
}

extension WhiteNoise {
    /// The mean square of unit white noise after `highpassSections` high-pass
    /// sections at `highpassHz` and `lowpassSections` low-pass sections at
    /// `lowpassHz`, each built as `BandSection.highpass` / `.lowpass` build them
    /// (RBJ, Q 0.707, the same cutoff limits) for `sampleRate`. Meant for at
    /// least one section of each kind: the cutoffs bound the integration.
    ///
    /// Each RBJ section is the bilinear transform of its analog prototype,
    /// prewarped at its cutoff, so the digital response at ω equals the
    /// prototype's at v = tan(ω/2) / tan(ω0/2). The power (1/π)∫₀^π |H|² dω then
    /// becomes (2/π)∫ |H(Ω)|² Ω/(1 + Ω²) d(ln Ω) with Ω = tan(ω/2): smooth in
    /// ln Ω and negligible six natural-log units beyond the cutoffs, so the
    /// midpoint rule with 48 points is exact to far better than 0.01 dB.
    /// Scalars only, no allocation: safe on the render thread.
    static func power(highpassHz: Double, highpassSections: Int, lowpassHz: Double, lowpassSections: Int,
                      sampleRate: Double) -> Double {
        let rate = sampleRate.isFinite ? max(8_000, sampleRate) : SoundSafety.sampleRate
        guard highpassHz.isFinite, lowpassHz.isFinite else { return 1 }
        let highEdge = tan(Double.pi * max(20, highpassHz) / rate)
        let lowEdge = tan(Double.pi * min(rate / 2 - 100, lowpassHz) / rate)
        guard highEdge > 0, lowEdge > 0, highEdge.isFinite, lowEdge.isFinite else { return 1 }
        let inverseQ2 = 1 / (0.707 * 0.707)
        let lower = log(highEdge) - 6
        let upper = max(lower + 1, log(lowEdge) + 6)
        let count = 48
        let step = (upper - lower) / Double(count)
        let ratio = exp(step)
        var omega = exp(lower + step / 2)
        var sum = 0.0
        for _ in 0..<count {
            var value = omega / (1 + omega * omega)
            let h = (omega / highEdge) * (omega / highEdge)
            let high = h * h / ((1 - h) * (1 - h) + h * inverseQ2)
            for _ in 0..<max(0, highpassSections) { value *= high }
            let l = (omega / lowEdge) * (omega / lowEdge)
            let low = 1 / ((1 - l) * (1 - l) + l * inverseQ2)
            for _ in 0..<max(0, lowpassSections) { value *= low }
            sum += value
            omega *= ratio
        }
        let power = 2 / Double.pi * sum * step
        return power.isFinite && power > 0 ? power : 1
    }
}
