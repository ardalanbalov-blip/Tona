// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/MaskSounds.swift @ 2c4107c7
import Foundation

/// One of the 18 bundled loops: a seamless six-second loop from a CC0 field
/// recording, prepared at about −30 dBFS RMS. See `Soundscapes/Masks/masks.json`.
struct MaskSound: Codable, Hashable, Identifiable {
    let id: String
    /// The pack's group number (masks.json `trigger`). Tona does not use it;
    /// it is decoded because every entry has it.
    let trigger: Int
    /// 1–3: the pack's order within a group.
    let rank: Int
    /// The recording the loop was made from; several loops share one.
    let source: String
    let labelSV: String
    let labelEN: String
    let file: String

    enum CodingKeys: String, CodingKey {
        case id, trigger, rank, source, file
        case labelSV = "label_sv", labelEN = "label_en"
    }

    /// Swedish as written; other languages from Localizable, English when a language has none.
    var title: String {
        Bundle.main.preferredLocalizations.first == "sv" ? labelSV
            : Bundle.main.localizedString(forKey: "mask.sound.\(id)", value: labelEN, table: nil)
    }
    var url: URL? {
        Bundle.main.url(forResource: (file as NSString).deletingPathExtension,
                        withExtension: (file as NSString).pathExtension, subdirectory: MaskSoundLibrary.directory)
    }
}

/// The bundled loops in the catalogue's order; empty if masks.json is missing.
enum MaskSoundLibrary {
    static let directory = "Soundscapes/Masks"

    private struct Manifest: Decodable { let variants: [MaskSound] }

    static let all: [MaskSound] = {
        guard let url = Bundle.main.url(forResource: "masks", withExtension: "json", subdirectory: directory),
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { return [] }
        return manifest.variants
    }()
}
