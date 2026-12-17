import Foundation

/// Hem's texts that need a little logic: the profile in short, a mode's one
/// line, and the time left on a timer. Pure, so tests need no view.
enum HomeFormat {
    /// The longest time the clock shows, seconds (99:59:59).
    static let longestClockSeconds: TimeInterval = 359_999

    /// "9:41" under an hour, "1:02:03" from an hour. Rounded up, so the clock
    /// shows 0:00 only at the very end. Negative or not a number: "0:00".
    static func clock(_ seconds: TimeInterval) -> String {
        let value = seconds.isFinite ? min(longestClockSeconds, max(0, seconds)) : 0
        let total = Int(value.rounded(.up))
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let rest = total % 60
        if hours > 0 { return "\(hours):\(twoDigits(minutes)):\(twoDigits(rest))" }
        return "\(minutes):\(twoDigits(rest))"
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }

    /// Written exactly as the matching screen wrote it
    /// (`MatchingFlowModel.frequencyText`: "250 Hz", "4 kHz", "4,12 kHz",
    /// "12,3 kHz" in Swedish), so a match reads the same everywhere. Not a
    /// number, or not above zero: an empty string.
    static func frequency(_ hz: Double) -> String {
        guard hz.isFinite, hz > 0 else { return "" }
        return MatchingFlowModel.frequencyText(hz)
    }

    /// Where the sound plays, as a short phrase.
    static func ear(_ ear: Ear) -> String {
        switch ear {
        case .left: return String(localized: "Vänster öra")
        case .right: return String(localized: "Höger öra")
        case .both: return String(localized: "Båda öronen")
        }
    }

    /// The profile's kind, pitch and ear, for example "Brus · 4 kHz · Båda öronen" or
    /// "Sus · från 4 kHz · Vänster öra". Hem and Tidigare matchningar both show it.
    static func profileDetails(_ profile: TinnitusProfile, separator: String = " · ") -> String {
        [profile.kind.title, pitch(profile), ear(profile.ear)]
            .filter { !$0.isEmpty }
            .joined(separator: separator)
    }

    /// The pitch as the generator plays it: Ton and Brus at their frequency,
    /// Sus broadband from its lower edge up (never under 4 kHz).
    static func pitch(_ profile: TinnitusProfile) -> String {
        guard profile.kind == .hiss else { return frequency(profile.frequencyHz) }
        let edge = frequency(max(ToneGenerator.hissLowerEdgeHz, profile.frequencyHz))
        return edge.isEmpty ? "" : String(localized: "från \(String(edge))")
    }

    /// One plain line under each mode on Hem. No promise of an effect.
    static func detail(for mode: SoundMode) -> String {
        switch mode {
        case .yourSound: return String(localized: "Brusband runt din ton och ett naturljud")
        case .ringingNow: return String(localized: "Lite starkare, i tio minuter")
        case .sleep: return String(localized: "Mörkare och svagare, så länge du väljer")
        case .focus: return String(localized: "Jämnt ljud utan plötsliga inslag")
        }
    }

    /// The timer fades over the whole `SleepTimer.fadeSeconds` (five
    /// minutes), so Hem may say so under Somna's time left. A short timer
    /// (for example a Somna resumed with a few minutes left) fades over half
    /// its length instead.
    static func fadesOverLastFiveMinutes(_ timer: SleepTimer) -> Bool {
        timer.fade >= SleepTimer.fadeSeconds
    }
}
