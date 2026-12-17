import Foundation

/// The noise band that masks the tinnitus in every mode, rendered one stereo
/// sample at a time on the render thread (`SoundRenderer`): white noise through
/// two Butterworth high-pass sections at centre·2^(−w/2) (at least `lowestHz`)
/// and two low-pass sections at centre·2^(w/2) (at most `highestFraction` of
/// the sample rate), normalised to unit RMS with the filters' exact noise power
/// (`WhiteNoise.power`), then set to the band's level and ear.
///
/// Level and ear ramp with a one-pole (time constant `rampMs`, settled in about
/// 50 ms). A new centre or width glides the same way in log frequency, the
/// filters being retuned at most every `retuneInterval` samples, so dragging the
/// width slider neither clicks nor dips. A band that starts from silence starts
/// with fresh (reset) filters directly at its own centre and width and fades in.
/// nil fades to silence; once silent, `next()` returns exact zeros without
/// running the filters.
///
/// A plain value type with scalar state only: no allocation, no arrays, no
/// locks. A filter state that is not finite is reset and that sample is
/// silent. Tested in `TonaTests/ShapedNoiseLayerTests.swift`.
struct ShapedNoiseLayer {
    /// The lowest high-pass edge, Hz.
    static let lowestHz = 40.0
    /// The highest low-pass edge, as a fraction of the sample rate.
    static let highestFraction = 0.45
    /// The widths the layer plays, octaves (the setting's range lies inside).
    static let widthRange: ClosedRange<Double> = 0.1 ... 4
    /// Level, ear, centre and width ramp with this time constant, ms.
    static let rampMs = 17.0
    /// While the centre or width glides, the filters are retuned at most this often, samples.
    static let retuneInterval = 32
    /// The centre a band that is not a number gets, Hz.
    static let fallbackHz = 4_000.0

    private var sampleRate = SoundSafety.sampleRate
    private var highestHz = ShapedNoiseLayer.highestFraction * SoundSafety.sampleRate
    private var ramp = 0.0
    private var rampFloat: Float = 0

    // The targets, set by configure. The centre is kept as log2(Hz).
    private var targetAmplitude: Float = 0
    private var targetLeft: Float = 1
    private var targetRight: Float = 1
    private var targetLogCenter = log2(ShapedNoiseLayer.fallbackHz)
    private var targetWidth = 1.0

    // The band as it is now. `amplitude` is the linear RMS; exactly 0 when silent.
    private var amplitude: Float = 0
    private var left: Float = 1
    private var right: Float = 1
    private var logCenter = log2(ShapedNoiseLayer.fallbackHz)
    private var width = 1.0

    // Noise and its filters.
    private var noise = WhiteNoise(seed: 0x9E37_79B9)
    private var high1 = BandSection()
    private var high2 = BandSection()
    private var low1 = BandSection()
    private var low2 = BandSection()
    /// The centre and width the filters are tuned for.
    private var tunedLogCenter = 0.0
    private var tunedWidth = 0.0
    private var retuneCountdown = 0
    /// 1 / the filters' RMS gain for unit white noise; glides over about 32
    /// samples so a retune does not step the level.
    private var normalization: Float = 1
    private var targetNormalization: Float = 1
    private let normalizationGlide: Float = 0.03

    init() {
        prepare(sampleRate: SoundSafety.sampleRate)
    }

    /// True when nothing is playing and nothing is fading.
    var isSilent: Bool { amplitude == 0 && targetAmplitude == 0 }

    /// Sets the sample rate and resets to silence.
    mutating func prepare(sampleRate: Double) {
        let rate = sampleRate.isFinite && sampleRate >= 8_000 ? sampleRate : SoundSafety.sampleRate
        self.sampleRate = rate
        highestHz = Self.highestFraction * rate
        ramp = 1 - exp(-1 / (Self.rampMs / 1000 * rate))
        rampFloat = Float(ramp)
        targetAmplitude = 0
        amplitude = 0
        resetFilters()
    }

    /// The band to ramp to; nil fades to silence. The level is held under
    /// `SoundSafety.layerCeilingDBFS` (−100 dBFS or a level that is not a
    /// number is silence), the centre inside `lowestHz ... highestFraction ×
    /// rate`, the width inside `widthRange`.
    mutating func configure(_ band: NoiseBand?) {
        guard let band else {
            targetAmplitude = 0
            return
        }
        let level = SoundSafety.clampedLayer(band.levelDBFS)
        targetAmplitude = level <= -100 ? 0 : Float(pow(10, level / 20))
        let gains = band.ear.channelGains
        targetLeft = gains.left
        targetRight = gains.right
        let center = band.centerHz.isNaN ? Self.fallbackHz : min(highestHz, max(Self.lowestHz, band.centerHz))
        targetLogCenter = log2(center)
        targetWidth = band.widthOctaves.isNaN
            ? 1
            : min(Self.widthRange.upperBound, max(Self.widthRange.lowerBound, band.widthOctaves))
        if amplitude == 0 {
            // Nothing is audible: start at once at the new centre, width and
            // ear, with fresh filters, and fade in.
            logCenter = targetLogCenter
            width = targetWidth
            left = targetLeft
            right = targetRight
            resetFilters()
            retune(snap: true)
        }
    }

    /// The next stereo sample (left, right).
    mutating func next() -> (Float, Float) {
        if amplitude == 0 && targetAmplitude == 0 { return (0, 0) }

        // Level: one-pole toward the target; exact silence once faded out.
        amplitude += (targetAmplitude - amplitude) * rampFloat
        if abs(targetAmplitude - amplitude) <= targetAmplitude * 1e-4 + 1e-9 {
            amplitude = targetAmplitude
            if amplitude == 0 { return (0, 0) }
        }

        // Ear: each channel's gain ramps, so a change of ear does not click.
        if left != targetLeft {
            left += (targetLeft - left) * rampFloat
            if abs(targetLeft - left) < 1e-4 { left = targetLeft }
        }
        if right != targetRight {
            right += (targetRight - right) * rampFloat
            if abs(targetRight - right) < 1e-4 { right = targetRight }
        }

        // Centre and width: one-pole toward the target, the filters retuned
        // at most every `retuneInterval` samples.
        if logCenter != targetLogCenter {
            logCenter += (targetLogCenter - logCenter) * ramp
            if abs(targetLogCenter - logCenter) < 1e-6 { logCenter = targetLogCenter }
        }
        if width != targetWidth {
            width += (targetWidth - width) * ramp
            if abs(targetWidth - width) < 1e-6 { width = targetWidth }
        }
        if logCenter != tunedLogCenter || width != tunedWidth {
            retuneCountdown -= 1
            if retuneCountdown <= 0 { retune(snap: false) }
        }

        normalization += (targetNormalization - normalization) * normalizationGlide
        let filtered = low2.process(low1.process(high2.process(high1.process(noise.next()))))
        guard filtered.isFinite else {
            resetFilters()
            return (0, 0)
        }
        let mono = filtered * normalization * amplitude
        return (mono * left, mono * right)
    }

    /// Tunes the filters for the current centre and width and sets the
    /// normalisation that gives the filtered noise unit RMS; `snap` sets the
    /// normalisation at once instead of letting it glide.
    private mutating func retune(snap: Bool) {
        tunedLogCenter = logCenter
        tunedWidth = width
        retuneCountdown = Self.retuneInterval
        let center = exp2(logCenter)
        let lowerHz = max(Self.lowestHz, center * exp2(-width / 2))
        let upperHz = min(highestHz, center * exp2(width / 2))
        let highpass = BandSection.highpass(lowerHz, sampleRate)
        let lowpass = BandSection.lowpass(upperHz, sampleRate)
        Self.setCoefficients(&high1, from: highpass)
        Self.setCoefficients(&high2, from: highpass)
        Self.setCoefficients(&low1, from: lowpass)
        Self.setCoefficients(&low2, from: lowpass)
        let power = WhiteNoise.power(highpassHz: lowerHz, highpassSections: 2, lowpassHz: upperHz,
                                     lowpassSections: 2, sampleRate: sampleRate)
        targetNormalization = power.isFinite && power > 0 ? Float(1 / power.squareRoot()) : 1
        if snap { normalization = targetNormalization }
    }

    private mutating func resetFilters() {
        high1.z1 = 0; high1.z2 = 0
        high2.z1 = 0; high2.z2 = 0
        low1.z1 = 0; low1.z2 = 0
        low2.z1 = 0; low2.z2 = 0
    }

    /// New coefficients, the same state: the filter keeps running through a glide.
    private static func setCoefficients(_ section: inout BandSection, from tuned: BandSection) {
        section.b0 = tuned.b0
        section.b1 = tuned.b1
        section.b2 = tuned.b2
        section.a1 = tuned.a1
        section.a2 = tuned.a2
    }
}
