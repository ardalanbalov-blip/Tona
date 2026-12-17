// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/RoomSpeakerSettings.swift @ 2c4107c7
import AVFoundation
import Foundation

/// Speaker mode: with no headphones connected, Tona plays through the phone's
/// own speaker (Somna on the bedside table). Never the earpiece receiver
/// (`OutputSafety`). The microphone is never played.
struct SpeakerSettings: Codable, Equatable {
    static let key = "tona.speaker.v1"
    /// Play through the phone's speaker when no headphones are connected.
    var enabled = true

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Self()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
    }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        if let data = defaults.data(forKey: key), let value = try? JSONDecoder().decode(Self.self, from: data) {
            return value
        }
        return Self()
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    /// iOS 18.2+: the microphone without the speaker's sound (certain 2024-and-later iPhones).
    static var echoCancelledInputEnabled: Bool {
        if #available(iOS 18.2, *) { return AVAudioSession.sharedInstance().isEchoCancelledInputEnabled }
        return false
    }
}
