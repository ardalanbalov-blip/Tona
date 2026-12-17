// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/ListeningSpatialMode.swift @ 2c4107c7
import Foundation

/// The sound stage in headphones: as the sound is (Original), or Naturlig rymd,
/// a spatial stage that follows the head where the headphones report motion
/// (`ListeningSpatialOutput`). Not saved on its own: `SoundSettings.spatial`
/// holds the choice, and the owner plays `.original` on the phone's speaker.
enum ListeningSpatialMode: String, CaseIterable {
    case original
    case natural

    var title: String {
        switch self {
        case .original: return String(localized: "Original")
        case .natural: return String(localized: "Naturlig rymd")
        }
    }
}
