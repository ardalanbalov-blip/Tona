import Foundation

/// Följ rummet as pure rules, tested without a microphone. The room level is
/// the median of 10 ms mean squares over `medianSeconds`, so a door that slams
/// does not move the sound. A quieter room raises Ditt ljud, a noisier room
/// lowers it, `gainPerDB` dB per dB, within the listener's ± range and never
/// faster than `maxStepDBPerSecond`. Levels are dBFS of the microphone signal,
/// not dB SPL.
struct FollowRoomRule {
    /// The applied offset never moves faster than this.
    static let maxStepDBPerSecond = 1.0
    /// The median window.
    static let medianSeconds = 3.0
    /// A room 10 dB quieter raises Ditt ljud 5 dB.
    static let gainPerDB = 0.5
    /// Mean squares below this count as this (-120 dBFS).
    static let floorPower: Float = 1e-12

    /// The median of the finite values; nil when there are none. Allocates:
    /// main thread only, never the audio thread.
    static func median(_ values: [Float]) -> Float? {
        let sorted = values.filter { $0.isFinite }.sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// dBFS of a mean square: 10·log10(max(p, 1e-12)).
    static func roomDB(medianPower: Float) -> Double {
        let power = medianPower.isFinite ? max(medianPower, floorPower) : floorPower
        return 10 * log10(Double(power))
    }

    /// The offset the room asks for: positive when the room is quieter than
    /// the reference, clamped to ±`rangeDB`.
    static func target(roomDB: Double, referenceDB: Double, rangeDB: Double) -> Double {
        guard roomDB.isFinite, referenceDB.isFinite else { return 0 }
        let range = rangeDB.isFinite ? abs(rangeDB) : 0
        let wanted = gainPerDB * (referenceDB - roomDB)
        return min(range, max(-range, wanted))
    }

    /// One step from `current` toward `target`, at most `maxStepDBPerSecond`
    /// times `seconds`.
    static func step(from current: Double, toward target: Double, seconds: Double) -> Double {
        let from = current.isFinite ? current : 0
        guard target.isFinite else { return from }
        let limit = maxStepDBPerSecond * (seconds.isFinite ? max(0, seconds) : 0)
        return from + min(limit, max(-limit, target - from))
    }
}
