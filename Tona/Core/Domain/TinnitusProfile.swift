import Foundation

/// One matching result: the sound that resembled the listener's tinnitus and
/// the level where it just covered it. Matcha om adds a new profile; the old
/// ones stay for the trend (ProfileStore). Nothing here is a hearing
/// measurement: the level is in dBFS of Tona's own output.
struct TinnitusProfile: Codable, Equatable, Identifiable {
    var id: UUID
    var kind: ToneKind
    var frequencyHz: Double
    var ear: Ear
    /// The level where the sound just covered the tinnitus, dBFS RMS.
    var levelDBFS: Double
    var date: Date
    /// The broad default used when matching was skipped.
    var isStandard: Bool

    /// The standard profile's centre, Hz.
    static let standardFrequencyHz = 4_000.0
    /// The standard profile's level, dBFS RMS.
    static let standardLevelDBFS = -50.0

    init(id: UUID = UUID(), kind: ToneKind, frequencyHz: Double, ear: Ear, levelDBFS: Double,
         date: Date = Date(), isStandard: Bool = false) {
        self.id = id
        self.kind = kind
        self.frequencyHz = frequencyHz
        self.ear = ear
        self.levelDBFS = levelDBFS
        self.date = date
        self.isStandard = isStandard
    }

    /// Noise around 4 kHz in both ears at −50 dBFS: what Tona plays when the
    /// listener skipped matching.
    static func standard(date: Date = Date()) -> TinnitusProfile {
        TinnitusProfile(kind: .noise, frequencyHz: standardFrequencyHz, ear: .both,
                        levelDBFS: standardLevelDBFS, date: date, isStandard: true)
    }

    var pitchRange: PitchRange { PitchRange(frequencyHz: frequencyHz) }

    /// The frequency inside the generator's range and the level inside the
    /// matching range; a value that is not a number becomes the standard one.
    /// For profiles read back from disk.
    var sanitized: TinnitusProfile {
        var value = self
        value.frequencyHz = frequencyHz.isFinite
            ? min(ToneGenerator.maximumHz, max(ToneGenerator.minimumHz, frequencyHz))
            : Self.standardFrequencyHz
        let range = SoundSafety.matchingLevelRange
        value.levelDBFS = levelDBFS.isFinite
            ? min(range.upperBound, max(range.lowerBound, levelDBFS))
            : Self.standardLevelDBFS
        return value
    }
}
