import Foundation
import Observation

/// The matching flow's steps and choices, apart from the screen and from the
/// sound: it talks to the sound only through `Actions`, so the tests run
/// without audio.
///
/// Steps: Hitta din ton (kind, frequency, ear, level) → the octave check
/// (not for Sus, and only when there is more than one octave to compare) →
/// the level → Ditt ljud (20 s). ONE matching session runs from the first
/// step to "Det här liknar mitt" or "Hoppa över": it starts once, every
/// change updates it, and it stops only when the flow moves to Ditt ljud,
/// leaves, or goes to the background. If iOS stops it (a call, headphones in
/// or out) or it cannot start, the listener can start it again (quiet again)
/// or carry on without it; "Det här liknar mitt" waits until the matching
/// sound has played the current choices since its last start (`heardSinceStart`).
///
/// Nothing here measures hearing: the level is Tona's own output in dBFS.
@MainActor @Observable final class MatchingFlowModel {
    enum Step: Int, CaseIterable, Identifiable {
        case find, octave, level, yourSound
        var id: Int { rawValue }
    }

    /// What the local matching counts record (`MatchingStats`).
    enum Outcome: Equatable {
        case started, completed, skipped
    }

    /// The flow's only ways out to sound, storage and counts.
    struct Actions {
        /// `SoundSession.startMatching()`.
        var startSound: @MainActor () throws -> Void
        /// `SoundSession.updateMatching(_:)`.
        var updateSound: @MainActor (ToneSignal) -> Void
        /// `SoundSession.stopMatching()`.
        var stopSound: @MainActor () -> Void
        /// Ditt ljud for `MatchingFlowModel.previewSeconds`.
        var preview: @MainActor (TinnitusProfile) throws -> Void
        /// Stops Ditt ljud if it still plays.
        var stopPreview: @MainActor () -> Void
        /// `ProfileStore.add(_:)`.
        var save: @MainActor (TinnitusProfile) -> Void
        /// `MatchingStats.record`.
        var count: @MainActor (Outcome) -> Void
        var now: @MainActor () -> Date = { Date() }
    }

    /// How long Ditt ljud plays after matching, s.
    static let previewSeconds: TimeInterval = 20
    /// Slider moves reach the sound at most this often, s (about 30 per second).
    static let updateInterval: TimeInterval = 1.0 / 30

    // MARK: State the screen reads

    private(set) var step: Step = .find
    private(set) var kind: ToneKind = .tone
    /// The chosen frequency for Ton and Brus, on the 1/24-octave grid. Sus
    /// keeps it, unused, for when the listener goes back to Ton or Brus.
    private(set) var frequencyHz: Double = MatchingScale.snapped(TinnitusProfile.standardFrequencyHz)
    private(set) var ear: Ear = .both
    /// Always starts quiet, also when matching again after a loud profile.
    private(set) var levelDBFS: Double = SoundSafety.matchingStartDBFS
    /// The octave check's choices, ascending: one octave under, the chosen
    /// frequency, one octave over (only those inside the range).
    private(set) var octaveChoices: [Double] = []
    /// The octave choice that plays, and is kept on Nästa.
    private(set) var octavePick: Double? = nil
    /// The flow has started its matching session (once).
    private(set) var started = false
    /// The matching sound is running as far as the flow knows.
    private(set) var soundRunning = false
    /// Why the matching sound does not run; nil when it runs or was paused for the background.
    private(set) var soundMessage: String? = nil
    /// The matching sound has played since it last started, with the choices
    /// as they are now: "Det här liknar mitt" needs it (never a profile nobody
    /// heard). A change made while the sound is stopped clears it.
    private(set) var heardSinceStart = false
    /// The profile Ditt ljud plays: the saved one, or the standard one after Hoppa över.
    private(set) var previewProfile: TinnitusProfile? = nil
    private(set) var previewStartedAt: Date? = nil
    /// Why Ditt ljud could not play.
    private(set) var previewMessage: String? = nil
    /// The profile "Det här liknar mitt" saved.
    private(set) var savedProfile: TinnitusProfile? = nil

    // MARK: Private

    private let actions: Actions
    @ObservationIgnored private var lastSent: ToneSignal? = nil
    @ObservationIgnored private var lastSentAt: Date? = nil
    @ObservationIgnored private var pendingSend: Task<Void, Never>? = nil
    @ObservationIgnored private var previewPlaying = false

    /// `profile`: the latest real match, so Matcha om starts from its kind,
    /// frequency and ear (never from its level). A standard profile is ignored.
    init(startingFrom profile: TinnitusProfile? = nil, actions: Actions) {
        self.actions = actions
        if let profile, !profile.isStandard {
            kind = profile.kind
            frequencyHz = MatchingScale.snapped(profile.frequencyHz)
            ear = profile.ear
        }
    }

    // MARK: Derived

    /// Steps Hitta din ton to the level, where the matching sound plays.
    var isMatching: Bool { step != .yourSound }
    /// The frequency slider: Ton and Brus. Sus is broadband from 4 kHz up.
    var showsFrequency: Bool { kind != .hiss }
    /// Above 12 kHz: headphones and hearing vary there, try Sus.
    var showsHighNote: Bool { kind != .hiss && MatchingScale.showsHighNote(frequencyHz) }
    var canStepDown: Bool { MatchingScale.step(frequencyHz, by: -1) < frequencyHz }
    var canStepUp: Bool { MatchingScale.step(frequencyHz, by: 1) > frequencyHz }
    var canGoBack: Bool { step == .octave || step == .level }
    /// Ditt ljud plays the standard sound: matching was skipped.
    var didSkip: Bool { previewProfile?.isStandard ?? false }
    /// The octave check applies: not for Sus, and only with something to compare.
    var usesOctaveCheck: Bool { kind != .hiss && MatchingScale.octaveChoices(around: frequencyHz).count > 1 }

    /// What the generator plays: Sus at its lower edge (broadband from 4 kHz
    /// up), the octave choice while the octave check runs, else the chosen frequency.
    var soundFrequencyHz: Double {
        if kind == .hiss { return ToneGenerator.hissLowerEdgeHz }
        if step == .octave, let octavePick { return octavePick }
        return frequencyHz
    }

    var signal: ToneSignal {
        ToneSignal(kind: kind, frequencyHz: soundFrequencyHz, levelDBFS: levelDBFS, ear: ear)
    }

    // MARK: The matching session

    /// The flow is on screen: counts the start and starts the one matching
    /// session, at the quiet start level. Later calls do nothing.
    func begin() {
        guard !started, isMatching else { return }
        started = true
        actions.count(.started)
        startSound()
    }

    /// After the sound stopped (iOS, the background) or could not start:
    /// starts it again, quiet again.
    func restartSound() {
        guard started, isMatching, !soundRunning else { return }
        levelDBFS = SoundSafety.matchingStartDBFS
        startSound()
    }

    /// The session left matching by itself (a call, headphones in or out).
    func soundEnded(message: String?) {
        guard isMatching, soundRunning else { return }
        cancelPendingSend()
        soundRunning = false
        forgetUnheardChoice()
        soundMessage = message ?? String(localized: "Ljudet stoppades. Starta det igen när du vill.")
    }

    /// The app went to the background: the matching sound stops (the
    /// listener starts it again on return). Ditt ljud plays on.
    func enterBackground() {
        guard isMatching, soundRunning else { return }
        stopMatchingSound()
        forgetUnheardChoice()
        soundMessage = nil
    }

    /// The flow leaves the screen: whatever it plays stops.
    func leave() {
        if isMatching {
            if started { stopMatchingSound() }
        } else {
            stopPreview()
        }
    }

    // MARK: Choices

    /// A new kind of sound starts quiet again: the same level can sound much
    /// louder as another kind (Sus spreads over 4–16 kHz).
    func setKind(_ value: ToneKind) {
        guard step == .find, value != kind else { return }
        kind = value
        levelDBFS = SoundSafety.matchingStartDBFS
        send()
    }

    /// The high note's "Prova Sus".
    func tryHiss() {
        setKind(.hiss)
    }

    func setEar(_ value: Ear) {
        guard step == .find, value != ear else { return }
        ear = value
        send()
    }

    /// The slider, 0...1 on a log scale; snapped to the 1/24-octave grid.
    func setFrequencyPosition(_ position: Double) {
        guard step == .find, showsFrequency else { return }
        let value = MatchingScale.hz(atPosition: position)
        guard value != frequencyHz else { return }
        frequencyHz = value
        send(throttled: true)
    }

    /// The minus and plus buttons: 1/24 octave per step.
    func stepFrequency(by steps: Int) {
        guard step == .find, showsFrequency else { return }
        let value = MatchingScale.step(frequencyHz, by: steps)
        guard value != frequencyHz else { return }
        frequencyHz = value
        send()
    }

    /// The level slider, held inside `SoundSafety.matchingLevelRange`.
    func setLevel(_ value: Double) {
        guard isMatching else { return }
        let level = SoundSafety.clampedMatching(value)
        guard level != levelDBFS else { return }
        levelDBFS = level
        send(throttled: true)
    }

    /// One of the octave check's choices: it plays and is kept on Nästa.
    func pickOctave(_ hz: Double) {
        guard step == .octave, octaveChoices.contains(hz), hz != octavePick else { return }
        octavePick = hz
        send()
    }

    // MARK: Steps

    /// Nästa: Hitta din ton → the octave check (or straight to the level),
    /// the octave check → the level with the picked frequency.
    func next() {
        switch step {
        case .find:
            if usesOctaveCheck {
                openOctaveCheck()
            } else {
                step = .level
            }
            send()
        case .octave:
            if let octavePick { frequencyHz = octavePick }
            octavePick = nil
            step = .level
            send()
        case .level, .yourSound:
            break
        }
    }

    /// Tillbaka, without stopping the sound.
    func back() {
        switch step {
        case .octave:
            octavePick = nil
            step = .find
            send()
        case .level:
            if usesOctaveCheck {
                openOctaveCheck()
            } else {
                step = .find
            }
            send()
        case .find, .yourSound:
            break
        }
    }

    /// "Det här liknar mitt": saves exactly one profile with the chosen
    /// sound and level, counts it, and plays Ditt ljud. Only after the
    /// matching sound has played (`heardSinceStart`).
    func confirm() {
        guard step == .level, heardSinceStart else { return }
        let profile = TinnitusProfile(kind: kind, frequencyHz: soundFrequencyHz, ear: ear,
                                      levelDBFS: SoundSafety.clampedMatching(levelDBFS), date: actions.now())
        actions.save(profile)
        savedProfile = profile
        actions.count(.completed)
        playYourSound(profile)
    }

    /// "Hoppa över": saves nothing, counts it, and plays the broad standard sound.
    func skip() {
        guard isMatching else { return }
        actions.count(.skipped)
        playYourSound(TinnitusProfile.standard(date: actions.now()))
    }

    /// "Fortsätt" after Ditt ljud (or "Stäng" during it, in Matcha om): the
    /// preview stops. The saved profile is kept.
    func finish() {
        stopPreview()
    }

    /// "Avbryt" (from Mer, only while matching, before "Det här liknar
    /// mitt"): stops the matching sound and saves nothing.
    func cancel() {
        leave()
    }

    // MARK: Private

    private func openOctaveCheck() {
        // Snapped: ×2 and ÷2 in floating point can land one ulp off the grid.
        let choices = MatchingScale.octaveChoices(around: frequencyHz).map { MatchingScale.snapped($0) }
        let current = frequencyHz
        octaveChoices = choices
        octavePick = choices.min { abs(log2($0 / current)) < abs(log2($1 / current)) }
        step = .octave
    }

    private func startSound() {
        cancelPendingSend()
        lastSent = nil
        lastSentAt = nil
        heardSinceStart = false
        do {
            try actions.startSound()
            soundRunning = true
            soundMessage = nil
            send()
        } catch {
            soundRunning = false
            soundMessage = SoundSessionError(error).errorDescription
        }
    }

    private func stopMatchingSound() {
        cancelPendingSend()
        soundRunning = false
        actions.stopSound()
    }

    private func playYourSound(_ profile: TinnitusProfile) {
        // The step changes first, so the matching session's stop is not taken for a failure.
        step = .yourSound
        stopMatchingSound()
        previewProfile = profile
        do {
            try actions.preview(profile)
            previewPlaying = true
            previewStartedAt = actions.now()
            previewMessage = nil
        } catch {
            previewPlaying = false
            previewStartedAt = nil
            previewMessage = SoundSessionError(error).errorDescription
        }
    }

    private func stopPreview() {
        guard previewPlaying else { return }
        previewPlaying = false
        actions.stopPreview()
    }

    /// The current signal to the session: at once, or (slider moves) at most
    /// every `updateInterval`, the last move always arriving.
    private func send(throttled: Bool = false) {
        guard soundRunning, isMatching else {
            forgetUnheardChoice()
            return
        }
        let now = actions.now()
        if throttled, let lastSentAt {
            let wait = Self.updateInterval - now.timeIntervalSince(lastSentAt)
            if wait > 0 {
                scheduleSend(after: wait)
                return
            }
        }
        cancelPendingSend()
        let next = signal
        guard next != lastSent else { return }
        lastSent = next
        lastSentAt = now
        actions.updateSound(next)
        heardSinceStart = true
    }

    private func scheduleSend(after wait: TimeInterval) {
        guard pendingSend == nil else { return }
        pendingSend = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            self.pendingSend = nil
            self.send()
        }
    }

    private func cancelPendingSend() {
        pendingSend?.cancel()
        pendingSend = nil
    }

    /// While the matching sound is stopped: a choice that differs from the
    /// last one played (a change since the stop, or a slider move the stop
    /// cancelled) was never heard, so it cannot be saved until the sound
    /// starts again. An unchanged choice stays saveable.
    private func forgetUnheardChoice() {
        guard isMatching, !soundRunning, signal != lastSent else { return }
        heardSinceStart = false
    }

    // MARK: Texts

    /// "250 Hz", "4 kHz", "4,12 kHz", "12,3 kHz" in the listener's number style.
    nonisolated static func frequencyText(_ hz: Double) -> String {
        let value = hz.isFinite ? hz : TinnitusProfile.standardFrequencyHz
        if value < 1_000 {
            return String(localized: "\(Int(value.rounded())) Hz")
        }
        if value < 10_000 {
            return String(localized: "\((value / 1_000).formatted(.number.precision(.fractionLength(0 ... 2)))) kHz")
        }
        return String(localized: "\((value / 1_000).formatted(.number.precision(.fractionLength(0 ... 1)))) kHz")
    }
}
