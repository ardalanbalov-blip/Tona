import Foundation
import Testing
@testable import Tona

struct MatchingStatsTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "MatchingStatsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    @Test func keyIsTonasOwn() {
        #expect(MatchingStats.key == "tona.matching.stats.v1")
    }

    @Test func nothingSavedIsZero() throws {
        try withDefaults { defaults in
            #expect(MatchingStats.load(from: defaults) == MatchingStats())
            #expect(MatchingStats.load(from: defaults).started == 0)
            #expect(MatchingStats.load(from: defaults).completed == 0)
            #expect(MatchingStats.load(from: defaults).skipped == 0)
        }
    }

    @Test func saveAndLoadRoundTrip() throws {
        try withDefaults { defaults in
            let stats = MatchingStats(started: 5, completed: 3, skipped: 1)
            stats.save(to: defaults)
            #expect(defaults.data(forKey: MatchingStats.key) != nil)
            #expect(MatchingStats.load(from: defaults) == stats)
        }
    }

    @Test func recordCountsEachStep() throws {
        try withDefaults { defaults in
            MatchingStats.record({ $0.started += 1 }, defaults: defaults)
            MatchingStats.record({ $0.completed += 1 }, defaults: defaults)
            MatchingStats.record({ $0.started += 1 }, defaults: defaults)
            MatchingStats.record({ $0.skipped += 1 }, defaults: defaults)
            #expect(MatchingStats.load(from: defaults) == MatchingStats(started: 2, completed: 1, skipped: 1))
        }
    }

    @Test func unreadableDataIsZeroAndMissingFieldsAreZero() throws {
        try withDefaults { defaults in
            defaults.set(Data("not json".utf8), forKey: MatchingStats.key)
            #expect(MatchingStats.load(from: defaults) == MatchingStats())

            defaults.set(Data(#"{"completed": 4, "started": -2}"#.utf8), forKey: MatchingStats.key)
            #expect(MatchingStats.load(from: defaults) == MatchingStats(started: 0, completed: 4, skipped: 0))
        }
    }
}
