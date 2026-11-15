import Foundation

/// The four ways Tona plays the listener's sound. Each mode is the same
/// mixer with other defaults: band strength, nature sound, timer and colour.
enum SoundMode: String, Codable, CaseIterable, Identifiable {
    case yourSound, ringingNow, sleep, focus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .yourSound: return String(localized: "Ditt ljud")
        case .ringingNow: return String(localized: "Det tjuter nu")
        case .sleep: return String(localized: "Somna")
        case .focus: return String(localized: "Fokus")
        }
    }

    /// SF Symbols that exist in iOS 18: waveform and scope (SF Symbols 1),
    /// bolt.heart and moon.zzz (SF Symbols 2).
    var symbol: String {
        switch self {
        case .yourSound: return "waveform"
        case .ringingNow: return "bolt.heart"
        case .sleep: return "moon.zzz"
        case .focus: return "scope"
        }
    }

    /// Det tjuter nu runs for ten minutes; the others play until stopped
    /// (Somna asks the listener).
    var defaultDuration: SleepDuration? { self == .ringingNow ? .minutes(10) : nil }

    /// Added to `SoundSettings.bandOffsetDB`: Det tjuter nu a little
    /// stronger, Somna a little weaker.
    var bandOffsetDB: Double {
        switch self {
        case .ringingNow: return 3
        case .sleep: return -4
        case .yourSound, .focus: return 0
        }
    }

    /// Somna: the recordings are softened further (a lower low-pass). Only
    /// the long recordings can be (`NatureSound.canBeDarker`), so Somna plays
    /// only them (`NatureSoundLibrary.offers`).
    var darker: Bool { self == .sleep }

    /// Fokus, and Det tjuter nu with its calm sound: only steady nature
    /// sounds, no birds and no sudden events.
    var steadyOnly: Bool { self == .focus || self == .ringingNow }

    /// A timer of this mode fades out over at most this long (never more than
    /// half its length): Somna over its last five minutes; Det tjuter nu only
    /// over its last 30 seconds, so the sound does not fall away in the middle
    /// of its ten minutes.
    var timerFadeSeconds: TimeInterval { self == .ringingNow ? 30 : SleepTimer.fadeSeconds }
}

extension SoundSettings {
    /// Följ rummet is on and not turned off for this mode.
    func followsRoom(in mode: SoundMode) -> Bool {
        followRoom && !followRoomOffModes.contains(mode.rawValue)
    }
}
