import Foundation

/// One nature sound Tona can play under the noise band: a long recording
/// (`BackgroundSound`), one of the 18 six-second loops (`MaskSound`) or a
/// texture from the sound lab (`LabMaskSound`). Its id is the same as in
/// pitch_fit.json and in `SoundSettings.natureSoundID`.
struct NatureSound: Identifiable, Hashable {
    enum Source: Hashable {
        case background(BackgroundSound)
        case mask(MaskSound)
        case lab(LabMaskSound)
    }

    static let backgroundPrefix = "background."
    static let maskPrefix = "mask."
    /// "lab.": the lab sound's own `choiceID`.
    static let labPrefix = LabMaskSoundLibrary.choicePrefix
    /// The level the long recordings are prepared at, dBFS RMS; the loops
    /// and lab textures are played at this level plus the listener's.
    static let preparedLevelDBFS = -32.0

    /// "background.<rawValue>", "mask.<masks.json id>" or "lab.<lab id>".
    let id: String
    let source: Source

    init(source: Source) {
        self.source = source
        id = Self.id(for: source)
    }

    static func id(for source: Source) -> String {
        switch source {
        case .background(let sound): return backgroundPrefix + sound.rawValue
        case .mask(let sound): return maskPrefix + sound.id
        case .lab(let sound): return sound.choiceID
        }
    }

    /// The name in the app's language.
    var title: String {
        switch source {
        case .background(let sound): return sound.title
        case .mask(let sound): return sound.title
        case .lab(let sound): return sound.localizedName
        }
    }

    /// No birds, insects, voices, traffic, thunder or other sudden events:
    /// the only sounds Fokus and Det tjuter nu offer.
    var isSteady: Bool {
        switch source {
        case .background(let sound): return sound != .jungleRain && sound != .nightForest
        case .mask: return true
        case .lab(let sound): return !sound.isEvent && !sound.maybeTrigger && Self.steadyLabIDs.contains(sound.id)
        }
    }

    /// Somna's darker decode (a lower soft cutoff) exists only for the long
    /// recordings; the loops and lab textures play as they were prepared.
    var canBeDarker: Bool {
        if case .background = source { return true }
        return false
    }

    /// Only a lab texture decodes differently for the phone's speaker (the
    /// lab's speaker correction).
    var hasSpeakerCorrection: Bool {
        if case .lab = source { return true }
        return false
    }

    /// Decodes the sound for `outputRate`. Slow (up to 30 s of audio is
    /// decoded, resampled and filtered): never on the render thread, and
    /// preferably not on the main thread. `darker` softens a long recording
    /// further (Somna); `speaker` gives a lab texture the lab's speaker
    /// correction.
    func load(outputRate: Double, darker: Bool, speaker: Bool) throws -> RecordedMaskLoop {
        switch source {
        case .background(let sound):
            guard let url = sound.url else { throw RecordedMaskLoop.LoadError.unavailable }
            return try RecordedMaskLoop.load(url: url, outputRate: outputRate, softCutoff: darker ? 2_500.0 : 5_000.0,
                                              maxDuration: 30, shuffle: true)
        case .mask(let sound):
            guard let url = sound.url else { throw RecordedMaskLoop.LoadError.unavailable }
            return try RecordedMaskLoop.loadSeamless(url: url, outputRate: outputRate)
        case .lab(let sound):
            guard sound.url != nil else { throw RecordedMaskLoop.LoadError.unavailable }
            return try RecordedMaskLoop.loadLab(sound, outputRate: outputRate, room: speaker, randomStart: true)
        }
    }

    /// The linear gain that plays `loop` at the listener's level
    /// (`SoundSettings.natureLevelDB`, clamped to `natureLevelRange`).
    /// A long recording is already prepared at about −32 dBFS:
    /// 10^(levelDB/20). A loop or lab texture is played at −32 dBFS plus the
    /// level: 10^((−32 + levelDB)/20) / loop.rms. 0 when the loop has no level.
    func gain(levelDB: Double, loop: RecordedMaskLoop) -> Float {
        let range = SoundSettings.natureLevelRange
        let level = levelDB.isFinite ? min(range.upperBound, max(range.lowerBound, levelDB)) : SoundSettings().natureLevelDB
        switch source {
        case .background:
            return Float(pow(10, level / 20))
        case .mask, .lab:
            let rms = loop.rms
            guard rms.isFinite, rms > 0.000001 else { return 0 }
            return Float(pow(10, (Self.preparedLevelDBFS + level) / 20)) / rms
        }
    }

    /// The lab textures (lab.json 2026-10-17) judged steady from their name,
    /// description and source title. Left out, so not steady: thunder
    /// (158692 Regn genom fönster), uneven or crackling drops, pops and
    /// ticks (251233, 504930, 433690, 239639, 263996, 161083, 400900), gusts
    /// that howl (567356), distant highway traffic (451225), thumps and
    /// rattle (133099), voices and crowds (541117, 509950, 394678, 455732,
    /// 478414, 408514, 316781, 237999, 117618, 278903), birds and traffic
    /// (455820, 564436), insects (522299), irregular chimes, melodies and
    /// pauses (437337, 195355, 263885, 206065, 629136) and percussion
    /// (556932, 361891). A texture a later lab.json adds is not steady
    /// until it is judged here.
    private static let steadyLabIDs: Set<String> = [
        "501243", // Stilla regn
        "488032", // Fontän
        "231536", // Porlande bäck
        "474288", // Kluckande bäck
        "454340", // Litet vattenfall
        "827530", // Havsvågor
        "420557", // Rinnande å
        "515859", // Luftkonditionering
        "20350", // Takfläkt
        "483573", // Dovt brum
        "166014", // Ventilation
        "383344", // Hårfön
        "456092", // Flygplanskabin
        "470600", // Dusch
        "168651", // Badkar som fylls
        "338115", // Kylskåp
        "192353", // Diskmaskin
        "182011", // Tvättmaskin
        "98794", // Socker som hälls
        "329546", // Datorfläkt
        "443338", // Kassettbrus
        "363721", // Datorhall
        "460416", // Kristallskålar
        "382286", // Glasharpa
        "808032", // Svävande kör
        "435147", // Mörk klang
        "476851", // Regnstav
        "191454", // Prasslande löv
        "146436", // Torrt gräs i vind
    ]
}
