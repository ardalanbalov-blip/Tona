// Mönster från Misoki: Misoki/Core/Audio/MaskV5/TriggerLevelMeter.swift @ 2c4107c7
import AVFoundation
import Synchronization

/// The only place microphone samples ever reach. The sink node hands each
/// buffer to `process`, which band-filters it (`bandLowHz`...`bandHighHz`) and
/// keeps one number per 10 ms block: the block's mean square. Nothing else is
/// kept: no sample is copied, played, saved or sent. The mean squares wait in
/// a ring of `ringBlocks` for the main thread (`blocks(after:)`).
///
/// Threads: `prepare` runs on main only while no sink callback can run
/// (before the sink is connected, or after `AVAudioEngine.stop()`); `process`
/// runs on the audio thread and owns the filter and block state in between;
/// `blocks(after:)` runs on main. The count of written blocks is the only
/// shared state and is an `Atomic`: the audio thread writes a ring slot, then
/// publishes it (releasing); main reads the count (acquiring), then the slots.
/// Levels are dB of mean-square power relative to digital full scale (dBFS),
/// not dB SPL.
final class RoomLevelTap: @unchecked Sendable {
    /// One mean square per block of this long.
    static let blockSeconds = 0.01
    /// Blocks the ring holds: about ten seconds.
    static let ringBlocks = 1024
    /// The band the room is measured in.
    static let bandLowHz = 100.0
    static let bandHighHz = 8_000.0
    /// The band filter settles this long after `prepare` before blocks count.
    static let settleSeconds = 0.05
    /// Slots main leaves alone next to the writer, so a slot is never read
    /// while the audio thread writes it.
    private static let readMargin = 64

    // Audio-thread state between `prepare` and teardown.
    private var highpass = BandSection()
    private var lowpass = BandSection()
    private var blockFrames = 480
    private var settleLeft = 0
    private var filled = 0
    private var sum: Float = 0
    private var nextIndex = 0
    /// Main only: the rate of the last `prepare`.
    private var sampleRate = 0.0

    private let ring: UnsafeMutablePointer<Float>
    /// Blocks written since `prepare`: published by the audio thread.
    private let written = Atomic<Int>(0)

    init() {
        ring = UnsafeMutablePointer<Float>.allocate(capacity: Self.ringBlocks)
        ring.initialize(repeating: 0, count: Self.ringBlocks)
    }

    deinit {
        ring.deinitialize(count: Self.ringBlocks)
        ring.deallocate()
    }

    /// Main, only while no sink callback can run. Filters for this input rate,
    /// a fresh settle period and an empty ring (the block count starts at 0).
    func prepare(sampleRate: Double) {
        let rate = sampleRate.isFinite && sampleRate > 0 ? sampleRate : 48_000
        highpass = BandSection.highpass(Self.bandLowHz, rate)
        lowpass = BandSection.lowpass(min(Self.bandHighHz, rate / 2 - 100), rate)
        blockFrames = max(1, Int(rate * Self.blockSeconds))
        settleLeft = Int(rate * Self.settleSeconds)
        filled = 0
        sum = 0
        nextIndex = 0
        self.sampleRate = rate
        written.store(0, ordering: .releasing)
    }

    /// Audio thread: no allocation, lock, log, Task or main-actor access.
    /// A sample that is not finite counts as silence.
    func process(_ samples: UnsafePointer<Float>, count: Int) {
        guard count > 0 else { return }
        let frames = blockFrames
        for i in 0..<count {
            let raw = samples[i]
            let x = raw.isFinite ? raw : 0
            var y = lowpass.process(highpass.process(x))
            if !y.isFinite {
                // Never let a bad value stay in the filter state.
                highpass.z1 = 0; highpass.z2 = 0
                lowpass.z1 = 0; lowpass.z2 = 0
                y = 0
            }
            if settleLeft > 0 {
                settleLeft -= 1
                continue
            }
            sum += y * y
            filled += 1
            if filled >= frames {
                let power = sum / Float(frames)
                ring[nextIndex % Self.ringBlocks] = power.isFinite ? power : 0
                nextIndex += 1
                written.store(nextIndex, ordering: .releasing)
                sum = 0
                filled = 0
            }
        }
    }

    /// Main: the block mean squares written after block `index`, oldest
    /// first, and the index to pass next time. At most the ring minus a small
    /// margin; an index from before the last `prepare` returns nothing and
    /// the new count.
    func blocks(after index: Int) -> (powers: [Float], next: Int) {
        let end = written.load(ordering: .acquiring)
        let start = max(index, end - (Self.ringBlocks - Self.readMargin), 0)
        guard end > start else { return ([], end) }
        var powers: [Float] = []
        powers.reserveCapacity(end - start)
        for i in start..<end {
            powers.append(ring[i % Self.ringBlocks])
        }
        return (powers, end)
    }

    /// Blocks per second at the prepared rate (100 at the usual rates).
    var blocksPerSecond: Double {
        guard sampleRate > 0, blockFrames > 0 else { return 1 / Self.blockSeconds }
        return sampleRate / Double(blockFrames)
    }

    /// The sink node that feeds `tap`. Built here, off the main actor, so the
    /// block is not inferred `@MainActor`. It holds the tap strongly (no
    /// `weak` load on the audio thread) and reads channel 0 only (buffer 0).
    static func makeSinkNode(_ tap: RoomLevelTap) -> AVAudioSinkNode {
        AVAudioSinkNode { _, frameCount, audioBufferList in
            let buffer = audioBufferList.pointee.mBuffers
            guard let data = buffer.mData else { return noErr }
            let available = Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride
            let count = min(Int(frameCount), available)
            guard count > 0 else { return noErr }
            tap.process(UnsafePointer(data.assumingMemoryBound(to: Float.self)), count: count)
            return noErr
        }
    }
}
