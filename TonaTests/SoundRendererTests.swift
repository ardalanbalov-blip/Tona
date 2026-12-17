import AVFoundation
import Foundation
import Testing
@testable import Tona

/// The mixer through its manual render path (`render(frames:left:right:)`),
/// with synthetic loops: no audio hardware, no files.
struct SoundRendererTests {
    private let rate = 48_000.0

    /// Renders `seconds` in blocks of `block` frames, as the node would.
    /// Every sample starts as NaN, so a sample render did not write shows up.
    private func render(_ renderer: SoundRenderer, seconds: Double, block: Int = 512) -> (left: [Float], right: [Float]) {
        let total = Int(seconds * rate)
        var left: [Float] = []
        var right: [Float] = []
        left.reserveCapacity(total)
        right.reserveCapacity(total)
        let l = UnsafeMutablePointer<Float>.allocate(capacity: block)
        let r = UnsafeMutablePointer<Float>.allocate(capacity: block)
        defer {
            l.deallocate()
            r.deallocate()
        }
        var done = 0
        while done < total {
            let count = min(block, total - done)
            l.initialize(repeating: .nan, count: count)
            r.initialize(repeating: .nan, count: count)
            renderer.render(frames: count, left: l, right: r)
            left.append(contentsOf: UnsafeBufferPointer(start: l, count: count))
            right.append(contentsOf: UnsafeBufferPointer(start: r, count: count))
            done += count
        }
        return (left, right)
    }

    private func constantLoop(_ value: Float, frames: Int = 4_800) throws -> RecordedMaskLoop {
        try RecordedMaskLoop(left: [Float](repeating: value, count: frames),
                             right: [Float](repeating: value, count: frames), fadeFrames: 0)
    }

    private func largestStep(_ samples: [Float], from previous: Float? = nil) -> Float {
        var largest: Float = 0
        var last = previous ?? samples.first ?? 0
        for sample in samples {
            largest = max(largest, abs(sample - last))
            last = sample
        }
        return largest
    }

    private var ceiling: Float { powf(10, SoundSafety.limiterThresholdDB / 20) }

    @Test func silentUntilFadeIn() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        #expect(renderer.isFadedOut)
        renderer.setNature(try constantLoop(0.25), gain: 1)
        let out = render(renderer, seconds: 1)
        #expect(out.left.allSatisfy { $0 == 0 })
        #expect(out.right.allSatisfy { $0 == 0 })
    }

    @Test func fadeInStartsFromSilenceWithoutAJump() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(0.25), gain: 1)
        // Rendered while silent, so the nature sound's own rise is over before the fade.
        _ = render(renderer, seconds: 4)
        renderer.fadeIn(ms: 200)
        let out = render(renderer, seconds: 0.5)
        #expect(abs(out.left[0]) < 0.001)
        #expect(largestStep(out.left, from: 0) < 0.001)
        #expect(abs(out.left[out.left.count - 1] - 0.25) < 0.005)
        #expect(abs(out.right[out.right.count - 1] - 0.25) < 0.005)
        #expect(!renderer.isFadedOut)
    }

    @Test func fadeOutEndsAtExactZero() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(-0.3), gain: 1)
        renderer.fadeIn(ms: 50)
        let playing = render(renderer, seconds: 3)
        renderer.fadeOut(ms: 100)
        let out = render(renderer, seconds: 0.3)
        #expect(largestStep(out.left, from: playing.left[playing.left.count - 1]) < 0.001)
        var falling = true
        for index in 1..<out.left.count where abs(out.left[index]) > abs(out.left[index - 1]) { falling = false }
        #expect(falling)
        let end = Int(0.11 * rate)
        #expect(out.left[end...].allSatisfy { $0 == 0 })
        #expect(out.right[end...].allSatisfy { $0 == 0 })
        #expect(renderer.isFadedOut)
    }

    @Test func fadeInDuringAFadeOutContinuesFromWhereItIs() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(0.2), gain: 1)
        renderer.fadeIn(ms: 10)
        _ = render(renderer, seconds: 3)
        renderer.fadeOut(ms: 600)
        let fading = render(renderer, seconds: 0.3)
        renderer.fadeIn(ms: 600)
        let back = render(renderer, seconds: 0.5)
        #expect(largestStep(back.left, from: fading.left[fading.left.count - 1]) < 0.001)
    }

    @Test func outputNeverExceedsTheLimiterThreshold() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        // A full-scale square wave pushed far over the ceiling, plus both generators.
        var square = [Float](repeating: 0, count: 4_800)
        for index in square.indices { square[index] = (index / 24) % 2 == 0 ? 1 : -1 }
        renderer.setNature(try RecordedMaskLoop(left: square, right: Array(square.reversed()), fadeFrames: 0),
                           gain: SoundRenderer.maxNatureGain)
        renderer.setTone(ToneSignal(kind: .tone, frequencyHz: 1_000, levelDBFS: 0, ear: .both))
        renderer.setNoiseBand(NoiseBand(centerHz: 4_000, widthOctaves: 1, levelDBFS: 0, ear: .both))
        renderer.setVolumeDB(0)
        renderer.setRoomOffsetDB(10)
        renderer.fadeIn(ms: 10)
        let out = render(renderer, seconds: 3)
        let bound = ceiling * 1.0001
        #expect(out.left.allSatisfy { $0.isFinite && abs($0) <= bound })
        #expect(out.right.allSatisfy { $0.isFinite && abs($0) <= bound })
        // The limiter works at the ceiling; it does not just mute.
        #expect(out.left.contains { abs($0) > ceiling * 0.9 })
    }

    @Test func extremeInputsStayFiniteAndUnderTheCeiling() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: .nan)
        #expect(renderer.preparedSampleRate == SoundSafety.sampleRate)
        let huge = [Float](repeating: .greatestFiniteMagnitude, count: 64)
        renderer.setNature(try RecordedMaskLoop(left: huge, right: huge.map { -$0 }, fadeFrames: 0), gain: .infinity)
        renderer.setVolumeDB(.infinity)
        renderer.setRoomOffsetDB(.nan)
        renderer.setTimerGain(.nan)
        renderer.setTone(ToneSignal(kind: .tone, frequencyHz: .infinity, levelDBFS: .nan, ear: .both))
        renderer.setNoiseBand(NoiseBand(centerHz: .nan, widthOctaves: .infinity, levelDBFS: 1e300, ear: .left))
        renderer.fadeIn(ms: .nan)
        var out = render(renderer, seconds: 1)
        #expect(out.left.allSatisfy { $0.isFinite && abs($0) <= ceiling * 1.0001 })
        #expect(out.right.allSatisfy { $0.isFinite && abs($0) <= ceiling * 1.0001 })

        renderer.setTone(ToneSignal(kind: .hiss, frequencyHz: -5, levelDBFS: -.infinity, ear: .right))
        renderer.setNoiseBand(NoiseBand(centerHz: 1e12, widthOctaves: -3, levelDBFS: .nan, ear: .both))
        renderer.setNature(try constantLoop(0.1), gain: .nan, crossfadeSeconds: .infinity)
        renderer.setNatureGain(-1)
        renderer.setVolumeDB(-.infinity)
        renderer.setRoomOffsetDB(-1e9)
        renderer.setTimerGain(-.infinity)
        out = render(renderer, seconds: 1)
        #expect(out.left.allSatisfy { $0.isFinite && abs($0) <= ceiling * 1.0001 })
        #expect(out.right.allSatisfy { $0.isFinite && abs($0) <= ceiling * 1.0001 })
    }

    @Test func natureSwapCrossfadesWithoutAJump() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(0.2), gain: 1)
        renderer.fadeIn(ms: 20)
        let before = render(renderer, seconds: 4)
        let settled = before.left[before.left.count - 1]
        #expect(abs(settled - 0.2) < 0.001)
        // Cut over at once, the swap would jump by 0.4.
        renderer.setNature(try constantLoop(-0.2), gain: 1, crossfadeSeconds: 1.5)
        #expect(renderer.isCrossfading)
        let during = render(renderer, seconds: 4)
        #expect(largestStep(during.left, from: settled) < 0.0005)
        #expect(largestStep(during.right, from: before.right[before.right.count - 1]) < 0.0005)
        #expect(abs(during.left[during.left.count - 1] + 0.2) < 0.001)
        #expect(!renderer.isCrossfading)
    }

    @Test func goingBackToTheOutgoingSoundDoesNotJump() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        let first = try constantLoop(0.2)
        let second = try constantLoop(-0.2)
        renderer.setNature(first, gain: 1)
        renderer.fadeIn(ms: 20)
        let before = render(renderer, seconds: 4)
        renderer.setNature(second, gain: 1)
        let swapped = render(renderer, seconds: 0.5)
        // The same (cached) loop as the one fading out: it rises again from where it is.
        renderer.setNature(first, gain: 1)
        let back = render(renderer, seconds: 4)
        #expect(largestStep(swapped.left, from: before.left[before.left.count - 1]) < 0.0005)
        #expect(largestStep(back.left, from: swapped.left[swapped.left.count - 1]) < 0.0005)
        #expect(abs(back.left[back.left.count - 1] - 0.2) < 0.001)
        #expect(!renderer.isCrossfading)
    }

    @Test func aThirdChoiceInACrossfadeDoesNotJump() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(0.2), gain: 1)
        renderer.fadeIn(ms: 20)
        let before = render(renderer, seconds: 4)
        renderer.setNature(try constantLoop(-0.2), gain: 1)
        let first = render(renderer, seconds: 0.3)
        // The second sound is still rising and quieter than the first one fading
        // out: both stay audible, so both must fade out, not stop.
        renderer.setNature(try constantLoop(0.1), gain: 1)
        #expect(renderer.isCrossfading)
        let second = render(renderer, seconds: 0.3)
        let after = render(renderer, seconds: 4)
        #expect(largestStep(first.left, from: before.left[before.left.count - 1]) < 0.0005)
        #expect(largestStep(second.left, from: first.left[first.left.count - 1]) < 0.0005)
        #expect(largestStep(after.left, from: second.left[second.left.count - 1]) < 0.0005)
        #expect(abs(after.left[after.left.count - 1] - 0.1) < 0.001)
        #expect(!renderer.isCrossfading)
    }

    @Test func roomOffsetFallsAsFastAsALayerRises() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNoiseBand(NoiseBand(centerHz: 4_000, widthOctaves: 2, levelDBFS: -45, ear: .both))
        renderer.setRoomOffsetDB(10)
        renderer.fadeIn(ms: 1)
        _ = render(renderer, seconds: 2)
        // Styrka 18 dB up while the headroom takes Följ rummet from +10 to 0 dB,
        // in one call, as SoundSession does it: the band must never leave louder
        // than its new level.
        renderer.setNoiseBand(NoiseBand(centerHz: 4_000, widthOctaves: 2, levelDBFS: -27, ear: .both))
        renderer.setRoomOffsetDB(0)
        let out = render(renderer, seconds: 2)
        func rms(_ samples: ArraySlice<Float>) -> Float {
            var sum: Double = 0
            for sample in samples { sum += Double(sample) * Double(sample) }
            return Float((sum / Double(max(1, samples.count))).squareRoot())
        }
        let settled = rms(out.left[(out.left.count - Int(rate))...])
        #expect(abs(20 * log10(Double(settled)) + 27) < 1.5)
        let window = Int(0.05 * rate)
        var loudest: Float = 0
        var start = 0
        while start + window <= out.left.count {
            loudest = max(loudest, rms(out.left[start..<(start + window)]))
            start += window
        }
        // 50 ms windows of noise vary by about ±0.5 dB; a 1 s fall would be ~9 dB over.
        #expect(loudest <= settled * powf(10, 1.5 / 20))
    }

    @Test func natureNilFadesOutLinearly() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(0.2), gain: 1)
        renderer.fadeIn(ms: 20)
        let before = render(renderer, seconds: 4)
        renderer.setNature(nil, gain: 1, crossfadeSeconds: 1)
        let out = render(renderer, seconds: 1.5)
        #expect(largestStep(out.left, from: before.left[before.left.count - 1]) < 0.0005)
        #expect(out.left[out.left.count - 1] == 0)
    }

    @Test func roomOffsetAndTimerGainMoveSmoothly() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(0.05), gain: 1)
        renderer.fadeIn(ms: 20)
        let before = render(renderer, seconds: 4)
        // +30 dB is clamped to +10 dB (×3.16) and reached with a 1 s time constant.
        renderer.setRoomOffsetDB(30)
        let raised = render(renderer, seconds: 10)
        #expect(largestStep(raised.left, from: before.left[before.left.count - 1]) < 0.0005)
        #expect(abs(raised.left[raised.left.count - 1] - 0.05 * powf(10, 0.5)) < 0.002)
        // The timer gain reaches exactly 0, linearly.
        renderer.setTimerGain(0)
        let ended = render(renderer, seconds: 1.5)
        #expect(largestStep(ended.left, from: raised.left[raised.left.count - 1]) < 0.0005)
        #expect(ended.left[ended.left.count - 1] == 0)
    }

    @Test func volumeSetBeforeTheFirstBlockNeverOvershoots() throws {
        let renderer = SoundRenderer()
        renderer.prepare(sampleRate: rate)
        renderer.setNature(try constantLoop(0.2), gain: 1)
        renderer.setVolumeDB(-20)
        renderer.fadeIn(ms: 1)
        let out = render(renderer, seconds: 4)
        #expect(out.left.allSatisfy { abs($0) <= 0.0201 })
        #expect(abs(out.left[out.left.count - 1] - 0.02) < 0.0005)
        // Below the volume range it stops at −30 dB.
        renderer.setVolumeDB(-80)
        let quiet = render(renderer, seconds: 1)
        #expect(abs(quiet.left[quiet.left.count - 1] - 0.2 * powf(10, -1.5)) < 0.0005)
    }

    @Test func sourceNodeIsCreatedWithoutHardware() throws {
        let renderer = SoundRenderer()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: SoundSafety.sampleRate, channels: 2))
        _ = SoundRenderer.makeSourceNode(renderer, format: format)
    }
}
