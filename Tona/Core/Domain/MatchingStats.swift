import Foundation

/// How many matchings were started, completed and skipped on this phone.
/// The spec counts locally how many finish matching, the step before the
/// paywall. Only kept in UserDefaults; never sent anywhere.
struct MatchingStats: Codable, Equatable {
    static let key = "tona.matching.stats.v1"

    var started = 0, completed = 0, skipped = 0

    private enum CodingKeys: String, CodingKey {
        case started, completed, skipped
    }

    /// The saved counts; zero when nothing readable is saved.
    static func load(from defaults: UserDefaults = .standard) -> MatchingStats {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode(MatchingStats.self, from: data) else { return MatchingStats() }
        return value
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// Loads, changes and saves in one go:
    /// `MatchingStats.record { $0.completed += 1 }`.
    static func record(_ change: (inout MatchingStats) -> Void, defaults: UserDefaults = .standard) {
        var value = load(from: defaults)
        change(&value)
        value.save(to: defaults)
    }
}

extension MatchingStats {
    /// Each count on its own, so a missing or broken field is zero; a
    /// negative count becomes zero.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        started = max(0, (try? container.decodeIfPresent(Int.self, forKey: .started)) ?? 0)
        completed = max(0, (try? container.decodeIfPresent(Int.self, forKey: .completed)) ?? 0)
        skipped = max(0, (try? container.decodeIfPresent(Int.self, forKey: .skipped)) ?? 0)
    }
}
