import Foundation
import Testing
@testable import Tona

/// The remembered Somna length: 30 minutes until the listener chooses, every
/// choice survives a save and a load, and a value Tona does not know falls
/// back to 30 minutes.
struct SleepChoiceTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "SleepChoiceTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    @Test func keyIsTonasOwn() {
        #expect(SleepChoice.key == "tona.sleep.duration")
    }

    @Test func nothingSavedIsThirtyMinutes() throws {
        try withDefaults { defaults in
            #expect(SleepChoice.load(from: defaults) == .minutes(30))
            #expect(SleepChoice.defaultDuration == .minutes(30))
        }
    }

    @Test func everyChoiceSurvivesSaveAndLoad() throws {
        try withDefaults { defaults in
            for choice in SleepDuration.sleepChoices {
                SleepChoice.save(choice, to: defaults)
                #expect(defaults.string(forKey: SleepChoice.key) == choice.id)
                #expect(SleepChoice.load(from: defaults) == choice)
            }
        }
    }

    @Test func choicesAreTheSpecsLengths() {
        #expect(SleepDuration.sleepChoices == [.minutes(15), .minutes(30), .minutes(45), .minutes(60), .wholeNight])
    }

    @Test func unknownIdGivesTheDefault() throws {
        try withDefaults { defaults in
            for id in ["", "minutes.", "minutes.abc", "minutes.0", "minutes.-15", "minutes.20", "hours.1",
                       "WholeNight", " minutes.30", "minutes.30 "] {
                defaults.set(id, forKey: SleepChoice.key)
                #expect(SleepChoice.load(from: defaults) == .minutes(30), "id \(id)")
            }
        }
    }

    @Test func aValueOfAnotherTypeGivesTheDefault() throws {
        try withDefaults { defaults in
            defaults.set(45, forKey: SleepChoice.key)
            #expect(SleepChoice.load(from: defaults) == .minutes(30))
            defaults.set(Data([1, 2, 3]), forKey: SleepChoice.key)
            #expect(SleepChoice.load(from: defaults) == .minutes(30))
        }
    }

    @Test func idsReadBack() {
        for choice in SleepDuration.sleepChoices {
            #expect(SleepDuration(id: choice.id) == choice)
        }
        #expect(SleepDuration(id: "minutes.20") == .minutes(20))
        #expect(SleepDuration(id: "minutes.0") == nil)
        #expect(SleepDuration(id: "night") == nil)
    }
}
