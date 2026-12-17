import Foundation

/// How long a session plays before it fades out: a number of minutes, or
/// the whole night (no timer).
enum SleepDuration: Hashable, Codable {
    case minutes(Int), wholeNight

    /// What Somna offers.
    static let sleepChoices: [SleepDuration] = [.minutes(15), .minutes(30), .minutes(45), .minutes(60), .wholeNight]

    /// The length in seconds; nil for the whole night.
    var seconds: TimeInterval? {
        switch self {
        case .minutes(let minutes): return TimeInterval(max(0, minutes)) * 60
        case .wholeNight: return nil
        }
    }

    var title: String {
        switch self {
        case .minutes(let minutes): return String(localized: "\(Int(minutes)) min")
        case .wholeNight: return String(localized: "Hela natten")
        }
    }

    /// `title` in whole words, for VoiceOver ("30 minuter", "Hela natten").
    var spokenTitle: String {
        switch self {
        case .minutes(let minutes): return String(localized: "\(Int(minutes)) minuter")
        case .wholeNight: return String(localized: "Hela natten")
        }
    }
}

extension SleepDuration: Identifiable {
    /// "minutes.15" or "wholeNight", for lists.
    var id: String {
        switch self {
        case .minutes(let minutes): return "minutes.\(minutes)"
        case .wholeNight: return "wholeNight"
        }
    }

    /// The duration an `id` names: "minutes.<n>" with n above zero, or
    /// "wholeNight". Nil for any other text.
    init?(id: String) {
        if id == "wholeNight" {
            self = .wholeNight
            return
        }
        let prefix = "minutes."
        guard id.hasPrefix(prefix), let minutes = Int(id.dropFirst(prefix.count)), minutes > 0 else { return nil }
        self = .minutes(minutes)
    }
}
