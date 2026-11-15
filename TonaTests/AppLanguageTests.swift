// Kopierad från Misoki: MisokiTests/AppLanguageTests.swift @ 2c4107c7
import Foundation
import Testing
@testable import Tona

/// Mer › Språk: the choice is iOS's own per-app "AppleLanguages" in the app's defaults domain. Each test uses a
/// suite of its own, whose domain is the suite's name.
@Suite(.serialized)
struct AppLanguageTests {
    /// What the app's own domain holds, as iOS reads it at the next launch.
    private func stored(_ defaults: UserDefaults, _ suite: String) -> [String]? {
        defaults.persistentDomain(forName: suite)?[AppLanguage.key] as? [String]
    }

    private func hasKey(_ defaults: UserDefaults, _ suite: String) -> Bool {
        defaults.persistentDomain(forName: suite)?.keys.contains(AppLanguage.key) == true
    }

    @Test func followsThePhoneByDefault() throws {
        let suite = "AppLanguageTests.default"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let language = AppLanguage(defaults: defaults, bundleIdentifier: suite)
        // The phone's own list in the global domain is not a choice.
        #expect(language.current == nil)
        #expect(!hasKey(defaults, suite))
        #expect(AppLanguage(defaults: defaults, bundleIdentifier: nil).current == nil)
    }

    @Test func setAndClear() throws {
        let suite = "AppLanguageTests.setAndClear"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let language = AppLanguage(defaults: defaults, bundleIdentifier: suite)
        language.choose(.de)
        #expect(language.current == .de)
        #expect(stored(defaults, suite) == ["de"])
        for choice in AppLanguage.Choice.allCases {
            language.choose(choice)
            #expect(language.current == choice)
            #expect(stored(defaults, suite) == [choice.rawValue])
        }
        // Samma som telefonen removes the key, as iOS's own setting does.
        language.choose(nil)
        #expect(language.current == nil)
        #expect(!hasKey(defaults, suite))
    }

    @Test func unknownStoredCodeFollowsThePhone() throws {
        let suite = "AppLanguageTests.unknown"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let language = AppLanguage(defaults: defaults, bundleIdentifier: suite)
        for codes in [["pt-BR"], ["zh-Hans", "ja"], [""], []] {
            defaults.set(codes, forKey: AppLanguage.key)
            #expect(language.current == nil, "\(codes)")
        }
        defaults.set("de", forKey: AppLanguage.key)
        #expect(language.current == nil)
        // A region variant, as the Settings app may store it, is still the language.
        defaults.set(["en-GB", "sv"], forKey: AppLanguage.key)
        #expect(language.current == .en)
        defaults.set(["fr_CA"], forKey: AppLanguage.key)
        #expect(language.current == .fr)
        // Further down the list, as iOS also looks there.
        defaults.set(["zh-Hans", "nl"], forKey: AppLanguage.key)
        #expect(language.current == .nl)
    }

    @Test func everyShippedLanguageNamedInItself() {
        #expect(AppLanguage.Choice.allCases.map(\.rawValue) == ["sv", "en", "de", "nl", "es", "fr"])
        #expect(AppLanguage.Choice.allCases.map(\.nativeName)
                == ["Svenska", "English", "Deutsch", "Nederlands", "Español", "Français"])
        let declared = Bundle.main.object(forInfoDictionaryKey: "CFBundleLocalizations") as? [String] ?? []
        #expect(Set(declared) == Set(AppLanguage.Choice.allCases.map(\.rawValue)))
    }
}
