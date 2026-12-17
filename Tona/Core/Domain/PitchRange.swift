import Foundation

/// Where a matched pitch lies, in three broad ranges. The Ljud screen ranks
/// the nature sounds by it (PitchFit), and Hem shows it as a word.
enum PitchRange: String, Codable, CaseIterable, Identifiable {
    case low, mid, high

    /// Below this a pitch is low, Hz.
    static let lowUpperHz = 2_000.0
    /// Below this (and from `lowUpperHz`) a pitch is mid, Hz; from here it is high.
    static let midUpperHz = 6_000.0

    var id: String { rawValue }

    /// Below 2 kHz low, below 6 kHz mid, else high. A value that is not a
    /// number counts as mid, like the broad standard profile (4 kHz).
    init(frequencyHz: Double) {
        if frequencyHz.isNaN {
            self = .mid
        } else if frequencyHz < Self.lowUpperHz {
            self = .low
        } else if frequencyHz < Self.midUpperHz {
            self = .mid
        } else {
            self = .high
        }
    }

    /// "Tonläge" in every title: a bare "Högt" is already the volume slider's
    /// "loud", and one Swedish key holds one translation.
    var title: String {
        switch self {
        case .low: return String(localized: "Lågt tonläge")
        case .mid: return String(localized: "Medelhögt tonläge")
        case .high: return String(localized: "Högt tonläge")
        }
    }
}
