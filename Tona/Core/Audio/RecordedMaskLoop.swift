// Kopierad från Misoki: Misoki/Core/Audio/RecordedMaskLoop.swift @ 2c4107c7
import AVFoundation
import Foundation

/// The seven long nature recordings (Mixkit; sources and licence in
/// docs/third-party/MaskingSounds-NOTICE.txt).
enum BackgroundSound: String, CaseIterable, Identifiable {
    case rain, lightRain, heavyRain, forestRain, jungleRain, nightForest, windySea
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rain: return String(localized: "Regn")
        case .lightRain: return String(localized: "Lätt regn")
        case .heavyRain: return String(localized: "Kraftigt regn")
        case .forestRain: return String(localized: "Regn i skogen")
        case .jungleRain: return String(localized: "Regn och fåglar")
        case .nightForest: return String(localized: "Skog om natten")
        case .windySea: return String(localized: "Blåsigt hav")
        }
    }
    private var file: String {
        switch self {
        case .rain: return "rain"
        case .lightRain: return "light_rain"
        case .heavyRain: return "heavy_rain"
        case .forestRain: return "forest_rain"
        case .jungleRain: return "jungle_rain"
        case .nightForest: return "night_forest"
        case .windySea: return "windy_sea"
        }
    }
    var url: URL? { Bundle.main.url(forResource: file, withExtension: "m4a", subdirectory: "Soundscapes/Background") }
}

/// A nature sound decoded, resampled and level-matched into memory before it
/// plays. Only indexing and scalar arithmetic in next(): no file access,
/// decoding, seeking or allocation, so the render thread can call it.
final class RecordedMaskLoop {
    enum LoadError: LocalizedError {
        case unavailable
        var errorDescription: String? {
            String(localized: "Ljudet kunde inte läsas. Välj ett annat ljud och försök igen.")
        }
    }

    private let left: [Float]
    private let right: [Float]
    private let fadeFrames: Int
    private let fadeIn: [Float]
    private let fadeOut: [Float]
    private var position: Int
    /// Background: every few seconds the loop crossfades to a random place,
    /// so a short recording does not repeat audibly.
    private var shuffling = false
    private var incoming = 0
    private var crossing = -1
    private var segmentLeft = 0
    private var random: UInt64 = 0x9E37_79B9_7F4A_7C15
    var frameCount: Int { left.count }
    /// RMS of the prepared loop, so a caller can play it at a level in dBFS
    /// (gain = 10^(dBFS/20) / rms).
    private(set) var rms: Float = 0
    /// The memory its samples take, in bytes: both channels, or one for a
    /// mono lab sound, whose two channels share one array. Lets a caller keep
    /// decoded sounds within a memory budget.
    private(set) var sampleBytes = 0
    /// A lab event: plays once from `restart()`, then silence.
    let isOneShot: Bool
    /// What is left of a one-shot's gesture; 0 for a loop.
    var gestureFramesLeft: Int { isOneShot ? max(0, left.count - position) : 0 }

    init(left: [Float], right: [Float], fadeFrames: Int, oneShot: Bool = false) throws {
        guard left.count == right.count, left.count >= 4,
              left.allSatisfy(\.isFinite), right.allSatisfy(\.isFinite) else {
            throw LoadError.unavailable
        }
        self.left = left
        self.right = right
        sampleBytes = 2 * left.count * MemoryLayout<Float>.size
        isOneShot = oneShot
        // 0 plays a loop that is already seamless as it is, without a crossfade.
        let fadeCount = fadeFrames <= 0 ? 0 : max(1, min(fadeFrames, left.count / 4))
        self.fadeFrames = fadeCount
        fadeIn = (0..<fadeCount).map { sin(Float($0) / Float(max(1, fadeCount - 1)) * .pi / 2) }
        fadeOut = (0..<fadeCount).map { cos(Float($0) / Float(max(1, fadeCount - 1)) * .pi / 2) }
        position = self.fadeFrames
    }

    /// Any readable audio file: excerpted, filtered, level-matched and crossfaded.
    static func load(url: URL, outputRate: Double, softCutoff: Double? = nil, maxDuration: Double = 30,
                     shuffle: Bool = false) throws -> RecordedMaskLoop {
        guard outputRate.isFinite, outputRate > 0, outputRate <= 192_000 else { throw LoadError.unavailable }
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) } catch { throw LoadError.unavailable }
        // Decode at most 30 seconds, even from a multi-minute source. Random
        // placement changes the material between sessions without I/O in render.
        let frames = min(file.length, AVAudioFramePosition(file.processingFormat.sampleRate * min(30, max(1, maxDuration))))
        guard frames > 0,
              let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(frames)),
              // Mono stays mono here and is copied to both ears below.
              let format = AVAudioFormat(standardFormatWithSampleRate: outputRate,
                                         channels: file.processingFormat.channelCount == 1 ? 1 : 2),
              let converter = AVAudioConverter(from: file.processingFormat, to: format) else {
            throw LoadError.unavailable
        }
        converter.downmix = file.processingFormat.channelCount > 2
        if file.length > frames { file.framePosition = Int64.random(in: 0...(file.length - frames)) }
        try file.read(into: input, frameCount: AVAudioFrameCount(frames))
        let capacity = AVAudioFrameCount(ceil(Double(input.frameLength) * outputRate / file.processingFormat.sampleRate)) + 512
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            throw LoadError.unavailable
        }
        var supplied = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            if supplied { state.pointee = .endOfStream; return nil }
            supplied = true
            state.pointee = .haveData
            return input
        }
        if let error { throw error }
        guard status != .error, output.frameLength > 0, let channels = output.floatChannelData else {
            throw LoadError.unavailable
        }
        let count = Int(output.frameLength)
        var left = Array(UnsafeBufferPointer(start: channels[0], count: count))
        var right = format.channelCount > 1 ? Array(UnsafeBufferPointer(start: channels[1], count: count)) : left
        if let softCutoff {
            left = soften(left, sampleRate: outputRate, cutoff: softCutoff)
            right = soften(right, sampleRate: outputRate, cutoff: softCutoff)
        }
        // Match digital RMS across recordings, with a peak bound, once during
        // preparation. The user's level is applied separately in the renderer.
        var energy: Double = 0
        var peak: Float = 0
        for i in 0..<count {
            guard left[i].isFinite, right[i].isFinite else { throw LoadError.unavailable }
            energy += Double(left[i]) * Double(left[i]) + Double(right[i]) * Double(right[i])
            peak = max(peak, abs(left[i]), abs(right[i]))
        }
        let rms = sqrt(energy / Double(2 * count))
        guard rms > 0.000001 else { throw LoadError.unavailable }
        // Equal-power overlap can exceed either endpoint for correlated audio.
        // Bound the actual loop transition before applying a single static gain.
        peak = max(peak, crossfadePeak(left: left, right: right, fadeFrames: Int(outputRate)))
        let gain = Float(min(pow(10.0, (softCutoff == nil ? -26.0 : -32.0) / 20.0) / rms, Double((softCutoff == nil ? Float(0.25) : Float(0.10)) / max(peak, 0.000001))))
        for i in 0..<count { left[i] *= gain; right[i] *= gain }
        let loop = try RecordedMaskLoop(left: left, right: right, fadeFrames: Int(outputRate))
        loop.rms = Float(rms) * gain
        if shuffle { loop.shuffleSegments(seed: UInt64.random(in: 1...UInt64.max)) }
        return loop
    }

    /// Plays 4–9 second stretches from random places, crossfaded like the
    /// loop's own seam. Needs at least three crossfades of material.
    func shuffleSegments(seed: UInt64) {
        guard fadeFrames > 0, left.count - fadeFrames >= 3 * fadeFrames else { return }
        shuffling = true
        random = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
        crossing = -1
        segmentLeft = nextSegment()
    }

    private func nextRandom() -> UInt64 {
        random ^= random >> 12; random ^= random << 25; random ^= random >> 27
        return random &* 0x2545_F491_4F6C_DD1D
    }

    private func nextSegment() -> Int {
        let rate = fadeFrames // one crossfade is one second
        return 4 * rate + Int(nextRandom() % UInt64(5 * rate + 1))
    }

    private func advance(_ index: Int) -> Int { index + 1 == left.count ? fadeFrames : index + 1 }

    /// The seamless loop's sample at `index`, its seam crossfaded.
    private func value(at index: Int) -> (Float, Float) {
        let tailStart = left.count - fadeFrames
        var l = left[index], r = right[index]
        if index >= tailStart {
            let head = index - tailStart
            l = l * fadeOut[head] + left[head] * fadeIn[head]
            r = r * fadeOut[head] + right[head] * fadeIn[head]
        }
        return (l, r)
    }

    /// A loop prepared offline (the mask sounds): decoded whole, at its own
    /// level, without filtering or a crossfade, so nothing is done twice. A
    /// different output rate is converted with the loop wrapped around, so
    /// the seam stays seamless.
    static func loadSeamless(url: URL, outputRate: Double) throws -> RecordedMaskLoop {
        guard outputRate.isFinite, outputRate > 0, outputRate <= 192_000 else { throw LoadError.unavailable }
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) } catch { throw LoadError.unavailable }
        let sourceRate = file.processingFormat.sampleRate
        let frames = AVAudioFrameCount(file.length)
        guard frames >= 64, frames <= AVAudioFrameCount(sourceRate * 30),
              let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else {
            throw LoadError.unavailable
        }
        try file.read(into: input, frameCount: frames)
        guard let channels = input.floatChannelData, input.frameLength == frames else { throw LoadError.unavailable }
        let count = Int(frames)
        var left = Array(UnsafeBufferPointer(start: channels[0], count: count))
        var right = input.format.channelCount > 1 ? Array(UnsafeBufferPointer(start: channels[1], count: count)) : left
        if abs(sourceRate - outputRate) > 0.5 {
            left = resampleWrapped(left, from: sourceRate, to: outputRate)
            right = resampleWrapped(right, from: sourceRate, to: outputRate)
        }
        var energy: Double = 0
        for i in left.indices {
            guard left[i].isFinite, right[i].isFinite else { throw LoadError.unavailable }
            energy += Double(left[i]) * Double(left[i]) + Double(right[i]) * Double(right[i])
        }
        let rms = sqrt(energy / Double(2 * max(1, left.count)))
        guard rms > 0.000001 else { throw LoadError.unavailable }
        let loop = try RecordedMaskLoop(left: left, right: right, fadeFrames: 0)
        loop.rms = Float(rms)
        return loop
    }

    /// A sound from the sound lab, played as the lab played it: the MP3
    /// decoded whole, the encoder delay skipped when the decoder keeps it,
    /// then cut to the texture's exact loop window (the lab baked its
    /// crossfade into the file, so it loops as it is) or to the event's
    /// gesture, which plays once from `restart()`. `rms` comes from the lab's
    /// level correction, so a level in dBFS sets the level the lab normalised
    /// every sound to. `room`: the phone speaker, which uses the lab's speaker
    /// correction; headphones use its correction without the speaker filter.
    /// `randomStart`: a texture starts somewhere inside its loop, as in the lab.
    static func loadLab(_ sound: LabMaskSound, outputRate: Double, room: Bool,
                        randomStart: Bool = true) throws -> RecordedMaskLoop {
        guard outputRate.isFinite, outputRate > 0, outputRate <= 192_000,
              sound.sampleRate > 0, sound.samples > 0, let url = sound.url else { throw LoadError.unavailable }
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) } catch { throw LoadError.unavailable }
        let format = file.processingFormat
        let sourceRate = format.sampleRate
        let stereo = format.channelCount > 1
        guard sourceRate > 0, format.channelCount > 0,
              let chunk = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384) else { throw LoadError.unavailable }
        // Read to the end: an MP3's length is an estimate, and the decoder may keep the encoder delay.
        let limit = Int(sourceRate * 40)
        var decodedL: [Float] = [], decodedR: [Float] = []
        decodedL.reserveCapacity(Int(min(Int64(limit), max(0, file.length))) + 16_384)
        while decodedL.count < limit {
            do { try file.read(into: chunk, frameCount: chunk.frameCapacity) } catch {
                if decodedL.isEmpty { throw LoadError.unavailable }
                break
            }
            let count = Int(chunk.frameLength)
            guard count > 0 else { break }
            guard let channels = chunk.floatChannelData else { throw LoadError.unavailable }
            decodedL.append(contentsOf: UnsafeBufferPointer(start: channels[0], count: count))
            if stereo { decodedR.append(contentsOf: UnsafeBufferPointer(start: channels[1], count: count)) }
        }
        if !stereo { decodedR = decodedL }
        // The lab's lead-in: a decoder that keeps the encoder delay gives a
        // longer buffer that starts later.
        let ratio = sourceRate / sound.sampleRate
        let expected = Double(sound.samples) * ratio
        let extra = Double(decodedL.count) - expected
        var lead = 0.0
        if extra > 0.001 * sourceRate {
            lead = min(extra, max(0, extra - Double(sound.mp3Padding - LabMaskSoundLibrary.mp3DecoderDelay) * ratio))
            if sound.isEvent, let onset = onsetFrame(decodedL, decodedR, before: Int((extra + 0.05 * sourceRate).rounded())) {
                lead = min(lead, max(0, Double(onset - Int((0.002 * sourceRate).rounded()))))
            }
        }
        let skip = Int(lead.rounded())
        let start: Int, end: Int
        if sound.isEvent {
            start = skip
            end = min(decodedL.count, skip + Int(expected.rounded()))
        } else {
            guard let loopStart = sound.loopStart, let loopEnd = sound.loopEnd, loopEnd > loopStart else {
                throw LoadError.unavailable
            }
            start = skip + Int((Double(loopStart) * ratio).rounded())
            end = skip + Int((Double(loopEnd) * ratio).rounded())
            // Only the whole window loops without a seam; a shorter decode is refused.
            guard end <= decodedL.count else { throw LoadError.unavailable }
        }
        guard start >= 0, end - start >= (sound.isEvent ? 64 : Int(0.25 * sourceRate)) else { throw LoadError.unavailable }
        var left = Array(decodedL[start..<end])
        var right = stereo ? Array(decodedR[start..<end]) : left
        if abs(sourceRate - outputRate) > 0.5 {
            // A loop is converted wrapped, so its seam stays continuous; a gesture as it is.
            func convert(_ samples: [Float]) -> [Float] {
                sound.isEvent
                    ? convertRate(samples, from: sourceRate, to: outputRate)
                        ?? resampleCatmullRom(samples, fromSR: sourceRate, toSR: outputRate)
                    : resampleWrapped(samples, from: sourceRate, to: outputRate)
            }
            left = convert(left)
            right = stereo ? convert(right) : left
        }
        guard left.count == right.count, left.contains(where: { abs($0) > 0.000001 }) else { throw LoadError.unavailable }
        let loop = try RecordedMaskLoop(left: left, right: right, fadeFrames: 0, oneShot: sound.isEvent)
        // Mono: `right` is `left` itself (copy on write, never written), so one array.
        if !stereo { loop.sampleBytes = left.count * MemoryLayout<Float>.size }
        loop.rms = sound.levelRMS(room: room)
        // A gesture waits at its start.
        if !sound.isEvent && randomStart { loop.position = Int.random(in: 0..<left.count) }
        return loop
    }

    /// The first frame an event gets loud (30 dB under its peak), searched
    /// before `limit`, as the sound lab finds it.
    private static func onsetFrame(_ left: [Float], _ right: [Float], before limit: Int) -> Int? {
        var peak: Float = 0
        for i in left.indices { peak = max(peak, abs(left[i]), abs(right[i])) }
        guard peak > 0 else { return nil }
        let threshold = peak * 0.0316
        for i in 0..<max(0, min(limit, left.count)) where abs(left[i]) > threshold || abs(right[i]) > threshold {
            return i
        }
        return nil
    }

    /// Converts a loop's rate with its end before the start and its start
    /// after the end, then keeps one period from the middle: the converter's
    /// filters see the loop as it plays, so the seam stays continuous.
    static func resampleWrapped(_ samples: [Float], from sourceRate: Double, to outputRate: Double) -> [Float] {
        let pad = min(samples.count, 2048)
        let wrapped = Array(samples.suffix(pad)) + samples + Array(samples.prefix(pad))
        let converted = convertRate(wrapped, from: sourceRate, to: outputRate)
            ?? resampleCatmullRom(wrapped, fromSR: sourceRate, toSR: outputRate)
        let ratio = outputRate / sourceRate
        let skip = Int((Double(pad) * ratio).rounded())
        let length = Int((Double(samples.count) * ratio).rounded())
        guard skip + length <= converted.count else { return converted }
        return Array(converted[skip..<(skip + length)])
    }

    /// Band-limited rate conversion of one channel, or nil if iOS cannot convert it.
    private static func convertRate(_ samples: [Float], from sourceRate: Double, to outputRate: Double) -> [Float]? {
        guard let inFormat = AVAudioFormat(standardFormatWithSampleRate: sourceRate, channels: 1),
              let outFormat = AVAudioFormat(standardFormatWithSampleRate: outputRate, channels: 1),
              let converter = AVAudioConverter(from: inFormat, to: outFormat),
              let input = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let output = AVAudioPCMBuffer(pcmFormat: outFormat,
                  frameCapacity: AVAudioFrameCount(ceil(Double(samples.count) * outputRate / sourceRate)) + 1024),
              let channel = input.floatChannelData?[0] else { return nil }
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        input.frameLength = AVAudioFrameCount(samples.count)
        var supplied = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, state in
            if supplied { state.pointee = .endOfStream; return nil }
            supplied = true
            state.pointee = .haveData
            return input
        }
        guard error == nil, status != .error, output.frameLength > 0, let result = output.floatChannelData?[0] else { return nil }
        return Array(UnsafeBufferPointer(start: result, count: Int(output.frameLength)))
    }

    /// Kopierad från Misoki: Misoki/Core/Audio/MaskV5/HearThroughEngine.swift @ 2c4107c7 (resampleCatmullRom)
    /// Four-point Catmull-Rom interpolation: the fallback when AVAudioConverter
    /// cannot convert. Edges repeat the end sample. Offline only (it allocates).
    private static func resampleCatmullRom(_ input: [Float], fromSR: Double, toSR: Double) -> [Float] {
        guard fromSR > 0, toSR > 0, !input.isEmpty else { return input }
        let ratio = toSR / fromSR
        let outCount = max(1, Int(Double(input.count) * ratio))
        var out = [Float](repeating: 0, count: outCount)
        let last = input.count - 1
        for i in 0..<outCount {
            let srcPos = Double(i) / ratio
            let i1 = min(Int(srcPos), last)
            let t = Float(srcPos - Double(i1))
            let y0 = input[max(0, i1 - 1)]
            let y1 = input[i1]
            let y2 = input[min(i1 + 1, last)]
            let y3 = input[min(i1 + 2, last)]
            let c1 = 0.5 * (y2 - y0)
            let c2 = y0 - 2.5 * y1 + 2 * y2 - 0.5 * y3
            let c3 = 0.5 * (y3 - y0) + 1.5 * (y1 - y2)
            out[i] = y1 + t * (c1 + t * (c2 + t * c3))
        }
        return out
    }

    static func crossfadePeak(left: [Float], right: [Float], fadeFrames: Int) -> Float {
        let count = max(1, min(fadeFrames, left.count / 4))
        let start = left.count - count
        var peak: Float = 0
        for head in 0..<count {
            let angle = Float(head) / Float(max(1, count - 1)) * Float.pi / 2
            let fadeIn = sin(angle), fadeOut = cos(angle)
            peak = max(peak, abs(left[start + head] * fadeOut + left[head] * fadeIn),
                       abs(right[start + head] * fadeOut + right[head] * fadeIn))
        }
        return peak
    }

    /// Offline filtering only: remove rumble and soften sharp high frequencies.
    static func soften(_ samples: [Float], sampleRate: Double, cutoff: Double) -> [Float] {
        guard sampleRate.isFinite, sampleRate > 0, cutoff.isFinite, cutoff > 0 else { return [] }
        let high = Float(1 - exp(-2 * Double.pi * 100 / sampleRate))
        let low = Float(1 - exp(-2 * Double.pi * min(cutoff, sampleRate * 0.4) / sampleRate))
        var bass: Float = 0, stage1: Float = 0, stage2: Float = 0
        return samples.map { sample in
            let x = sample.isFinite ? sample : 0
            bass += high * (x - bass)
            stage1 += low * (x - bass - stage1)
            stage2 += low * (stage1 - stage2)
            return stage2
        }
    }

    /// A one-shot plays its gesture again from the start; a loop goes on where it is.
    func restart() {
        if isOneShot { position = 0 }
    }

    func next() -> (Float, Float) {
        if isOneShot {
            guard position < left.count else { return (0, 0) }
            let sample = (left[position], right[position])
            position += 1
            return sample
        }
        if shuffling { return nextShuffled() }
        let tailStart = left.count - fadeFrames
        var l = left[position], r = right[position]
        if position >= tailStart {
            let head = position - tailStart
            l = l * fadeOut[head] + left[head] * fadeIn[head]
            r = r * fadeOut[head] + right[head] * fadeIn[head]
        }
        position += 1
        if position == left.count { position = fadeFrames }
        return (l, r)
    }

    private func nextShuffled() -> (Float, Float) {
        var out = value(at: position)
        position = advance(position)
        if crossing >= 0 {
            let arriving = value(at: incoming)
            incoming = advance(incoming)
            out = (out.0 * fadeOut[crossing] + arriving.0 * fadeIn[crossing],
                   out.1 * fadeOut[crossing] + arriving.1 * fadeIn[crossing])
            crossing += 1
            if crossing == fadeFrames { position = incoming; crossing = -1; segmentLeft = nextSegment() }
        } else {
            segmentLeft -= 1
            if segmentLeft <= 0 {
                incoming = fadeFrames + Int(nextRandom() % UInt64(left.count - fadeFrames))
                crossing = 0
            }
        }
        return out
    }
}
