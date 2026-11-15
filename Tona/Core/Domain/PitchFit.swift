import Foundation

/// How well each nature sound suits a pitch range: the order from
/// `Soundscapes/pitch_fit.json`, worked out once by
/// `Scripts/make_pitch_fit.py` from the steady level each sound keeps near
/// the range at the level Tona plays it. The Ljud screen lists the sounds in
/// this order for the listener's `PitchRange`.
struct PitchFit: Decodable, Sendable {
    struct Ranking: Decodable, Sendable {
        /// The first few of `order`, shown as the best fit.
        let best: [String]?
        /// Every offered sound id, best fit first.
        let order: [String]
        /// Ids never offered (the lab's one-shot events).
        let excluded: [Exclusion]?
    }

    struct Exclusion: Decodable, Sendable {
        let id: String
    }

    static let resourceName = "pitch_fit"
    static let subdirectory = "Soundscapes"

    let version: Int
    /// Keyed by `PitchRange.rawValue`: "low", "mid", "high".
    let ranges: [String: Ranking]

    /// The bundled file, decoded once.
    static let bundled: PitchFit? = load()

    /// `Soundscapes/pitch_fit.json` in `bundle`; nil (and a log line) when it
    /// is missing or cannot be read.
    static func load(bundle: Bundle = .main) -> PitchFit? {
        guard let url = bundle.url(forResource: resourceName, withExtension: "json", subdirectory: subdirectory) else {
            TonaLog.app.error("pitch_fit.json is missing from the bundle")
            return nil
        }
        do {
            return try PitchFit(data: try Data(contentsOf: url))
        } catch {
            TonaLog.app.error("pitch_fit.json could not be decoded: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// `sounds` with the ids the file ranks for `range` first, in the file's
    /// order; ids it does not rank keep their order after them.
    func ranked(_ sounds: [NatureSound], for range: PitchRange) -> [NatureSound] {
        let rank = ranks(for: range)
        return sounds.enumerated()
            .sorted { a, b in
                let left = rank[a.element.id] ?? Int.max
                let right = rank[b.element.id] ?? Int.max
                return left != right ? left < right : a.offset < b.offset
            }
            .map { $0.element }
    }

    /// The id is among the best fits for `range`.
    func isBest(_ id: String, for range: PitchRange) -> Bool {
        ranges[range.rawValue]?.best?.contains(id) ?? false
    }

    /// Position of each ranked id in `range`'s order (the first occurrence wins).
    private func ranks(for range: PitchRange) -> [String: Int] {
        guard let order = ranges[range.rawValue]?.order else { return [:] }
        var rank: [String: Int] = [:]
        for (index, id) in order.enumerated() where rank[id] == nil {
            rank[id] = index
        }
        return rank
    }
}

extension PitchFit {
    /// Decodes a pitch_fit.json; tests pass their own.
    init(data: Data) throws {
        self = try JSONDecoder().decode(PitchFit.self, from: data)
    }
}
