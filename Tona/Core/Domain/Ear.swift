import Foundation

/// Where the tinnitus is heard, and so where Tona plays its matched sound:
/// the left ear, the right ear or both. Saved in the tinnitus profile, so the
/// raw values never change.
enum Ear: String, Codable, CaseIterable, Identifiable {
    case left
    case right
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: return String(localized: "Vänster")
        case .right: return String(localized: "Höger")
        case .both: return String(localized: "Båda")
        }
    }

    /// Each channel's gain: left plays only in the left channel, right only in
    /// the right, both in both at full level.
    var channelGains: (left: Float, right: Float) {
        switch self {
        case .left: return (1, 0)
        case .right: return (0, 1)
        case .both: return (1, 1)
        }
    }
}
