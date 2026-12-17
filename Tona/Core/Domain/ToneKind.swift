import Foundation

/// What the matching sound is: a pure tone (Ton), a narrow noise band (Brus)
/// or a high hiss (Sus). Saved in the tinnitus profile, so the raw values
/// never change.
enum ToneKind: String, Codable, CaseIterable, Identifiable {
    case tone
    case noise
    case hiss

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tone: return String(localized: "Ton")
        case .noise: return String(localized: "Brus")
        case .hiss: return String(localized: "Sus")
        }
    }
}
