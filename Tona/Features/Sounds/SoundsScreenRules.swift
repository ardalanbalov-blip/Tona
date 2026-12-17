import Foundation

/// The Ljud screen's decisions that need no view: the library's order, which
/// rows it shows before "Visa alla", and Följ rummet's list of modes where it
/// is off. Pure, so tests need no view.
enum SoundsScreenRules {
    /// Sounds the library shows before the listener asks for all.
    static let collapsedCount = 10

    /// The sounds that suit `range` best first, as pitch_fit.json orders
    /// them; the library's own order when there is no ranking, or when the
    /// ranking does not return every sound exactly once.
    static func ranked(_ sounds: [NatureSound], fit: PitchFit?, range: PitchRange) -> [NatureSound] {
        guard let fit else { return sounds }
        let ordered = fit.ranked(sounds, for: range)
        guard ordered.count == sounds.count, Set(ordered.map(\.id)) == Set(sounds.map(\.id)) else { return sounds }
        return ordered
    }

    /// Every sound when expanded or when they are few; otherwise the first
    /// `limit`, with the chosen sound added last when it lies further down,
    /// so its checkmark is always in view.
    static func visible(_ sounds: [NatureSound], expanded: Bool, selectedID: String?,
                        limit: Int = SoundsScreenRules.collapsedCount) -> [NatureSound] {
        guard !expanded, canExpand(sounds.count, limit: limit) else { return sounds }
        var rows = Array(sounds.prefix(max(0, limit)))
        if let selectedID, !rows.contains(where: { $0.id == selectedID }),
           let chosen = sounds.first(where: { $0.id == selectedID }) {
            rows.append(chosen)
        }
        return rows
    }

    /// The collapsed library hides some sounds.
    static func canExpand(_ count: Int, limit: Int = SoundsScreenRules.collapsedCount) -> Bool {
        count > max(0, limit)
    }

    /// The saved choice as a row id: nil (Lägets standard) also for an id the
    /// library does not have, since the modes then play their own sound.
    static func selectedID(_ saved: String?) -> String? {
        NatureSoundLibrary.sound(id: saved)?.id
    }

    /// `SoundSettings.followRoomOffModes` after the listener turned Följ
    /// rummet on (`follows`) or off for `mode`: only the four modes' raw
    /// values, each once, in `SoundMode.allCases` order.
    static func offModes(_ current: [String], mode: SoundMode, follows: Bool) -> [String] {
        var off = Set(current.filter { SoundMode(rawValue: $0) != nil })
        if follows {
            off.remove(mode.rawValue)
        } else {
            off.insert(mode.rawValue)
        }
        return SoundMode.allCases.map(\.rawValue).filter { off.contains($0) }
    }
}
