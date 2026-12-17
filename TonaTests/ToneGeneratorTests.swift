import Foundation
import Testing
@testable import Tona

/// The matching sound, rendered sample by sample without audio hardware:
/// frequency, level, ceiling, ear, smooth changes, finite output, the noise
/// filters' design, and the sound limits.
struct ToneGeneratorTests {
    private let rate = SoundSafety.sampleRate

    /// Each channel's RMS (dBFS) and largest magnitude over a run.
    private struct Rendered {
        var leftDB = 0.0
        var rightDB = 0.0
        var leftPeak: Float = 0
        var rightPeak: Float = 0
        var finite = true
        var channelsEqual = true
    }

    private func seconds(_ value: Double) -> Int { Int(value * rate) }

    private func makeGenerator(_ signal: ToneSignal?) -> ToneGenerator {
        var generator = ToneGenerator()
        generator.prepare(sampleRate: rate)
        generator.configure(signal)
        return generator
    }

    private func skip(_ generator: inout ToneGenerator, samples: Int) {
        for _ in 0..<samples { _ = generator.next() }
    }

    private func measure(_ generator: inout ToneGenerator, samples: Int) -> Rendered {
        var result = Rendered()
        var left = 0.0, right = 0.0
        for _ in 0..<samples {
            let (l, r) = generator.next()
            guard l.isFinite, r.isFinite else {
                result.finite = false
                continue
            }
            left += Double(l) * Double(l)
            right += Double(r) * Double(r)
            result.leftPeak = max(result.leftPeak, abs(l))
            result.rightPeak = max(result.rightPeak, abs(r))
            if l != r { result.channelsEqual = false }
        }
        let count = Double(max(1, samples))
        result.leftDB = Self.decibels(left / count)
        result.rightDB = Self.decibels(right / count)
        return result
    }

    private static func decibels(_ meanSquare: Double) -> Double {
        10 * log10(max(meanSquare, 1e-30))
    }

    private static func tone(_ hz: Double, _ level: Double, _ ear: Ear = .both) -> ToneSignal {
        ToneSignal(kind: .tone, frequencyHz: hz, levelDBFS: level, ear: ear)
    }

    // MARK: Frequency and level

    @Test(arguments: [250.0, 1_000, 4_000, 8_000, 13_000])
    func toneFrequencyIsWithinOnePercent(hz: Double) {
        var generator = makeGenerator(Self.tone(hz, -30))
        skip(&generator, samples: seconds(0.2))
        var previous = generator.next().0
        var crossings = 0
        for _ in 1..<seconds(1) {
            let sample = generator.next().0
            if (previous < 0) != (sample < 0) { crossings += 1 }
            previous = sample
        }
        let measured = Double(crossings) / 2
        #expect(abs(measured - hz) <= hz * 0.01, "requested \(hz) Hz, measured \(measured) Hz")
    }

    @Test(arguments: [-80.0, -60, -40, -20])
    func toneLevelIsTheRequestedRMS(level: Double) {
        for hz in [250.0, 1_000, 8_000] {
            var generator = makeGenerator(Self.tone(hz, level))
            skip(&generator, samples: seconds(0.2))
            let measured = measure(&generator, samples: seconds(1))
            #expect(measured.finite)
            #expect(abs(measured.leftDB - level) <= 0.5, "\(hz) Hz at \(level) dBFS measured \(measured.leftDB)")
        }
    }

    @Test(arguments: [250.0, 1_000, 4_000, 8_000, 14_000])
    func noiseAndHissLevelsAreTheRequestedRMS(hz: Double) {
        for kind in [ToneKind.noise, ToneKind.hiss] {
            var generator = makeGenerator(ToneSignal(kind: kind, frequencyHz: hz, levelDBFS: -30, ear: .both))
            skip(&generator, samples: seconds(0.5))
            let measured = measure(&generator, samples: seconds(2))
            #expect(measured.finite)
            #expect(abs(measured.leftDB + 30) <= 1.5, "\(kind.rawValue) at \(hz) Hz measured \(measured.leftDB)")
        }
    }

    @Test func levelNeverExceedsTheMatchingCeiling() {
        let ceiling = SoundSafety.matchingLevelRange.upperBound
        let requests: [Double] = [ceiling, 0, 30, Double.infinity]
        for kind in ToneKind.allCases {
            let tolerance = kind == .tone ? 0.5 : 1.5
            for request in requests {
                var generator = makeGenerator(ToneSignal(kind: kind, frequencyHz: 4_000, levelDBFS: request,
                                                         ear: .both))
                skip(&generator, samples: seconds(0.3))
                let measured = measure(&generator, samples: seconds(1))
                // Held at the ceiling: not above it, and not muted either.
                #expect(abs(measured.leftDB - ceiling) <= tolerance,
                        "\(kind.rawValue) asked for \(request) dBFS, measured \(measured.leftDB)")
            }
        }
    }

    @Test func earPansTheSound() {
        for kind in ToneKind.allCases {
            let tolerance = kind == .tone ? 0.5 : 1.5
            var left = makeGenerator(ToneSignal(kind: kind, frequencyHz: 1_000, levelDBFS: -30, ear: .left))
            let leftStart = measure(&left, samples: seconds(0.3))
            let leftSettled = measure(&left, samples: seconds(1))
            #expect(leftStart.rightPeak == 0 && leftSettled.rightPeak == 0, "\(kind.rawValue): left ear")
            #expect(abs(leftSettled.leftDB + 30) <= tolerance)

            var right = makeGenerator(ToneSignal(kind: kind, frequencyHz: 1_000, levelDBFS: -30, ear: .right))
            let rightStart = measure(&right, samples: seconds(0.3))
            let rightSettled = measure(&right, samples: seconds(1))
            #expect(rightStart.leftPeak == 0 && rightSettled.leftPeak == 0, "\(kind.rawValue): right ear")
            #expect(abs(rightSettled.rightDB + 30) <= tolerance)

            var both = makeGenerator(ToneSignal(kind: kind, frequencyHz: 1_000, levelDBFS: -30, ear: .both))
            let bothMeasured = measure(&both, samples: seconds(0.5))
            #expect(bothMeasured.channelsEqual && bothMeasured.leftPeak > 0, "\(kind.rawValue): both ears")
        }
    }

    @Test func nilIsSilence() {
        var generator = makeGenerator(nil)
        #expect(generator.isSilent)
        let before = measure(&generator, samples: 4_800)
        #expect(before.leftPeak == 0 && before.rightPeak == 0)

        generator.configure(ToneSignal(kind: .noise, frequencyHz: 1_000, levelDBFS: -20, ear: .both))
        skip(&generator, samples: seconds(0.2))
        #expect(!generator.isSilent)
        generator.configure(nil)
        skip(&generator, samples: seconds(0.5))
        #expect(generator.isSilent)
        let after = measure(&generator, samples: 4_800)
        #expect(after.leftPeak == 0 && after.rightPeak == 0)
    }

    // MARK: Smooth changes

    /// The largest step between neighbouring samples in each channel, from
    /// the last sample before a configure() change through `after` samples.
    private func largestStep(from first: ToneSignal?, to second: ToneSignal?, before: Int,
                             after: Int) -> (left: Float, right: Float) {
        var generator = makeGenerator(first)
        skip(&generator, samples: before - 1)
        var previous = generator.next()
        generator.configure(second)
        var left: Float = 0, right: Float = 0
        for _ in 0..<after {
            let sample = generator.next()
            left = max(left, abs(sample.0 - previous.0))
            right = max(right, abs(sample.1 - previous.1))
            previous = sample
        }
        return (left, right)
    }

    /// The largest step a sine with peak `amplitude`, at most `hz`, can take
    /// between neighbouring samples while its level and ear glide, with a
    /// 10 % margin. A jump in level or phase is far larger.
    private func smoothStep(peak amplitude: Double, hz: Double) -> Float {
        let glide = 1 - exp(-1 / (ToneGenerator.glideMs / 1000 * rate))
        return Float(amplitude * (2 * sin(Double.pi * hz / rate) + 2 * glide) * 1.1)
    }

    @Test func changesGlideWithoutClicks() {
        let peak = 2.0.squareRoot() * pow(10, SoundSafety.matchingLevelRange.upperBound / 20)
        // 50 periods of 250 Hz and a quarter period: the change comes at the
        // crest, where a jump would be largest.
        let crest = seconds(0.2) + 48
        let calm = smoothStep(peak: peak, hz: 250)

        let level = largestStep(from: Self.tone(250, -80), to: Self.tone(250, -20), before: crest, after: 4_800)
        #expect(level.left <= calm && level.right <= calm, "level step \(level.left)")

        let frequency = largestStep(from: Self.tone(250, -20), to: Self.tone(1_000, -20), before: crest,
                                    after: 4_800)
        let glidingUp = smoothStep(peak: peak, hz: 1_000)
        #expect(frequency.left <= glidingUp, "frequency step \(frequency.left)")

        let ear = largestStep(from: Self.tone(250, -20, .left), to: Self.tone(250, -20, .right), before: crest,
                              after: 4_800)
        #expect(ear.left <= calm && ear.right <= calm, "ear steps \(ear.left) \(ear.right)")

        let stop = largestStep(from: Self.tone(250, -20), to: nil, before: crest, after: 4_800)
        #expect(stop.left <= calm, "stop step \(stop.left)")

        // A change of kind fades the tone out before the noise comes in.
        let kind = largestStep(from: Self.tone(250, -20),
                               to: ToneSignal(kind: .noise, frequencyHz: 250, levelDBFS: -20, ear: .both),
                               before: crest, after: 240)
        #expect(kind.left <= calm, "kind step \(kind.left)")
    }

    // MARK: Finite output

    @Test func outputIsFiniteForEveryKindEarFrequencyAndLevel() {
        let kinds = ToneKind.allCases
        let ears = Ear.allCases
        let frequencies: [Double] = [250, 500, 1_000, 2_000, 4_000, 8_000, 11_000, 14_000]
        let levels: [Double] = [-80, -50, -20]
        var generator = makeGenerator(nil)
        var finite = true
        var peak: Float = 0
        // Every combination in turn, each change abrupt.
        for kind in kinds {
            for ear in ears {
                for hz in frequencies {
                    for level in levels {
                        generator.configure(ToneSignal(kind: kind, frequencyHz: hz, levelDBFS: level, ear: ear))
                        let measured = measure(&generator, samples: 512)
                        finite = finite && measured.finite
                        peak = max(peak, measured.leftPeak, measured.rightPeak)
                    }
                }
            }
        }
        // Kind, ear, frequency and level all changing at once.
        for i in 0..<300 {
            generator.configure(ToneSignal(kind: kinds[i % kinds.count],
                                           frequencyHz: frequencies[(i * 5) % frequencies.count],
                                           levelDBFS: levels[(i * 7) % levels.count],
                                           ear: ears[(i / 3) % ears.count]))
            let measured = measure(&generator, samples: 256)
            finite = finite && measured.finite
            peak = max(peak, measured.leftPeak, measured.rightPeak)
        }
        // Full glides across the range for the noise kinds.
        for kind in [ToneKind.noise, ToneKind.hiss] {
            for hz in [14_000.0, 250, 14_000, 250, 4_000] {
                generator.configure(ToneSignal(kind: kind, frequencyHz: hz, levelDBFS: -20, ear: .both))
                let measured = measure(&generator, samples: 4_800)
                finite = finite && measured.finite
                peak = max(peak, measured.leftPeak, measured.rightPeak)
            }
        }
        #expect(finite)
        #expect(peak < 1)
    }

    @Test func valuesThatAreNotNumbersStayFiniteAndInRange() {
        let frequencies: [Double] = [Double.nan, Double.infinity, -Double.infinity, 0, -5, 1e12]
        let levels: [Double] = [Double.nan, Double.infinity, -Double.infinity, 0, 40]
        var finite = true
        var peak: Float = 0
        for kind in ToneKind.allCases {
            for hz in frequencies {
                for level in levels {
                    var generator = makeGenerator(ToneSignal(kind: kind, frequencyHz: hz, levelDBFS: level,
                                                             ear: .both))
                    let measured = measure(&generator, samples: 2_400)
                    finite = finite && measured.finite
                    peak = max(peak, measured.leftPeak, measured.rightPeak)
                }
            }
            // A level that is not a number plays at the quietest level.
            var generator = makeGenerator(ToneSignal(kind: kind, frequencyHz: 4_000, levelDBFS: .nan, ear: .both))
            skip(&generator, samples: seconds(0.3))
            let measured = measure(&generator, samples: seconds(1))
            let floor = SoundSafety.matchingLevelRange.lowerBound
            #expect(abs(measured.leftDB - floor) <= (kind == .tone ? 0.5 : 1.5), "\(kind.rawValue)")
        }
        #expect(finite)
        #expect(peak < 1)
    }

    // MARK: Filter design

    /// |H(e^jω)|² of one section at `hz`.
    private static func magnitudeSquared(_ section: BandSection, hz: Double, rate: Double) -> Double {
        let w = 2 * Double.pi * hz / rate
        let b0 = Double(section.b0), b1 = Double(section.b1), b2 = Double(section.b2)
        let a1 = Double(section.a1), a2 = Double(section.a2)
        let numeratorRe = b0 + b1 * cos(w) + b2 * cos(2 * w)
        let numeratorIm = -(b1 * sin(w) + b2 * sin(2 * w))
        let denominatorRe = 1 + a1 * cos(w) + a2 * cos(2 * w)
        let denominatorIm = -(a1 * sin(w) + a2 * sin(2 * w))
        return (numeratorRe * numeratorRe + numeratorIm * numeratorIm)
            / (denominatorRe * denominatorRe + denominatorIm * denominatorIm)
    }

    /// The energy of the sections' impulse response, run in Float as the generator runs them.
    private static func impulseEnergy(_ sections: [BandSection], samples: Int = 48_000) -> Double {
        var chain = sections
        var energy = 0.0
        for i in 0..<samples {
            var y: Float = i == 0 ? 1 : 0
            for k in chain.indices { y = chain[k].process(y) }
            energy += Double(y) * Double(y)
        }
        return energy
    }

    @Test func noiseBandIsOneThirdOctaveWithExactPower() {
        let ln2 = log(2.0)
        let section = 2 * asinh(sinh(ln2 / 2 * ToneGenerator.noiseWidthOctaves) / (2.0.squareRoot() - 1).squareRoot())
            / ln2
        #expect(abs(section - ToneGenerator.noiseSectionOctaves) < 1e-9)
        for hz in [250.0, 1_000, 4_000, 8_000, 14_000] {
            let pass = ToneGenerator.bandPass(hz, sampleRate: rate)
            // The cascade's −3 dB points, scanned in steps of 1/1000 octave.
            var lowest = Double.infinity, highest = 0.0
            for step in -1_000...1_000 {
                let f = hz * exp2(Double(step) / 1_000)
                guard f < rate / 2 else { continue }
                let single = Self.magnitudeSquared(pass.section, hz: f, rate: rate)
                if single * single >= 0.5 {
                    lowest = min(lowest, f)
                    highest = max(highest, f)
                }
            }
            let width = log2(highest / lowest)
            #expect(abs(width - ToneGenerator.noiseWidthOctaves) < 0.01, "\(hz) Hz: \(width) octaves")
            let energy = Self.impulseEnergy([pass.section, pass.section])
            #expect(abs(10 * log10(energy / pass.power)) < 0.05, "\(hz) Hz")
        }
    }

    @Test func hissPowerMatchesItsFilters() {
        let top = ToneGenerator.hissUpperEdgeHz
        for edge in [ToneGenerator.hissLowerEdgeHz, 9_000, ToneGenerator.maximumHz] {
            let high = BandSection.highpass(edge, rate)
            let energy = Self.impulseEnergy([high, high, BandSection.lowpass(top, rate)])
            let power = WhiteNoise.power(highpassHz: edge, highpassSections: 2, lowpassHz: top, lowpassSections: 1,
                                         sampleRate: rate)
            #expect(abs(10 * log10(energy / power)) < 0.05, "edge \(edge) Hz")
        }
    }

    // MARK: Limits

    @Test func soundLimits() {
        #expect(SoundSafety.volumeRange == SoundSettings.volumeRange)
        #expect(SoundSafety.matchingLevelRange.contains(SoundSafety.matchingStartDBFS))
        #expect(SoundSafety.clampedLayer(.nan) == -100)
        #expect(SoundSafety.clampedLayer(-Double.infinity) == -100)
        #expect(SoundSafety.clampedLayer(Double.infinity) == SoundSafety.layerCeilingDBFS)
        #expect(SoundSafety.clampedLayer(0) == SoundSafety.layerCeilingDBFS)
        #expect(SoundSafety.clampedLayer(-40) == -40)
        #expect(SoundSafety.clampedMatching(.nan) == SoundSafety.matchingLevelRange.lowerBound)
        #expect(SoundSafety.clampedMatching(0) == SoundSafety.matchingLevelRange.upperBound)
        #expect(SoundSafety.clampedMatching(-50) == -50)
        // The master volume ramp: a value that is not a number is the quietest level, never full level.
        #expect(LevelRamp.sanitizedDB(.nan) == LevelRamp.minDB)
        #expect(LevelRamp.sanitizedDB(-Double.infinity) == -48)
        #expect(LevelRamp.sanitizedDB(Double.infinity) == LevelRamp.maxDB)
        #expect(LevelRamp.sanitizedDB(-6) == -6)
    }
}
