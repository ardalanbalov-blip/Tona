import Foundation
import Testing
@testable import Tona

/// The masking noise band, rendered sample by sample without audio hardware:
/// level, ceiling, silence, ear, ramps, finite output, the band a profile
/// gives, and the white noise and filter power under it all.
struct ShapedNoiseLayerTests {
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

    private func makeLayer(_ band: NoiseBand?) -> ShapedNoiseLayer {
        var layer = ShapedNoiseLayer()
        layer.prepare(sampleRate: rate)
        layer.configure(band)
        return layer
    }

    private func skip(_ layer: inout ShapedNoiseLayer, samples: Int) {
        for _ in 0..<samples { _ = layer.next() }
    }

    private func measure(_ layer: inout ShapedNoiseLayer, samples: Int) -> Rendered {
        var result = Rendered()
        var left = 0.0, right = 0.0
        for _ in 0..<samples {
            let (l, r) = layer.next()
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

    private static func band(_ centerHz: Double, _ widthOctaves: Double, _ level: Double,
                             _ ear: Ear = .both) -> NoiseBand {
        NoiseBand(centerHz: centerHz, widthOctaves: widthOctaves, levelDBFS: level, ear: ear)
    }

    // MARK: Level

    @Test(arguments: [250.0, 1_000, 4_000, 8_000, 19_800])
    func bandLevelIsTheRequestedRMS(centerHz: Double) {
        for width in [0.5, 1, 2] {
            var layer = makeLayer(Self.band(centerHz, width, -30))
            skip(&layer, samples: seconds(0.3))
            let measured = measure(&layer, samples: seconds(2))
            #expect(measured.finite)
            #expect(abs(measured.leftDB + 30) <= 1.5, "\(centerHz) Hz, \(width) octaves: \(measured.leftDB)")
        }
    }

    @Test func levelNeverExceedsTheLayerCeiling() {
        let ceiling = SoundSafety.layerCeilingDBFS
        let requests: [Double] = [ceiling, -5, 0, 20, Double.infinity]
        for request in requests {
            var layer = makeLayer(Self.band(4_000, 1, request))
            skip(&layer, samples: seconds(0.3))
            let measured = measure(&layer, samples: seconds(1))
            // Held at the ceiling: not above it, and not muted either.
            #expect(abs(measured.leftDB - ceiling) <= 1.5, "asked for \(request) dBFS, measured \(measured.leftDB)")
        }
    }

    @Test func nilBandIsSilence() {
        var layer = makeLayer(nil)
        #expect(layer.isSilent)
        let before = measure(&layer, samples: 4_800)
        #expect(before.leftPeak == 0 && before.rightPeak == 0)

        layer.configure(Self.band(1_000, 1, -20))
        skip(&layer, samples: seconds(0.2))
        #expect(!layer.isSilent)
        layer.configure(nil)
        skip(&layer, samples: seconds(0.5))
        #expect(layer.isSilent)
        let after = measure(&layer, samples: 4_800)
        #expect(after.leftPeak == 0 && after.rightPeak == 0)

        // A level that is not a number is silence too.
        var notANumber = makeLayer(Self.band(1_000, 1, .nan))
        let silent = measure(&notANumber, samples: 4_800)
        #expect(silent.leftPeak == 0 && silent.rightPeak == 0)
    }

    @Test func earPansTheBand() {
        var left = makeLayer(Self.band(1_000, 1, -30, .left))
        let leftStart = measure(&left, samples: seconds(0.3))
        let leftSettled = measure(&left, samples: seconds(1))
        #expect(leftStart.rightPeak == 0 && leftSettled.rightPeak == 0)
        #expect(abs(leftSettled.leftDB + 30) <= 1.5)

        var right = makeLayer(Self.band(1_000, 1, -30, .right))
        let rightStart = measure(&right, samples: seconds(0.3))
        let rightSettled = measure(&right, samples: seconds(1))
        #expect(rightStart.leftPeak == 0 && rightSettled.leftPeak == 0)
        #expect(abs(rightSettled.rightDB + 30) <= 1.5)

        var both = makeLayer(Self.band(1_000, 1, -30, .both))
        let bothMeasured = measure(&both, samples: seconds(0.5))
        #expect(bothMeasured.channelsEqual && bothMeasured.leftPeak > 0)
    }

    // MARK: Ramps

    @Test func levelChangesRamp() {
        var layer = makeLayer(Self.band(4_000, 1, -60))
        skip(&layer, samples: seconds(0.3))
        layer.configure(Self.band(4_000, 1, -20))
        // The first millisecond is still far below the new level: the level ramps, it does not jump.
        let first = measure(&layer, samples: 48)
        #expect(first.leftDB < -30, "first millisecond \(first.leftDB)")
        skip(&layer, samples: seconds(0.3))
        let settled = measure(&layer, samples: seconds(1))
        #expect(abs(settled.leftDB + 20) <= 1.5, "settled \(settled.leftDB)")
    }

    @Test func centreAndWidthChangesKeepTheLevel() {
        // A new centre or width glides: every 40 ms right after the change
        // stays at the band's level (no gap, no burst).
        let changes: [(center: Double, width: Double)] = [(4_000, 2), (2_000, 1), (8_000, 0.5)]
        for change in changes {
            var layer = makeLayer(Self.band(4_000, 1, -30))
            skip(&layer, samples: seconds(0.3))
            layer.configure(Self.band(change.center, change.width, -30))
            for window in 0..<10 {
                let measured = measure(&layer, samples: 1_920)
                #expect(measured.finite)
                #expect(abs(measured.leftDB + 30) <= 2.5,
                        "to \(change.center) Hz, \(change.width) octaves, window \(window): \(measured.leftDB)")
            }
        }
    }

    // MARK: Finite output

    @Test func outputIsFiniteForAnyBand() {
        let centers: [Double] = [0, 10, 40, 250, 4_000, 20_000, 30_000, Double.nan, Double.infinity]
        let widths: [Double] = [0, 0.1, 1, 4, 10, Double.nan, -Double.infinity]
        let levels: [Double] = [-100, -60, SoundSafety.layerCeilingDBFS, 0, Double.nan]
        var layer = makeLayer(nil)
        var finite = true
        var peak: Float = 0
        // Every combination in turn, each change abrupt.
        for center in centers {
            for width in widths {
                for level in levels {
                    layer.configure(Self.band(center, width, level))
                    let measured = measure(&layer, samples: 256)
                    finite = finite && measured.finite
                    peak = max(peak, measured.leftPeak, measured.rightPeak)
                }
            }
        }
        // Large glides at the ceiling.
        let glides: [(center: Double, width: Double)] = [(19_800, 0.1), (250, 4), (40, 0.1), (21_600, 4), (1_000, 0.1)]
        for glide in glides {
            layer.configure(Self.band(glide.center, glide.width, SoundSafety.layerCeilingDBFS))
            let measured = measure(&layer, samples: 9_600)
            finite = finite && measured.finite
            peak = max(peak, measured.leftPeak, measured.rightPeak)
        }
        #expect(finite)
        #expect(peak < 1)
    }

    // MARK: The band a profile gives

    @Test func bandFromProfile() {
        var profile = TinnitusProfile.standard()
        profile.kind = .noise
        profile.frequencyHz = 3_000
        profile.levelDBFS = -50
        profile.ear = .left
        #expect(NoiseBand.from(profile, offsetDB: -6, widthOctaves: 1)
                == NoiseBand(centerHz: 3_000, widthOctaves: 1, levelDBFS: -56, ear: .left))
        profile.kind = .tone
        #expect(NoiseBand.from(profile, offsetDB: -6, widthOctaves: 1).centerHz == 3_000)

        // Sus sounds above its lower edge: the band is centred half an octave above it.
        profile.kind = .hiss
        profile.frequencyHz = 6_000
        let hiss = NoiseBand.from(profile, offsetDB: 0, widthOctaves: 1)
        #expect(abs(hiss.centerHz - 6_000 * 2.0.squareRoot()) < 1e-9)
        profile.frequencyHz = 2_000
        let lowHiss = NoiseBand.from(profile, offsetDB: 0, widthOctaves: 1)
        #expect(abs(lowHiss.centerHz - ToneGenerator.hissLowerEdgeHz * 2.0.squareRoot()) < 1e-9)

        // Never above the layer ceiling; the width stays in the setting's range.
        profile.levelDBFS = -10
        #expect(NoiseBand.from(profile, offsetDB: 0, widthOctaves: 1).levelDBFS == SoundSafety.layerCeilingDBFS)
        profile.levelDBFS = -50
        #expect(NoiseBand.from(profile, offsetDB: 0, widthOctaves: 9).widthOctaves
                == SoundSettings.bandWidthRange.upperBound)
        #expect(NoiseBand.from(profile, offsetDB: 0, widthOctaves: 0).widthOctaves
                == SoundSettings.bandWidthRange.lowerBound)

        // Values that are not numbers take the setting's defaults, or silence for the level.
        let defaults = SoundSettings()
        let fallback = NoiseBand.from(profile, offsetDB: .nan, widthOctaves: .nan)
        #expect(fallback.levelDBFS == -50 + defaults.bandOffsetDB)
        #expect(fallback.widthOctaves == defaults.bandWidthOctaves)
        profile.levelDBFS = .nan
        #expect(NoiseBand.from(profile, offsetDB: 0, widthOctaves: 1).levelDBFS == -100)
    }

    // MARK: White noise and filter power

    @Test func whiteNoiseHasZeroMeanAndUnitVariance() {
        var noise = WhiteNoise(seed: 12_345)
        var sum = 0.0, squares = 0.0
        let count = 1_000_000
        for _ in 0..<count {
            let x = Double(noise.next())
            sum += x
            squares += x * x
        }
        let mean = sum / Double(count)
        #expect(abs(mean) < 0.01)
        #expect(abs(squares / Double(count) - mean * mean - 1) < 0.01)
        // Seed 0 (xorshift's fixed point) is replaced, so the noise never sticks at zero.
        var zero = WhiteNoise(seed: 0)
        let first = zero.next()
        #expect(first != 0)
    }

    /// The energy of the sections' impulse response, run in Float as the layer runs them.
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

    @Test func bandPowerMatchesItsFilters() {
        let bands: [(lower: Double, upper: Double)] = [(40, 120), (210, 297), (2_000, 8_000), (14_000, 21_600)]
        for band in bands {
            let high = BandSection.highpass(band.lower, rate)
            let low = BandSection.lowpass(band.upper, rate)
            let energy = Self.impulseEnergy([high, high, low, low])
            let power = WhiteNoise.power(highpassHz: band.lower, highpassSections: 2, lowpassHz: band.upper,
                                         lowpassSections: 2, sampleRate: rate)
            #expect(abs(10 * log10(energy / power)) < 0.05, "\(band.lower) ... \(band.upper) Hz")
        }
    }
}
