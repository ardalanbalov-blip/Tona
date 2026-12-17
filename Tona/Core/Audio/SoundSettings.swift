// Mönster från Misoki: Misoki/Core/Audio/MaskingBackgroundSettings.swift @ 2c4107c7
import Foundation

/// The listener's sound choices, saved as JSON in UserDefaults. Every field
/// decodes on its own, so a value saved by an older version keeps what it has
/// and takes the defaults for the rest. Levels are in dB.
struct SoundSettings: Codable, Equatable {
    /// The chosen nature sound (a `NatureSound` id); nil plays the mode's default sound.
    var natureSoundID: String? = nil
    /// The nature sound's level relative to its prepared level, `natureLevelRange`.
    var natureLevelDB: Double = -8
    /// "Styrka": the noise band's level relative to the matched level, `bandOffsetRange`.
    var bandOffsetDB: Double = -6
    /// The noise band's width in octaves, `bandWidthRange`.
    var bandWidthOctaves: Double = 1
    /// Master volume, `volumeRange` (0 is the loudest).
    var volumeDB: Double = 0
    /// Naturlig rymd: spatial output, with headphones only.
    var spatial: Bool = false
    /// Följ rummet: the level follows how quiet the room is.
    var followRoom: Bool = true
    /// How far Följ rummet may move the level, ± dB, `followRoomRange`.
    var followRoomRangeDB: Double = 6
    /// Sound mode raw values where Följ rummet is off.
    var followRoomOffModes: [String] = []

    static let natureLevelRange: ClosedRange<Double> = -30...6
    static let bandOffsetRange: ClosedRange<Double> = -18...0
    static let bandWidthRange: ClosedRange<Double> = 0.5...2
    static let volumeRange: ClosedRange<Double> = -30...0
    static let followRoomRange: ClosedRange<Double> = 2...10

    static let key = "tona.sound.v1"

    init() {}

    init(from decoder: Decoder) throws {
        let fallback = SoundSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        natureSoundID = try c.decodeIfPresent(String.self, forKey: .natureSoundID)
        natureLevelDB = try c.decodeIfPresent(Double.self, forKey: .natureLevelDB) ?? fallback.natureLevelDB
        bandOffsetDB = try c.decodeIfPresent(Double.self, forKey: .bandOffsetDB) ?? fallback.bandOffsetDB
        bandWidthOctaves = try c.decodeIfPresent(Double.self, forKey: .bandWidthOctaves) ?? fallback.bandWidthOctaves
        volumeDB = try c.decodeIfPresent(Double.self, forKey: .volumeDB) ?? fallback.volumeDB
        spatial = try c.decodeIfPresent(Bool.self, forKey: .spatial) ?? fallback.spatial
        followRoom = try c.decodeIfPresent(Bool.self, forKey: .followRoom) ?? fallback.followRoom
        followRoomRangeDB = try c.decodeIfPresent(Double.self, forKey: .followRoomRangeDB) ?? fallback.followRoomRangeDB
        followRoomOffModes = try c.decodeIfPresent([String].self, forKey: .followRoomOffModes)
            ?? fallback.followRoomOffModes
    }

    /// Every level inside its range; a value that is not a number becomes its
    /// default. An empty sound id becomes nil and repeated modes are dropped.
    var sanitized: SoundSettings {
        let fallback = SoundSettings()
        var value = self
        if let id = natureSoundID, id.isEmpty { value.natureSoundID = nil }
        value.natureLevelDB = Self.clamped(natureLevelDB, to: Self.natureLevelRange, fallback: fallback.natureLevelDB)
        value.bandOffsetDB = Self.clamped(bandOffsetDB, to: Self.bandOffsetRange, fallback: fallback.bandOffsetDB)
        value.bandWidthOctaves = Self.clamped(bandWidthOctaves, to: Self.bandWidthRange,
                                              fallback: fallback.bandWidthOctaves)
        value.volumeDB = Self.clamped(volumeDB, to: Self.volumeRange, fallback: fallback.volumeDB)
        value.followRoomRangeDB = Self.clamped(followRoomRangeDB, to: Self.followRoomRange,
                                               fallback: fallback.followRoomRangeDB)
        var seen = Set<String>()
        value.followRoomOffModes = followRoomOffModes.filter { seen.insert($0).inserted }
        return value
    }

    private static func clamped(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }

    /// The saved settings, sanitized; the defaults when nothing readable is saved.
    static func load(from defaults: UserDefaults = .standard) -> SoundSettings {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode(SoundSettings.self, from: data) else { return SoundSettings() }
        return value.sanitized
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(sanitized) { defaults.set(data, forKey: Self.key) }
    }
}
