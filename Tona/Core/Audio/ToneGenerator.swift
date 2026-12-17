import Foundation

/// The matching sound, rendered one stereo sample at a time on the render
/// thread (`SoundRenderer`): a sine tone (Ton), white noise through a
/// one-third-octave band-pass (Brus), or white noise through a steep high-pass
/// whose edge the slider moves (Sus).
///
/// `configure` only sets targets and `next()` glides toward them, so a slider
/// never clicks: level, frequency and ear follow a one-pole (time constant
/// `glideMs`, settled in about 30 ms), the noise filters are retuned at most
/// every `retuneInterval` samples while the frequency glides, and a change of
/// kind fades the old kind out and the new one in (`switchMs` each). A sound
/// that starts from silence starts directly at its own kind, frequency and ear.
///
/// `levelDBFS` is the RMS of the mono signal before panning, clamped to
/// `SoundSafety.matchingLevelRange`. The noise kinds are normalised with their
/// filters' exact noise power (`bandPass`, `WhiteNoise.power`), so their RMS
/// matches the request as the tone's does.
///
/// A plain value type with scalar state only: no allocation, no arrays, no
/// locks. A filter state that is not finite is reset and that sample is
/// silent. Tested in `TonaTests/ToneGeneratorTests.swift`.
struct ToneGenerator {
    static let minimumHz = 250.0
    static let maximumHz = 14_000.0
    /// Sus: the slider moves the high-pass edge, never below this.
    static let hissLowerEdgeHz = 4_000.0
    /// Sus: the gentle low-pass (one section) at the top.
    static let hissUpperEdgeHz = 16_000.0
    /// Brus: the −3 dB width of the two band-pass sections together, octaves.
    static let noiseWidthOctaves = 1.0 / 3
    /// Brus: each section's own −3 dB width, octaves. Two sections in cascade
    /// are 3 dB down where one section is 1.5 dB down, which gives
    /// 2·asinh(sinh(ln 2 / 2 · noiseWidthOctaves) / √(√2 − 1)) / ln 2.
    static let noiseSectionOctaves = 0.516_317_605_094_538
    /// Level, frequency and ear glide with this time constant, ms.
    static let glideMs = 10.0
    /// A change of kind fades out, then in, over this long each, ms.
    static let switchMs = 10.0
    /// While the frequency glides, the noise filters are retuned at most this often, samples.
    static let retuneInterval = 32
    /// The frequency a request that is not a number gets, Hz.
    static let fallbackHz = 1_000.0

    private var sampleRate = SoundSafety.sampleRate
    private var inverseRate = 1 / SoundSafety.sampleRate
    private var highestHz = ToneGenerator.maximumHz
    private var glide = 0.0
    private var glideFloat: Float = 0
    private var switchStep: Float = 0

    // The targets, set by configure.
    private var targetKind: ToneKind = .tone
    private var targetHz = ToneGenerator.fallbackHz
    private var targetAmplitude: Float = 0
    private var targetLeft: Float = 1
    private var targetRight: Float = 1

    // The sound as it is now. `amplitude` is the linear RMS; exactly 0 when silent.
    private var kind: ToneKind = .tone
    private var frequency = ToneGenerator.fallbackHz
    private var amplitude: Float = 0
    private var left: Float = 1
    private var right: Float = 1
    private var switchGain: Float = 1
    private var phase = 0.0

    // Noise and its filters. Brus: section1 and section2 are the band-pass,
    // section3 passes through. Sus: two high-pass sections and the low-pass.
    private var noise = WhiteNoise(seed: 0x2545_F491)
    private var section1 = BandSection()
    private var section2 = BandSection()
    private var section3 = BandSection()
    /// The frequency the filters are tuned for.
    private var filterHz = 0.0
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
        inverseRate = 1 / rate
        highestHz = min(Self.maximumHz, 0.45 * rate)
        glide = 1 - exp(-1 / (Self.glideMs / 1000 * rate))
        glideFloat = Float(glide)
        switchStep = Float(1 / (Self.switchMs / 1000 * rate))
        targetAmplitude = 0
        amplitude = 0
        switchGain = 1
        phase = 0
        resetFilters()
    }

    /// The sound to glide to; nil fades to silence. Frequency is clamped to
    /// `minimumHz ... maximumHz` (and under 0.45 × the sample rate), level to
    /// `SoundSafety.matchingLevelRange`.
    mutating func configure(_ signal: ToneSignal?) {
        guard let signal else {
            targetAmplitude = 0
            return
        }
        targetKind = signal.kind
        targetHz = signal.frequencyHz.isNaN
            ? Self.fallbackHz
            : min(highestHz, max(Self.minimumHz, signal.frequencyHz))
        targetAmplitude = Float(pow(10, SoundSafety.clampedMatching(signal.levelDBFS) / 20))
        let gains = signal.ear.channelGains
        targetLeft = gains.left
        targetRight = gains.right
        if amplitude == 0 {
            // Nothing is audible: start at once at the new kind, frequency and
            // ear, with fresh filters, and fade in.
            kind = targetKind
            frequency = targetHz
            left = targetLeft
            right = targetRight
            switchGain = 1
            phase = 0
            resetFilters()
            retune(snap: true)
        }
    }

    /// The next stereo sample (left, right).
    mutating func next() -> (Float, Float) {
        if amplitude == 0 && targetAmplitude == 0 { return (0, 0) }

        // Level: one-pole toward the target; exact silence once faded out.
        amplitude += (targetAmplitude - amplitude) * glideFloat
        if abs(targetAmplitude - amplitude) <= targetAmplitude * 1e-4 + 1e-9 {
            amplitude = targetAmplitude
            if amplitude == 0 { return (0, 0) }
        }

        // Kind: the old kind fades out, then the new one starts directly at
        // its frequency with fresh filters and fades in.
        if kind != targetKind {
            switchGain -= switchStep
            if switchGain <= 0 {
                switchGain = 0
                kind = targetKind
                frequency = targetHz
                phase = 0
                resetFilters()
                retune(snap: true)
            }
        } else if switchGain < 1 {
            switchGain = min(1, switchGain + switchStep)
        }

        // Frequency: one-pole toward the target.
        if frequency != targetHz {
            frequency += (targetHz - frequency) * glide
            if abs(targetHz - frequency) <= targetHz * 1e-6 { frequency = targetHz }
        }

        // Ear: each channel's gain glides, so a change of ear does not click.
        if left != targetLeft {
            left += (targetLeft - left) * glideFloat
            if abs(targetLeft - left) < 1e-4 { left = targetLeft }
        }
        if right != targetRight {
            right += (targetRight - right) * glideFloat
            if abs(targetRight - right) < 1e-4 { right = targetRight }
        }

        let unit: Float
        switch kind {
        case .tone:
            phase += frequency * inverseRate
            if phase >= 1 { phase -= 1 }
            unit = Float(sin(2 * Double.pi * phase) * 1.414_213_562_373_095)
        case .noise, .hiss:
            if filterHz != frequency {
                retuneCountdown -= 1
                if retuneCountdown <= 0 { retune(snap: false) }
            }
            normalization += (targetNormalization - normalization) * normalizationGlide
            let filtered = section3.process(section2.process(section1.process(noise.next())))
            guard filtered.isFinite else {
                resetFilters()
                return (0, 0)
            }
            unit = filtered * normalization
        }
        let mono = unit * amplitude * switchGain
        return (mono * left, mono * right)
    }

    /// Tunes the noise filters for the current frequency and kind and sets the
    /// normalisation that gives the filtered noise unit RMS; `snap` sets the
    /// normalisation at once instead of letting it glide.
    private mutating func retune(snap: Bool) {
        filterHz = frequency
        retuneCountdown = Self.retuneInterval
        let power: Double
        switch kind {
        case .tone:
            return
        case .noise:
            let pass = Self.bandPass(frequency, sampleRate: sampleRate)
            Self.setCoefficients(&section1, from: pass.section)
            Self.setCoefficients(&section2, from: pass.section)
            Self.setCoefficients(&section3, from: BandSection())
            power = pass.power
        case .hiss:
            let edge = min(highestHz, max(Self.hissLowerEdgeHz, frequency))
            let top = min(0.45 * sampleRate, Self.hissUpperEdgeHz)
            let highpass = BandSection.highpass(edge, sampleRate)
            Self.setCoefficients(&section1, from: highpass)
            Self.setCoefficients(&section2, from: highpass)
            Self.setCoefficients(&section3, from: BandSection.lowpass(top, sampleRate))
            power = WhiteNoise.power(highpassHz: edge, highpassSections: 2, lowpassHz: top, lowpassSections: 1,
                                     sampleRate: sampleRate)
        }
        targetNormalization = power.isFinite && power > 0 ? Float(1 / power.squareRoot()) : 1
        if snap { normalization = targetNormalization }
    }

    private mutating func resetFilters() {
        section1.z1 = 0; section1.z2 = 0
        section2.z1 = 0; section2.z2 = 0
        section3.z1 = 0; section3.z2 = 0
    }

    /// New coefficients, the same state: the filter keeps running through a glide.
    private static func setCoefficients(_ section: inout BandSection, from tuned: BandSection) {
        section.b0 = tuned.b0
        section.b1 = tuned.b1
        section.b2 = tuned.b2
        section.a1 = tuned.a1
        section.a2 = tuned.a2
    }

    /// Brus: one RBJ band-pass section (constant 0 dB peak gain) centred on
    /// `centerHz` with the width `noiseSectionOctaves`, and the exact power of
    /// unit white noise after two such sections in cascade.
    ///
    /// RBJ's bandwidth form, α = sin ω0 · sinh(ln 2 / 2 · BW · ω0 / sin ω0),
    /// keeps the width in octaves up to 14 kHz. The cascade's power is
    /// α(1 + 2α) / (2(1 + α)²): the bilinear transform maps the power integral
    /// onto the analog prototype's, which has this closed form. For a narrow
    /// band it is π·Δf / (2·fs), Δf each section's width in Hz.
    static func bandPass(_ centerHz: Double, sampleRate: Double) -> (section: BandSection, power: Double) {
        let w0 = 2 * Double.pi * centerHz / sampleRate
        let s = sin(w0)
        let alpha = s * sinh(log(2.0) / 2 * noiseSectionOctaves * w0 / s)
        let a0 = 1 + alpha
        let section = BandSection(b0: Float(alpha / a0), b1: 0, b2: Float(-alpha / a0),
                                  a1: Float(-2 * cos(w0) / a0), a2: Float((1 - alpha) / a0))
        return (section, alpha * (1 + 2 * alpha) / (2 * a0 * a0))
    }
}
