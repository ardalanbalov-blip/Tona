import Foundation

/// The span Dagbok's trend and nights with sound cover: the last 14 or 90
/// days, today included.
enum DiaryPeriod: Int, CaseIterable, Identifiable {
    case twoWeeks = 14
    case quarter = 90

    var id: Int { rawValue }

    /// Calendar days, today included.
    var days: Int { rawValue }

    /// "14 dagar", "90 dagar".
    var title: String { String(localized: "\(Int(rawValue)) dagar") }
}
