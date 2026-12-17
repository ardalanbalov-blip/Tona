// Mönster från Misoki: Misoki/Core/Audio/MaskV5/HearThroughEngine.swift @ 2c4107c7
import AVFoundation
import Foundation

/// The mixer: everything Tona plays is summed here and leaves through one
/// AVAudioSourceNode (`makeSourceNode`). The chain, per sample:
///
///     tone + noise band + nature loop (+ up to two outgoing ones in a crossfade)
///       → master volume (LevelRamp) → Följ rummet (own one-pole)
///       → sleep-timer gain → PeakLimiter (SoundSafety.limiterThresholdDB) → stop fade
///
/// Threading: the main thread only assigns under `lock` (sounds are decoded
/// BEFORE `setNature`); the render thread holds `lock` for its whole block,
/// so nothing is swapped in the middle of one. A loop that is replaced is
/// let go on the caller's thread after `unlock()`, never on the render
/// thread. The render path allocates nothing and calls no logger, task or
/// queue. Not an actor and not `@MainActor`, so the render block built in
/// `makeSourceNode` is not main-actor isolated.
final class SoundRenderer {
    /// A new nature sound replaces the old one over this long by default.
    static let defaultCrossfadeSeconds = 1.5
    /// The nature sound's own gain moves with this time constant (as Misoki's background).
    static let natureRampSeconds = 0.4
    /// The master volume's time constant, ms.
    static let volumeRampMs = 50.0
    /// Följ rummet: the offsets the renderer accepts, dB. SoundSession keeps
    /// the result under `SoundSafety.layerCeilingDBFS` by headroom.
    static let roomOffsetRangeDB: ClosedRange<Double> = -12...10
    /// Följ rummet's time constant when it raises the sound, seconds.
    static let roomRampSeconds = 1.0
    /// Följ rummet's time constant when it lowers the sound, seconds: faster
    /// than a layer rises (the band's 17 ms), so a layer raised in the same
    /// call that takes the offset down by headroom never passes the ceiling.
    /// The meter's own cuts are at most 0.25 dB per tick, so this is not heard.
    static let roomFallSeconds = 0.010
    /// The sleep-timer gain moves at most the full range in this time (linear).
    static let timerRampSeconds = 1.0
    /// A generator keeps rendering this long after it was set to nil, so its
    /// own glide to silence is heard; then it is not called until it is set again.
    static let generatorTailSeconds = 0.5
    /// The highest nature gain `setNature` and `setNatureGain` accept.
    static let maxNatureGain: Float = 100
    /// The stop fade used until `fadeIn` or `fadeOut` sets one, ms.
    static let defaultStopFadeMs = 60.0

    private let lock = NSLock()
    private var sampleRate: Double = SoundSafety.sampleRate

    // Requests from the main thread; render applies them at the start of a block.
    private var toneRequest: ToneSignal?
    private var toneChanged = false
    private var bandRequest: NoiseBand?
    private var bandChanged = false
    private var volumeDB: Double = 0
    private var roomTarget: Float = 1
    private var timerTarget: Float = 1
    /// The first block after `prepare` starts the ramps at their targets.
    private var firstBlock = true

    // Render state, touched only under `lock`.
    private var tone = ToneGenerator()
    private var toneOn = false
    private var toneTail = 0
    private var noise = ShapedNoiseLayer()
    private var noiseOn = false
    private var noiseTail = 0
    private var natureLoop: RecordedMaskLoop?
    private var natureGain: Float = 0
    private var natureRenderGain: Float = 0
    /// The sound a new choice replaces fades out under it. Render only lowers
    /// its gain; the loop is let go on the main thread. Two slots, so a third
    /// choice within a crossfade still fades every audible sound out.
    private var outgoingLoop: RecordedMaskLoop?
    private var outgoingGain: Float = 0
    private var outgoingStep: Float = 0
    private var outgoingLoop2: RecordedMaskLoop?
    private var outgoingGain2: Float = 0
    private var outgoingStep2: Float = 0
    private var volume = LevelRamp()
    private var roomGain: Float = 1
    private var timerGain: Float = 1
    private var limiter = PeakLimiter()
    /// Silent after `prepare` until `fadeIn`; a stop fades out and stays silent.
    private var fadingOut = true
    private var stopStep: Float = 0
    private var stopGain: Float = 0

    init() {
        prepare(sampleRate: SoundSafety.sampleRate)
    }

    // MARK: - Main thread

    /// Resets everything for `sampleRate` (48 kHz when the value is unusable):
    /// no tone, no band, no nature sound, volume 0 dB, Följ rummet 0 dB,
    /// timer gain 1, and stop gain 0, so nothing is heard until `fadeIn`.
    /// Call it before the node renders, then set the sounds, then `fadeIn`.
    func prepare(sampleRate: Double) {
        let rate = sampleRate.isFinite && sampleRate >= 8_000 && sampleRate <= 192_000 ? sampleRate : SoundSafety.sampleRate
        var newTone = ToneGenerator()
        newTone.prepare(sampleRate: rate)
        var newNoise = ShapedNoiseLayer()
        newNoise.prepare(sampleRate: rate)
        var newVolume = LevelRamp()
        newVolume.prepare(sampleRate: rate, rampMs: Self.volumeRampMs)
        newVolume.configure(db: 0, muted: false)
        newVolume.jump()
        var newLimiter = PeakLimiter()
        newLimiter.thresholdDB = SoundSafety.limiterThresholdDB
        newLimiter.prepare(sampleRate: rate)
        newLimiter.reset()
        let newStopStep = Self.stopFadeStep(ms: Self.defaultStopFadeMs, rate: rate)
        lock.lock()
        let released = (natureLoop, outgoingLoop, outgoingLoop2)
        self.sampleRate = rate
        tone = newTone
        toneRequest = nil
        toneChanged = false
        toneOn = false
        toneTail = 0
        noise = newNoise
        bandRequest = nil
        bandChanged = false
        noiseOn = false
        noiseTail = 0
        natureLoop = nil
        natureGain = 0
        natureRenderGain = 0
        outgoingLoop = nil
        outgoingGain = 0
        outgoingStep = 0
        outgoingLoop2 = nil
        outgoingGain2 = 0
        outgoingStep2 = 0
        volume = newVolume
        volumeDB = 0
        roomTarget = 1
        roomGain = 1
        timerTarget = 1
        timerGain = 1
        limiter = newLimiter
        fadingOut = true
        stopStep = newStopStep
        stopGain = 0
        firstBlock = true
        lock.unlock()
        // Up to 30 s of decoded audio is freed here, outside the lock.
        withExtendedLifetime(released) {}
    }

    /// The matching tone; nil fades it out (the generator's own glide).
    func setTone(_ signal: ToneSignal?) {
        lock.lock()
        toneRequest = signal
        toneChanged = true
        lock.unlock()
    }

    /// The shaped noise band; nil fades it out (the layer's own ramp).
    func setNoiseBand(_ band: NoiseBand?) {
        lock.lock()
        bandRequest = band
        bandChanged = true
        lock.unlock()
    }

    /// Swaps in a decoded nature sound at a linear `gain` (`NatureSound.gain`).
    /// The sound playing now fades out linearly over `crossfadeSeconds`
    /// (0.01 ... 10) while the new one rises with its own one-pole; nil fades
    /// the current one out the same way. The same loop again only changes the
    /// gain. A loop that is fading out again (a shared, cached loop) rises
    /// from where it is while the current one fades out in its place, so one
    /// loop is never played twice at once. Two sounds can fade out at once, so
    /// a third choice within a crossfade fades out too; only a fourth within
    /// the same fade lets go of the quietest sound at once.
    func setNature(_ loop: RecordedMaskLoop?, gain: Float, crossfadeSeconds: Double = 1.5) {
        let target = Self.sanitizedNatureGain(gain)
        let seconds = crossfadeSeconds.isFinite ? min(10, max(0.01, crossfadeSeconds)) : Self.defaultCrossfadeSeconds
        lock.lock()
        // After this, a slot that holds a loop is still audible (gain > 0).
        let finished = takeFinishedOutgoingLocked()
        var released: RecordedMaskLoop?
        if loop !== natureLoop {
            let frames = Float(max(1, sampleRate * seconds))
            var returning: Float = 0
            if let loop, loop === outgoingLoop {
                returning = outgoingGain
                outgoingLoop = nil
                outgoingGain = 0
            } else if let loop, loop === outgoingLoop2 {
                returning = outgoingGain2
                outgoingLoop2 = nil
                outgoingGain2 = 0
            }
            if let current = natureLoop, natureRenderGain > 0.0001 {
                let level = natureRenderGain
                if outgoingLoop == nil {
                    outgoingLoop = current
                    outgoingGain = level
                    outgoingStep = level / frames
                } else if outgoingLoop2 == nil {
                    outgoingLoop2 = current
                    outgoingGain2 = level
                    outgoingStep2 = level / frames
                } else if outgoingGain <= outgoingGain2, outgoingGain < level {
                    released = outgoingLoop
                    outgoingLoop = current
                    outgoingGain = level
                    outgoingStep = level / frames
                } else if outgoingGain2 < level {
                    released = outgoingLoop2
                    outgoingLoop2 = current
                    outgoingGain2 = level
                    outgoingStep2 = level / frames
                } else {
                    released = current
                }
            } else {
                released = natureLoop
            }
            natureLoop = loop
            natureRenderGain = returning
        }
        natureGain = natureLoop == nil ? 0 : target
        lock.unlock()
        // Replaced loops are freed here, outside the lock and never on the render thread.
        withExtendedLifetime((released, finished)) {}
    }

    /// The current nature sound's linear gain; it moves with a 0.4 s one-pole.
    func setNatureGain(_ gain: Float) {
        let target = Self.sanitizedNatureGain(gain)
        lock.lock()
        let finished = takeFinishedOutgoingLocked()
        natureGain = natureLoop == nil ? 0 : target
        lock.unlock()
        withExtendedLifetime(finished) {}
    }

    /// Master volume, dB, clamped to `SoundSafety.volumeRange`; a value that
    /// is not a number is the lowest volume. Ramped (`volumeRampMs`).
    func setVolumeDB(_ db: Double) {
        let range = SoundSafety.volumeRange
        let value = db.isFinite ? min(range.upperBound, max(range.lowerBound, db)) : range.lowerBound
        lock.lock()
        volumeDB = value
        lock.unlock()
    }

    /// Följ rummet's offset, dB, clamped to `roomOffsetRangeDB` (−12 ... +10);
    /// a value that is not a number is 0 dB. Rises with a 1 s one-pole
    /// (`roomRampSeconds`) and falls with a 10 ms one (`roomFallSeconds`).
    func setRoomOffsetDB(_ db: Double) {
        let range = Self.roomOffsetRangeDB
        let value = db.isFinite ? min(range.upperBound, max(range.lowerBound, db)) : 0
        let linear = Float(pow(10, value / 20))
        lock.lock()
        roomTarget = linear
        lock.unlock()
    }

    /// The sleep timer's gain, 0 ... 1 (`SleepTimer.gain(at:)`); a value that
    /// is not a number is ignored. Smoothed linearly (`timerRampSeconds`), so
    /// it reaches exactly 0.
    func setTimerGain(_ gain: Float) {
        guard !gain.isNaN else { return }
        let value = min(1, max(0, gain))
        lock.lock()
        timerTarget = value
        lock.unlock()
    }

    /// Fades the output in over `ms` (1 ... 10 000; 60 when not a number).
    /// From silence after `prepare` or a finished `fadeOut`, and from where
    /// it is during a `fadeOut`, so a stop taken back does not click. As in
    /// Misoki it restarts from silence otherwise (a resume after iOS stopped
    /// the engine): never call it while playing; a new sound needs no fade,
    /// the sounds crossfade by themselves.
    func fadeIn(ms: Double) {
        lock.lock()
        defer { lock.unlock() }
        stopStep = Self.stopFadeStep(ms: ms, rate: sampleRate)
        if !fadingOut { stopGain = 0 }
        fadingOut = false
    }

    /// Fades the output out over `ms` (1 ... 10 000; 60 when not a number) to
    /// exactly 0, where it stays. The owner stops the engine after `ms`, or
    /// when `isFadedOut` is true.
    func fadeOut(ms: Double) {
        lock.lock()
        defer { lock.unlock() }
        stopStep = Self.stopFadeStep(ms: ms, rate: sampleRate)
        fadingOut = true
    }

    /// Silent and staying silent: after `prepare`, or a `fadeOut` that has ended.
    var isFadedOut: Bool {
        lock.lock()
        defer { lock.unlock() }
        return fadingOut && stopGain <= 0
    }

    /// A replaced nature sound is still fading out.
    var isCrossfading: Bool {
        lock.lock()
        defer { lock.unlock() }
        return (outgoingLoop != nil && outgoingGain > 0) || (outgoingLoop2 != nil && outgoingGain2 > 0)
    }

    /// The rate the renderer was prepared for; the node's format must have it.
    var preparedSampleRate: Double {
        lock.lock()
        defer { lock.unlock() }
        return sampleRate
    }

    private static func sanitizedNatureGain(_ gain: Float) -> Float {
        gain.isNaN ? 0 : min(maxNatureGain, max(0, gain))
    }

    private static func stopFadeStep(ms: Double, rate: Double) -> Float {
        let frames = (ms.isFinite ? min(10_000, max(1, ms)) : defaultStopFadeMs) / 1000 * rate
        return Float(1 / max(1, frames))
    }

    /// The outgoing loops whose fade has ended, taken out so the caller frees
    /// them after `unlock()`. Call under `lock`.
    private func takeFinishedOutgoingLocked() -> (RecordedMaskLoop?, RecordedMaskLoop?) {
        var first: RecordedMaskLoop?
        var second: RecordedMaskLoop?
        if outgoingLoop != nil, outgoingGain <= 0 {
            first = outgoingLoop
            outgoingLoop = nil
            outgoingGain = 0
        }
        if outgoingLoop2 != nil, outgoingGain2 <= 0 {
            second = outgoingLoop2
            outgoingLoop2 = nil
            outgoingGain2 = 0
        }
        return (first, second)
    }

    // MARK: - Render thread

    /// Renders `frames` samples of the whole chain into `left` and, when
    /// given, `right`. The node's block calls it; tests call it directly.
    func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>?) {
        guard frames > 0 else { return }
        lock.lock()
        renderLocked(frames: frames, left: left, right: right)
        lock.unlock()
    }

    /// Kept out of line, so the loops it reads are released before `unlock()`.
    @inline(never)
    private func renderLocked(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>?) {
        let rate = sampleRate
        if toneChanged {
            tone.configure(toneRequest)
            toneOn = toneRequest != nil
            if !toneOn { toneTail = Int(rate * Self.generatorTailSeconds) }
            toneChanged = false
        }
        if bandChanged {
            noise.configure(bandRequest)
            noiseOn = bandRequest != nil
            if !noiseOn { noiseTail = Int(rate * Self.generatorTailSeconds) }
            bandChanged = false
        }
        volume.configure(db: volumeDB, muted: false)
        if firstBlock {
            volume.jump()
            roomGain = roomTarget
            timerGain = timerTarget
            firstBlock = false
        }
        let natureStep = Float(1 / max(1, rate * Self.natureRampSeconds))
        let roomCoefficient = Float(1 - exp(-1 / max(1, rate * Self.roomRampSeconds)))
        let roomFallCoefficient = Float(1 - exp(-1 / max(1, rate * Self.roomFallSeconds)))
        let timerStep = Float(1 / max(1, rate * Self.timerRampSeconds))
        let nature = natureLoop
        let outgoing = outgoingLoop
        let outgoing2 = outgoingLoop2
        for frame in 0..<frames {
            var mixL: Float = 0
            var mixR: Float = 0
            if toneOn || toneTail > 0 {
                let sample = tone.next()
                mixL += sample.0
                mixR += sample.1
                if !toneOn { toneTail -= 1 }
            }
            if noiseOn || noiseTail > 0 {
                let sample = noise.next()
                mixL += sample.0
                mixR += sample.1
                if !noiseOn { noiseTail -= 1 }
            }
            if let nature, natureGain > 0 || natureRenderGain > 0.0001 {
                natureRenderGain += (natureGain - natureRenderGain) * natureStep
                let sample = nature.next()
                mixL += sample.0 * natureRenderGain
                mixR += sample.1 * natureRenderGain
            }
            if let outgoing, outgoingGain > 0 {
                outgoingGain = max(0, outgoingGain - outgoingStep)
                let sample = outgoing.next()
                mixL += sample.0 * outgoingGain
                mixR += sample.1 * outgoingGain
            }
            if let outgoing2, outgoingGain2 > 0 {
                outgoingGain2 = max(0, outgoingGain2 - outgoingStep2)
                let sample = outgoing2.next()
                mixL += sample.0 * outgoingGain2
                mixR += sample.1 * outgoingGain2
            }
            // Följ rummet rises slowly and falls fast (`roomFallSeconds`).
            roomGain += (roomTarget - roomGain) * (roomTarget < roomGain ? roomFallCoefficient : roomCoefficient)
            if timerGain < timerTarget {
                timerGain = min(timerTarget, timerGain + timerStep)
            } else if timerGain > timerTarget {
                timerGain = max(timerTarget, timerGain - timerStep)
            }
            let gain = volume.nextGain() * roomGain * timerGain
            let limited = limiter.process(mixL * gain, mixR * gain)
            if fadingOut {
                stopGain = max(0, stopGain - stopStep)
            } else if stopGain < 1 {
                stopGain = min(1, stopGain + stopStep)
            }
            left[frame] = limited.0 * stopGain
            if let right { right[frame] = limited.1 * stopGain }
        }
    }

    /// The node that plays `renderer`. `format` is the renderer's prepared
    /// rate, non-interleaved float (`AVAudioFormat(standardFormatWithSampleRate:channels:)`).
    /// Channel 0 gets left and every other channel right; an interleaved
    /// buffer gets silence. A block larger than its buffers renders only what
    /// fits. The block holds the renderer strongly (no weak load on the
    /// render thread); the renderer does not hold the node.
    static func makeSourceNode(_ renderer: SoundRenderer, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard buffers.count > 0 else { return noErr }
            var frames = Int(frameCount)
            var interleaved = false
            for buffer in buffers {
                if buffer.mNumberChannels > 1 { interleaved = true }
                frames = min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride)
            }
            guard !interleaved, frames > 0, let left = buffers[0].mData?.assumingMemoryBound(to: Float.self) else {
                for buffer in buffers {
                    if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
                }
                return noErr
            }
            let right = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
            renderer.render(frames: frames, left: left, right: right)
            if buffers.count > 2 {
                let source = right ?? left
                for index in 2..<buffers.count {
                    guard let channel = buffers[index].mData?.assumingMemoryBound(to: Float.self) else { continue }
                    for frame in 0..<frames { channel[frame] = source[frame] }
                }
            }
            return noErr
        }
    }
}
