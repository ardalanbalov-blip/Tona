import Foundation
import Observation

/// Följ rummet's meter. Four times a second it reads the 10 ms mean squares
/// that `RoomLevelTap` wrote, keeps the last `FollowRoomRule.medianSeconds` of
/// them and takes their median as the room level. The first full window is the
/// reference; the offset then steps toward `FollowRoomRule.target` at most
/// 1 dB per second and goes to the owner through `onOffset`. Only levels leave
/// the tap: no samples are read, kept or sent here. Main thread only.
@MainActor @Observable final class AmbientLevelMeter {
    static let tickSeconds = 0.25
    /// No new blocks for this long: the microphone is gone.
    static let lostAfterSeconds = 2.0
    /// A late tick (the app was busy) steps at most this much time.
    static let maxStepSeconds = 0.5

    /// The room level in dBFS of the microphone signal, NOT dB SPL; nil until
    /// the first full window and after `stop`.
    private(set) var roomDB: Double? = nil
    /// The applied Följ rummet offset in dB.
    private(set) var offsetDB: Double = 0
    private(set) var isRunning = false
    /// Called on main when `offsetDB` changes while running. `stop` does not call it.
    @ObservationIgnored var onOffset: ((Double) -> Void)?
    /// Called on main when the meter stopped by itself because the microphone
    /// went away; `offsetDB` keeps its last value.
    @ObservationIgnored var onLost: (() -> Void)?
    /// The highest offset the owner can apply (its headroom under the output
    /// ceiling). The meter never waits above it: it climbs from there at most
    /// 1 dB per second, and a noisier room lowers the sound at once. Lowering
    /// it lowers `offsetDB` at once, without calling `onOffset`.
    @ObservationIgnored var maxOffsetDB: Double = .infinity {
        didSet {
            let limit = offsetLimit
            if limit.isFinite, offsetDB > limit { offsetDB = limit }
        }
    }

    @ObservationIgnored private let tap: RoomLevelTap
    /// The last `FollowRoomRule.medianSeconds` of mean squares, a ring
    /// allocated once per window size.
    @ObservationIgnored private var window: [Float]
    @ObservationIgnored private var windowCount = 0
    @ObservationIgnored private var windowNext = 0
    @ObservationIgnored private var nextBlock = 0
    @ObservationIgnored private var referenceDB: Double?
    @ObservationIgnored private var anchorOffsetDB = 0.0
    @ObservationIgnored private var rangeDB = 6.0
    @ObservationIgnored private var lastBlocksAt = Date()
    @ObservationIgnored private var lastTickAt = Date()
    @ObservationIgnored private var timer: Timer?

    init(tap: RoomLevelTap) {
        self.tap = tap
        window = [Float](repeating: 0, count: Self.windowCapacity(blocksPerSecond: 1 / RoomLevelTap.blockSeconds))
    }

    /// Starts with the offset at 0; the first full window is the reference.
    func start(rangeDB: Double) {
        start(rangeDB: rangeDB, initialOffsetDB: 0)
    }

    /// Starts at `initialOffsetDB` (a restart keeps the level it had): the
    /// reference is set so the first full window asks for that offset.
    func start(rangeDB: Double, initialOffsetDB: Double) {
        timer?.invalidate()
        timer = nil
        let capacity = Self.windowCapacity(blocksPerSecond: tap.blocksPerSecond)
        if window.count != capacity { window = [Float](repeating: 0, count: capacity) }
        windowCount = 0
        windowNext = 0
        nextBlock = 0
        referenceDB = nil
        roomDB = nil
        self.rangeDB = Self.sanitizedRange(rangeDB)
        var initial = initialOffsetDB.isFinite ? min(self.rangeDB, max(-self.rangeDB, initialOffsetDB)) : 0
        if offsetLimit.isFinite { initial = min(initial, offsetLimit) }
        anchorOffsetDB = initial
        if offsetDB != initial { offsetDB = initial }
        let now = Date()
        lastBlocksAt = now
        lastTickAt = now
        isRunning = true
        let next = Timer(timeInterval: Self.tickSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    /// The ± range in dB. An offset outside the new range moves inside it at
    /// once; while running, the new offset goes to the owner (`onOffset`).
    func setRange(_ rangeDB: Double) {
        self.rangeDB = Self.sanitizedRange(rangeDB)
        let clamped = min(self.rangeDB, max(-self.rangeDB, offsetDB))
        guard clamped != offsetDB else { return }
        offsetDB = clamped
        if isRunning { onOffset?(clamped) }
    }

    private static func sanitizedRange(_ rangeDB: Double) -> Double {
        rangeDB.isFinite ? abs(rangeDB) : 0
    }

    /// `maxOffsetDB`; a value that is not finite is no limit (the owner still
    /// clamps what it applies).
    private var offsetLimit: Double {
        maxOffsetDB.isFinite ? maxOffsetDB : .infinity
    }

    /// Stops reading. `keepOffset`: the offset stays where it is (the
    /// microphone was lost: the sound continues at the last level); otherwise
    /// it becomes 0. Never calls `onOffset`.
    func stop(keepOffset: Bool) {
        timer?.invalidate()
        timer = nil
        if isRunning { isRunning = false }
        if roomDB != nil { roomDB = nil }
        if !keepOffset, offsetDB != 0 { offsetDB = 0 }
    }

    private func tick() {
        guard isRunning else { return }
        let now = Date()
        let elapsed = min(Self.maxStepSeconds, max(0, now.timeIntervalSince(lastTickAt)))
        lastTickAt = now
        let read = tap.blocks(after: nextBlock)
        nextBlock = read.next
        guard !read.powers.isEmpty else {
            if now.timeIntervalSince(lastBlocksAt) >= Self.lostAfterSeconds {
                stop(keepOffset: true)
                onLost?()
            }
            return
        }
        lastBlocksAt = now
        for power in read.powers where power.isFinite {
            window[windowNext] = power
            windowNext = (windowNext + 1) % window.count
            if windowCount < window.count { windowCount += 1 }
        }
        guard windowCount == window.count, let median = FollowRoomRule.median(window) else { return }
        let room = FollowRoomRule.roomDB(medianPower: median)
        roomDB = room
        let reference: Double
        if let referenceDB {
            reference = referenceDB
        } else {
            // The first full window asks for the offset the meter started at.
            reference = room + anchorOffsetDB / FollowRoomRule.gainPerDB
            referenceDB = reference
        }
        // Never above what the owner can apply, so the offset neither waits
        // above the headroom nor jumps when the headroom grows.
        let limit = offsetLimit
        let target = min(limit, FollowRoomRule.target(roomDB: room, referenceDB: reference, rangeDB: rangeDB))
        let next = FollowRoomRule.step(from: min(offsetDB, limit), toward: target, seconds: elapsed)
        guard abs(next - offsetDB) > 0.0005 else { return }
        offsetDB = next
        onOffset?(next)
    }

    /// Blocks in one median window, at least 1 and at most the tap's ring.
    nonisolated static func windowCapacity(blocksPerSecond: Double) -> Int {
        let rate = blocksPerSecond.isFinite && blocksPerSecond > 0 ? blocksPerSecond : 1 / RoomLevelTap.blockSeconds
        return min(RoomLevelTap.ringBlocks, max(1, Int((FollowRoomRule.medianSeconds * rate).rounded())))
    }
}
