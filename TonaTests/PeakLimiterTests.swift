// Kopierad (utdrag) från Misoki: MisokiTests/HearThroughDynamicsTests.swift @ 2c4107c7
import XCTest
@testable import Tona

final class PeakLimiterTests: XCTestCase {

    private let sr: Double = 48_000

    func testLimiterPassesQuietSignalUntouched() {
        var lim = PeakLimiter()
        lim.prepare(sampleRate: sr)
        for _ in 0..<1000 {
            let (l, r) = lim.process(0.1, -0.1)
            XCTAssertEqual(l, 0.1, accuracy: 1e-6)
            XCTAssertEqual(r, -0.1, accuracy: 1e-6)
        }
        XCTAssertEqual(lim.limitedSamples, 0)
    }

    func testLimiterCapsFullScaleTransientAtThreshold() {
        var lim = PeakLimiter()
        lim.thresholdDB = -3
        lim.prepare(sampleRate: sr)
        // A full-scale peak: the very first sample is already down at the
        // threshold (instant attack, no peak slips through).
        let (l, _) = lim.process(1.0, 1.0)
        XCTAssertEqual(l, lim.thresholdLinear, accuracy: 1e-4)
        XCTAssertGreaterThan(lim.limitedSamples, 0)
    }

    func testLimiterSharesGainAcrossChannels() {
        var lim = PeakLimiter()
        lim.prepare(sampleRate: sr)
        // Only the left channel is hot: the right gets the SAME gain, so the
        // ratio L/R (the stereo image) stays exactly as it was.
        let (l, r) = lim.process(1.0, 0.5)
        XCTAssertEqual(r / l, 0.5, accuracy: 1e-4)
    }

    func testLimiterRecoversAfterRelease() {
        var lim = PeakLimiter()
        lim.releaseMs = 60
        lim.prepare(sampleRate: sr)
        _ = lim.process(1.0, 1.0)
        // Five release times later a quiet signal passes unchanged again.
        for _ in 0..<Int(sr * 0.3) { _ = lim.process(0.05, 0.05) }
        let (l, _) = lim.process(0.05, 0.05)
        XCTAssertEqual(l, 0.05, accuracy: 1e-4)
    }

    func testLimiterHardClampGuaranteesUnity() {
        var lim = PeakLimiter()
        lim.prepare(sampleRate: sr)
        // Even pathological input (for example a rounding error upstream)
        // never leaves ±1.
        let (l, r) = lim.process(37.0, -42.0)
        XCTAssertLessThanOrEqual(abs(l), 1.0)
        XCTAssertLessThanOrEqual(abs(r), 1.0)
    }

    func testLimiterKeepsEverySampleUnderMinusSixDB() {
        var lim = PeakLimiter()
        lim.thresholdDB = -6
        lim.prepare(sampleRate: sr)
        let ceiling = powf(10, -6.0 / 20)
        XCTAssertEqual(lim.thresholdLinear, ceiling, accuracy: 1e-6)
        // A full-scale 1 kHz sine for 0.1 s: no sample above the threshold.
        for i in 0..<Int(sr * 0.1) {
            let x = Float(sin(2 * Double.pi * 1_000 * Double(i) / sr))
            let (l, r) = lim.process(x, -x)
            XCTAssertLessThanOrEqual(abs(l), ceiling + 1e-6)
            XCTAssertLessThanOrEqual(abs(r), ceiling + 1e-6)
        }
    }

    func testLimiterTurnsNonFiniteInputIntoSilence() {
        var lim = PeakLimiter()
        lim.prepare(sampleRate: sr)
        let (l, r) = lim.process(.nan, .infinity)
        XCTAssertEqual(l, 0)
        XCTAssertEqual(r, 0)
    }
}
