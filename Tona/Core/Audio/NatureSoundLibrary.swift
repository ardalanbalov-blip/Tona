import Foundation

/// Every nature sound Tona offers, in this order: the 7 long recordings, the
/// 18 loops of masks.json and the sound lab's textures (its one-shot events
/// are left out). A loop or lab sound whose file is missing is left out too.
enum NatureSoundLibrary {
    static var all: [NatureSound] { catalogue }

    private static let catalogue: [NatureSound] = {
        let backgrounds = BackgroundSound.allCases.map { NatureSound(source: .background($0)) }
        let masks = MaskSoundLibrary.all.filter { $0.url != nil }.map { NatureSound(source: .mask($0)) }
        let lab = LabMaskSoundLibrary.available.filter { !$0.isEvent }.map { NatureSound(source: .lab($0)) }
        return backgrounds + masks + lab
    }()

    private static let byID: [String: NatureSound] =
        Dictionary(catalogue.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    /// The sound with this id; nil for nil, an unknown id or a lab event.
    static func sound(id: String?) -> NatureSound? {
        guard let id else { return nil }
        return byID[id]
    }

    /// Ditt ljud and Det tjuter nu: rain; Somna: heavy rain; Fokus: light
    /// rain. All three are steady.
    static func defaultSound(for mode: SoundMode) -> NatureSound {
        switch mode {
        case .yourSound, .ringingNow: return NatureSound(source: .background(.rain))
        case .sleep: return NatureSound(source: .background(.heavyRain))
        case .focus: return NatureSound(source: .background(.lightRain))
        }
    }

    /// What a mode offers (`offers(_:in:)`).
    static func choices(for mode: SoundMode) -> [NatureSound] {
        all.filter { offers($0, in: mode) }
    }

    /// Fokus and Det tjuter nu offer only the steady sounds; Somna only the
    /// long recordings, the ones it can make darker; Ditt ljud every sound.
    static func offers(_ sound: NatureSound, in mode: SoundMode) -> Bool {
        (!mode.steadyOnly || sound.isSteady) && (!mode.darker || sound.canBeDarker)
    }

    /// The sound a mode plays for a saved choice: the chosen sound when it
    /// exists and the mode offers it, else the mode's default.
    static func sound(id: String?, for mode: SoundMode) -> NatureSound {
        guard let chosen = sound(id: id), offers(chosen, in: mode) else { return defaultSound(for: mode) }
        return chosen
    }
}
