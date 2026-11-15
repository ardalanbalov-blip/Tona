// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/LabMaskSounds.swift @ 2c4107c7
import Foundation

/// One sound from the sound lab's catalogue (lab.json, 2026-10-17): a CC0
/// Freesound recording, level-matched by the lab. A texture loops over its
/// exact window; an event is one gesture. The files are the lab's MP3s
/// unchanged and ship in the app, in `SoundLab`; `lab.json` and
/// `CREDITS.txt` are in `Soundscapes/Lab`.
struct LabMaskSound: Decodable, Hashable, Identifiable, Sendable {
    /// The Freesound id; the file is `<id>.mp3`.
    let id: String
    let group: String
    /// "texture" or "event".
    let kind: String
    /// Swedish, as the lab shows it; also its key in Localizable.xcstrings.
    let name: String
    let desc: String
    let author: String
    let title: String
    let source: String
    let license: String
    /// The lab's flag for a recording with voices, coughs, sniffs or pops in it.
    let maybeTrigger: Bool
    /// Positions below are in samples at this rate, the encoder delay removed.
    let sampleRate: Double
    let samples: Int
    /// A texture's loop: [loopStart, loopEnd). Nil for an event.
    let loopStart: Int?
    let loopEnd: Int?
    /// The encoder's padding at the end, from the file's gapless tag.
    let mp3Padding: Int
    /// The lab's level correction, measured with its speaker adaptation on
    /// (for the phone speaker) and off (headphones, where nothing filters the bass).
    let gainDB: Double
    let gainDBHeadphones: Double

    var isEvent: Bool { kind == "event" }
    /// The file in the app; nil for a sound whose MP3 this version does not have.
    var url: URL? {
        guard LabMaskSoundLibrary.hasFile(id) else { return nil }
        return Bundle.main.url(forResource: id, withExtension: "mp3", subdirectory: LabMaskSoundLibrary.filesDirectory)
    }
    /// Its id among all of Tona's sounds: "lab." and the lab's id.
    var choiceID: String { LabMaskSoundLibrary.choicePrefix + id }
    /// The id a preview of this sound reports: its choice id.
    var previewID: String { choiceID }
    /// The name in the app's language: the Swedish name is the key in
    /// Localizable.xcstrings, and Swedish (or a missing key) shows it as it is.
    var localizedName: String { Bundle.main.localizedString(forKey: name, value: name, table: nil) }

    /// The bytes of samples its decoded loop (or gesture) holds at
    /// `outputRate`: the files are mono, so one array of floats. 0 when the
    /// rates are unusable. Lets a caller check a memory budget before decoding.
    func predictedBytes(outputRate: Double) -> Int {
        guard sampleRate.isFinite, sampleRate > 0, outputRate.isFinite, outputRate > 0, outputRate <= 192_000 else { return 0 }
        var frames = samples
        if !isEvent, let loopStart, let loopEnd, loopEnd > loopStart { frames = loopEnd - loopStart }
        let converted = (Double(max(0, frames)) * outputRate / sampleRate).rounded(.up)
        return Int(converted) * MemoryLayout<Float>.size
    }

    /// The RMS a requested level is applied to: the lab's band level after
    /// its correction, so every lab sound plays as loud as in the lab
    /// relative to the others. Linear, of the decoded file's samples.
    func levelRMS(room: Bool) -> Float {
        let gain = min(30, max(-30, room ? gainDB : gainDBHeadphones))
        return powf(10, Float(LabMaskSoundLibrary.targetDB - gain) / 20)
    }
}

/// Every sound from the sound lab, by the lab's groups. Separate from
/// `MaskSoundLibrary`'s 18 loops; a lab sound is named by its `choiceID`
/// ("lab." and its id), so its id never meets a masks.json id.
enum LabMaskSoundLibrary {
    /// The catalogue (lab.json) and CREDITS.txt, in the app's Soundscapes
    /// folder reference.
    static let directory = "Soundscapes/Lab"
    /// The 77 MP3s, in the app's SoundLab folder reference (Resources/SoundLab).
    static let filesDirectory = "SoundLab"
    /// Before a lab sound's id in its `choiceID` ("lab.158692").
    static let choicePrefix = "lab."
    /// The lab's level target for the band 300 Hz–8 kHz, dBFS.
    static let targetDB = -26.0
    /// Frames the MP3 decoder itself adds before the encoder's delay (LAME's 529).
    static let mp3DecoderDelay = 529

    /// One of the lab's groups (Regn, Vatten …), in the lab's order.
    struct SoundGroup: Decodable, Hashable, Identifiable, Sendable {
        let id: String
        /// Swedish, as the lab shows it; also its key in Localizable.xcstrings.
        let title: String
        /// The title in the app's language, looked up the same way as `LabMaskSound.localizedName`.
        var localizedTitle: String { Bundle.main.localizedString(forKey: title, value: title, table: nil) }
    }

    struct Manifest: Decodable, Sendable {
        let groups: [SoundGroup]
        let sounds: [LabMaskSound]
    }

    static func decode(_ data: Data) throws -> Manifest { try JSONDecoder().decode(Manifest.self, from: data) }

    private static let manifest: Manifest? = {
        guard let url = Bundle.main.url(forResource: "lab", withExtension: "json", subdirectory: directory),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? decode(data)
    }()

    /// The lab's groups in its order; empty if the catalogue is missing.
    static var groups: [SoundGroup] { manifest?.groups ?? [] }
    static var all: [LabMaskSound] { manifest?.sounds ?? [] }

    private static let byID: [String: LabMaskSound] =
        Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    /// The ids of the MP3s in the app: one look at the folder per launch, not
    /// a bundle lookup for every `url` read.
    private static let fileIDs: Set<String> = Set(
        (Bundle.main.urls(forResourcesWithExtension: "mp3", subdirectory: filesDirectory) ?? [])
            .map { $0.deletingPathExtension().lastPathComponent })

    /// The app has this sound's MP3.
    static func hasFile(_ id: String) -> Bool { fileIDs.contains(id) }
    /// The lab sounds this version can play, in the lab's order.
    static var available: [LabMaskSound] { all.filter { hasFile($0.id) } }

    static func sounds(in group: String) -> [LabMaskSound] { all.filter { $0.group == group } }
    static func sound(id: String?) -> LabMaskSound? {
        guard let id else { return nil }
        return byID[id]
    }
    /// The lab sound a choice id ("lab." and an id) names: only a known
    /// sound whose file is here. A masks.json id, an unknown id or a missing
    /// file is nil.
    static func sound(choiceID: String?) -> LabMaskSound? {
        guard let choiceID, choiceID.hasPrefix(choicePrefix) else { return nil }
        guard let found = byID[String(choiceID.dropFirst(choicePrefix.count))], hasFile(found.id) else { return nil }
        return found
    }
}
