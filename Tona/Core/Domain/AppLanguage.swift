// Kopierad från Misoki: Misoki/Core/Domain/AppLanguage.swift @ 2c4107c7
import Foundation

/// The language Tona shows, chosen under Mer › Språk.
///
/// Stored the way iOS's own per-app setting (Inställningar › Tona › Språk) stores it: "AppleLanguages" = [code]
/// in the app's own defaults domain, and no key at all to follow the phone. iOS reads it when Tona starts, so a
/// change shows once the app has been closed and opened again; an app cannot restart itself. The key is iOS's own,
/// the one persisted key without Tona's prefix.
struct AppLanguage {
    /// Tona's six languages (CFBundleLocalizations), each named in itself. The names are never translated.
    enum Choice: String, CaseIterable, Identifiable, Sendable {
        case sv, en, de, nl, es, fr

        var id: String { rawValue }

        var nativeName: String {
            switch self {
            case .sv: return "Svenska"
            case .en: return "English"
            case .de: return "Deutsch"
            case .nl: return "Nederlands"
            case .es: return "Español"
            case .fr: return "Français"
            }
        }

        /// The language of a stored code such as "de" or "en-GB"; nil for a language Tona does not have.
        init?(code: String) {
            let language = code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { $0.lowercased() } ?? ""
            self.init(rawValue: language)
        }
    }

    static let key = "AppleLanguages"

    private let defaults: UserDefaults
    /// The domain `defaults` writes to: the bundle ID for `.standard`, the suite's name in tests.
    private let domain: String?

    init(defaults: UserDefaults = .standard, bundleIdentifier: String? = Bundle.main.bundleIdentifier) {
        self.defaults = defaults
        self.domain = bundleIdentifier
    }

    /// The chosen language, the first in the stored list that Tona has, as iOS picks it; nil when Tona follows
    /// the phone, also when none of the stored languages is one of Tona's. Read from the app's own domain only:
    /// `defaults.array(forKey:)` falls back to the phone's list in the global domain, which would look like a
    /// choice.
    var current: Choice? {
        guard let domain, let codes = defaults.persistentDomain(forName: domain)?[Self.key] as? [String] else { return nil }
        for code in codes {
            if let choice = Choice(code: code) { return choice }
        }
        return nil
    }

    /// Saves the choice for the next launch; nil follows the phone again.
    func choose(_ choice: Choice?) {
        if let choice {
            defaults.set([choice.rawValue], forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }
}
