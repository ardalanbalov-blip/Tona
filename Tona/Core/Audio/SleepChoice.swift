import Foundation

/// The Somna length the listener chose last on Hem. A start of Somna without
/// a length (Hem's card, Siri, a control, a Shortcut) plays this long.
enum SleepChoice {
    /// String: `SleepDuration.id` ("minutes.30", "wholeNight").
    static let key = "tona.sleep.duration"
    /// Before the first choice, and for a saved value Somna does not offer.
    static let defaultDuration: SleepDuration = .minutes(30)

    /// The saved length when it is one of `SleepDuration.sleepChoices`;
    /// otherwise (nothing saved, an unknown or broken id) 30 minutes.
    static func load(from defaults: UserDefaults = .standard) -> SleepDuration {
        guard let id = defaults.string(forKey: key), let duration = SleepDuration(id: id),
              SleepDuration.sleepChoices.contains(duration) else { return defaultDuration }
        return duration
    }

    static func save(_ duration: SleepDuration, to defaults: UserDefaults = .standard) {
        defaults.set(duration.id, forKey: key)
    }
}
