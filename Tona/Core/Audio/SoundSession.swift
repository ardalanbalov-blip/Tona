import AVFoundation
import Foundation
import Observation
import UIKit

/// The only way to sound in Tona: screens, widgets and Siri all start, change
/// and stop it here. It owns the engine (`TonaAudioEngine`), the mixer
/// (`SoundRenderer`), Följ rummet's meter and the decoded nature loops.
///
/// A tap never waits for a decode: the nature loop comes from `LoopCache`, or
/// the noise band starts alone and the loop crossfades in when it is decoded.
/// Switching mode while the sound plays crossfades without restarting the
/// engine. Calls, Siri and alarms pause the sound and resume it when iOS says
/// so; headphones taken out pause it for up to `HeadphoneReturn.window`. The
/// microphone only ever feeds the room level meter, and only with headphones,
/// in the foreground start, with permission and with Följ rummet on.
@MainActor @Observable final class SoundSession {
    enum Status: Equatable {
        case stopped
        case playing(SoundMode)
        case matching
        case previewing
        case interrupted(SoundMode)
    }

    // MARK: - State the screens read

    private(set) var status: Status = .stopped {
        didSet {
            guard status != oldValue else { return }
            trackSleepSession()
            onChange?()
        }
    }

    /// Playing, or paused by a call or by headphones taken out.
    var isPlaying: Bool {
        switch status {
        case .playing, .interrupted: return true
        case .stopped, .matching, .previewing: return false
        }
    }

    var mode: SoundMode? {
        switch status {
        case .playing(let mode), .interrupted(let mode): return mode
        case .stopped, .matching, .previewing: return nil
        }
    }

    private(set) var timer: SleepTimer? = nil {
        didSet {
            // stop() and finish() clear `playback` before the timer, so the
            // end stays for the Somna session that ends right after.
            if playback != nil { sleepTimerEnd = timer?.end }
            if timer != oldValue { onChange?() }
        }
    }
    /// The room level meter runs and moves the sound.
    private(set) var followRoomActive = false
    /// The applied Följ rummet offset in dB (headroom-limited).
    private(set) var roomOffsetDB: Double = 0
    private(set) var outputIsSpeaker = false
    /// Naturlig rymd plays (headphones only).
    private(set) var spatialActive = false
    /// A localized problem for the listener; nil when all is well.
    private(set) var message: String? = nil
    /// Paused (`.interrupted`) and nothing will resume it: iOS did not let it
    /// resume after a call, the resume failed, or the app came back to the
    /// foreground with no end from iOS (`becameActive`). A tap starts the mode again
    /// (`TonaCommands.toggle`). False during a call and during the wait for
    /// headphones, which resume by themselves.
    private(set) var awaitsListener = false

    /// Set by the paywall: play, the previews and matching throw `.locked`
    /// while true, and setting it stops whatever sounds, matching included
    /// (Matcha om can be open when the subscription ends).
    var locked = false {
        didSet {
            guard locked, !oldValue else { return }
            if status != .stopped { stop() }
        }
    }

    var settings: SoundSettings = SoundSettings.load() {
        didSet {
            settings.save()
            applySettings(changedFrom: oldValue)
        }
    }

    var speaker: SpeakerSettings = SpeakerSettings.load() {
        didSet {
            speaker.save()
            // The speaker was just disallowed while it plays.
            if !speaker.enabled, outputIsSpeaker, status != .stopped { stop() }
        }
    }

    /// The master volume (`settings.volumeDB`), ramped live.
    var volumeDB: Double {
        get { settings.volumeDB }
        set {
            var value = settings
            value.volumeDB = newValue
            settings = value
        }
    }

    /// After every change of `status` or `timer` (widgets, Live Activity).
    @ObservationIgnored var onChange: (() -> Void)?
    /// A Somna session of at least ten minutes ended (the diary's nights with sound).
    @ObservationIgnored var onSleepSessionEnded: ((_ start: Date, _ duration: TimeInterval) -> Void)?
    /// A Somna session that is still on has lasted `sleepSessionMinimum`, and
    /// again every `sleepSessionMinimum` after that, with its length so far.
    /// The diary saves the night then, so it still counts when iOS ends the
    /// app, it crashes or the battery runs out before the end is seen.
    @ObservationIgnored var onSleepSessionProgress: ((_ start: Date, _ duration: TimeInterval) -> Void)?

    /// Följ rummet's meter: `roomDB` for the screens.
    let meter: AmbientLevelMeter

    /// The nature sound that plays, or is about to.
    var currentNatureSound: NatureSound? { playback?.nature }

    // MARK: - Timing

    static let startFadeMs: Double = 250
    static let stopFadeMs: Double = 600
    static let stopDelayMs = 650
    static let restartFadeMs: Double = 300
    /// A fresh start over a graph that may still be heard (matching, a
    /// restart or a stop fading out) fades it out this fast first, ms...
    static let cutFadeMs: Double = 20
    /// ...and waits at most this long for the render thread to finish it, s.
    static let cutWaitSeconds = 0.08
    static let crossfadeSeconds = 1.5
    /// Somna sessions shorter than this are not reported.
    static let sleepSessionMinimum: TimeInterval = 600
    /// The previews (Ditt ljud after matching, a nature sound on Ljud) play
    /// at full level and fade out over only their last seconds.
    static let previewFadeSeconds: TimeInterval = 3

    // MARK: - Private state

    private struct Playback {
        enum Kind: Equatable { case mode, preview, naturePreview, matching }
        var kind: Kind
        /// The mode whose settings apply (`.yourSound` for the previews and matching).
        var mode: SoundMode
        var profile: TinnitusProfile?
        var nature: NatureSound?
    }

    /// What the running engine plays.
    private struct Graph {
        var metering: Bool
        var matching: Bool
        var meterActive = false
        /// Naturlig rymd was asked for (`wantsSpatial` on the actual output).
        var spatial = false
        /// A restart is on its way: the next change starts afresh.
        var stale = false
        var band: NoiseBand?
        var natureKey: LoopCache.Key?
        var natureLoop: RecordedMaskLoop?
    }

    private var playback: Playback? = nil
    @ObservationIgnored private var graph: Graph?
    @ObservationIgnored private var wantedNatureKey: LoopCache.Key?
    /// Bumped by every start, stop and restart; a late task with an older value does nothing.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var stopTask: Task<Void, Never>?
    @ObservationIgnored private var restartTask: Task<Void, Never>?
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var waitTimer: Timer?
    @ObservationIgnored private var waitDeadline: Date?
    @ObservationIgnored private var interruptedOutputs: Set<String> = []
    @ObservationIgnored private var interruptedOnSpeaker = false
    @ObservationIgnored private var restartGuard = HeadphoneReturn.RestartGuard()
    @ObservationIgnored private var sleepStart: Date?
    /// The end of the playing mode's timer (nil without one), kept after a
    /// stop: a Somna session is measured up to it at the latest, also when a
    /// suspended app (paused after a call) sees the end hours late.
    @ObservationIgnored private var sleepTimerEnd: Date?
    /// Every `sleepSessionMinimum` while Somna is on (`onSleepSessionProgress`).
    @ObservationIgnored private var sleepMarkTimer: Timer?
    /// The next matching signal is the first since `startMatching`.
    @ObservationIgnored private var matchingFresh = false
    /// `UIApplication.didBecomeActiveNotification` (`becameActive`).
    @ObservationIgnored private var activeObserver: NSObjectProtocol?
    private let engine: TonaAudioEngine
    private let renderer: SoundRenderer
    private let loops: LoopCache
    private let hold = HeadphoneReturnHold()

    init() {
        let engine = TonaAudioEngine()
        self.engine = engine
        renderer = SoundRenderer()
        loops = LoopCache()
        meter = AmbientLevelMeter(tap: engine.levelTap)
        engine.onStop = { [weak self] reason in
            self?.engineStopped(reason)
        }
        engine.onInterruption = { [weak self] began, shouldResume in
            if began {
                self?.interruptionBegan()
            } else {
                self?.interruptionEnded(shouldResume: shouldResume)
            }
        }
        meter.onOffset = { [weak self] offset in
            self?.applyRoomOffset(offset)
        }
        meter.onLost = { [weak self] in
            self?.meterLost()
        }
        activeObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.becameActive()
            }
        }
        preloadModes()
    }

    // MARK: - Public API

    /// Plays `mode`; while sound plays, the new mode crossfades in.
    func play(_ mode: SoundMode, profile: TinnitusProfile, duration: SleepDuration? = nil) throws {
        guard !locked else { throw SoundSessionError.locked }
        let nature = SoundSessionRules.natureSound(for: mode, chosenID: settings.natureSoundID)
        let length = duration ?? mode.defaultDuration
        try begin(Playback(kind: .mode, mode: mode, profile: profile, nature: nature),
                  timerSeconds: length?.seconds, status: .playing(mode))
    }

    /// Fades out over 0.6 s; then the engine stops and the session is released.
    /// A stop by the listener also dismisses the last problem message.
    func stop() {
        guard stopTask == nil else { return }
        message = nil
        awaitsListener = false
        guard engine.isRunning, graph != nil else {
            if status != .stopped || waitDeadline != nil || playback != nil { finish(deactivate: true) }
            return
        }
        cancelPendingWork()
        stopTicker()
        meter.stop(keepOffset: false)
        followRoomActive = false
        roomOffsetDB = 0
        wantedNatureKey = nil
        playback = nil
        timer = nil
        renderer.fadeOut(ms: Self.stopFadeMs)
        status = .stopped
        let token = generation
        stopTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Self.stopDelayMs))
            guard let self, self.generation == token else { return }
            self.stopTask = nil
            self.engine.stop(deactivateSession: true)
            self.graph = nil
        }
    }

    /// A new end from now; nil plays until stopped. Only while a mode plays.
    func setTimer(_ duration: SleepDuration?) {
        guard isPlaying, let current = mode else { return }
        timer = Self.makeTimer(duration?.seconds, mode: current)
        startTicker()
    }

    /// Moves the end later (Det tjuter nu: "Förläng").
    func extendTimer(minutes: Int) {
        guard isPlaying, minutes > 0, let current = timer else { return }
        timer = current.extended(by: TimeInterval(minutes) * 60)
        pushTimerGain()
    }

    /// The listener has just allowed the microphone (Ljud): when the sound
    /// that plays now would start with Följ rummet's meter, the graph
    /// restarts briefly with it, as a start in the foreground would.
    /// Nothing otherwise.
    func microphoneAccessChanged() {
        guard let current = playback, current.kind != .matching, let live = graph, engine.isRunning,
              !live.stale, stopTask == nil, needsRestart(for: current, on: live) else { return }
        restartGraph(fadeOutMs: Self.restartFadeMs)
    }

    /// The engine without the microphone and without layers: silent until
    /// `updateMatching`. Matching starts quiet: the first signal plays no
    /// louder than `SoundSafety.matchingStartDBFS`, so start the level slider
    /// there and keep one matching session through the octave check. Locked
    /// (the paywall is up) it throws `.locked`; the first run is never locked.
    func startMatching() throws {
        guard !locked else { throw SoundSessionError.locked }
        guard status != .matching else { return }
        try begin(Playback(kind: .matching, mode: .yourSound, profile: nil, nature: nil),
                  timerSeconds: nil, status: .matching)
        matchingFresh = true
    }

    /// The matching tone; its level is held inside `SoundSafety.matchingLevelRange`,
    /// and the first one after `startMatching` at or under `SoundSafety.matchingStartDBFS`.
    func updateMatching(_ signal: ToneSignal) {
        guard status == .matching, graph != nil else { return }
        let range = SoundSafety.matchingLevelRange
        var tone = signal
        tone.levelDBFS = tone.levelDBFS.isFinite
            ? min(range.upperBound, max(range.lowerBound, tone.levelDBFS)) : range.lowerBound
        if matchingFresh {
            // The sound starts quiet; the listener raises it.
            tone.levelDBFS = min(tone.levelDBFS, SoundSafety.matchingStartDBFS)
            matchingFresh = false
        }
        renderer.setTone(tone)
    }

    /// Fades the matching sound out. When iOS has already stopped it, the
    /// listener leaving matching dismisses the message about that.
    func stopMatching() {
        guard status == .matching else {
            if status == .stopped { message = nil }
            return
        }
        stop()
    }

    /// "Ditt ljud" for `seconds` (the last `previewFadeSeconds` fade out), status `.previewing`.
    func preview(profile: TinnitusProfile, seconds: TimeInterval) throws {
        guard !locked else { throw SoundSessionError.locked }
        let nature = SoundSessionRules.natureSound(for: .yourSound, chosenID: settings.natureSoundID)
        try begin(Playback(kind: .preview, mode: .yourSound, profile: profile, nature: nature),
                  timerSeconds: Self.previewSeconds(seconds), status: .previewing)
    }

    /// The nature sound alone for `seconds`, only while nothing else plays.
    func previewNature(_ sound: NatureSound, seconds: TimeInterval) throws {
        guard !locked else { throw SoundSessionError.locked }
        let previewingNature = status == .previewing && playback?.kind == .naturePreview
        guard status == .stopped || previewingNature else { return }
        try begin(Playback(kind: .naturePreview, mode: .yourSound, profile: nil, nature: sound),
                  timerSeconds: Self.previewSeconds(seconds), status: .previewing)
    }

    // MARK: - Starting

    /// Starts `next`: a crossfade when the running graph can play it, else a
    /// fresh start (throws; a graph that may still be heard fades out over
    /// `cutFadeMs` first) or, when only the microphone or Naturlig rymd must
    /// change, a short restart.
    private func begin(_ next: Playback, timerSeconds: TimeInterval?, status newStatus: Status) throws {
        let wasStopping = stopTask != nil
        let canSwitch = next.kind != .matching && isLiveGraph
        cancelPendingWork()
        message = nil
        awaitsListener = false
        playback = next
        // A mode fades as the mode does; a preview only over its last seconds.
        timer = next.kind == .mode
            ? Self.makeTimer(timerSeconds, mode: next.mode)
            : Self.makePreviewTimer(timerSeconds)
        if canSwitch, let current = graph {
            if needsRestart(for: next, on: current) {
                status = newStatus
                startTicker()
                restartGraph(fadeOutMs: Self.restartFadeMs)
                return
            }
            // The volume may have changed while a stop was fading out
            // (settings are not applied without a playback).
            renderer.setVolumeDB(settings.sanitized.volumeDB)
            switchLayers(to: next)
            if wasStopping { renderer.fadeIn(ms: Self.startFadeMs) }
            updateMeter(for: next)
            status = newStatus
            startTicker()
            return
        }
        silenceRunningGraph()
        if engine.isRunning || graph != nil { engine.stop(deactivateSession: false) }
        graph = nil
        meter.stop(keepOffset: false)
        followRoomActive = false
        roomOffsetDB = 0
        do {
            try startGraph(fadeInMs: Self.startFadeMs, keepRoomOffset: false)
        } catch {
            let failure = SoundSessionError(error)
            TonaLog.audio.error("sound start failed: \(String(describing: error), privacy: .public)")
            finish(deactivate: true)
            message = failure.errorDescription
            throw failure
        }
        status = newStatus
        startTicker()
    }

    /// Prepares the renderer for `playback` and starts the engine. The nature
    /// loop is set when it is decoded; otherwise the band starts alone.
    private func startGraph(fadeInMs: Double, keepRoomOffset: Bool) throws {
        guard let playback else { return }
        let values = settings.sanitized
        let metering = wantsMeter(playback)
        let predictedSpeaker = !TonaAudioEngine.hasHeadphones()
        renderer.prepare(sampleRate: SoundSafety.sampleRate)
        var next = Graph(metering: metering, matching: playback.kind == .matching)
        if playback.kind == .matching {
            // Matching measures against full scale: the master volume stays out of it.
            renderer.setVolumeDB(0)
            renderer.setTone(nil)
        } else {
            renderer.setVolumeDB(values.volumeDB)
            if let profile = playback.profile {
                let band = makeBand(mode: playback.mode, profile: profile)
                renderer.setNoiseBand(band)
                next.band = band
            }
        }
        renderer.setTimerGain(Float(timer?.gain(at: Date()) ?? 1))
        graph = next
        // The offset this graph starts at, before the nature loop (a cached
        // loop applies the offset as it attaches), and always to the renderer.
        if !keepRoomOffset { roomOffsetDB = 0 }
        requestNature(playback.nature, mode: playback.mode, speaker: predictedSpeaker,
                      crossfadeSeconds: Self.startFadeMs / 1000)
        applyRoomOffset(roomOffsetDB)
        let spatial = wantsSpatial(playback, onSpeaker: predictedSpeaker)
        let started: TonaAudioEngine.Started
        do {
            started = try engine.start(renderer, options: TonaAudioEngine.Options(
                metering: metering, speakerAllowed: speaker.enabled, spatial: spatial ? .natural : .original))
        } catch {
            graph = nil
            wantedNatureKey = nil
            throw error
        }
        graph?.meterActive = started.meterActive
        graph?.spatial = wantsSpatial(playback, onSpeaker: started.outputIsSpeaker)
        outputIsSpeaker = started.outputIsSpeaker
        spatialActive = started.spatialActive
        renderer.fadeIn(ms: fadeInMs)
        if started.outputIsSpeaker != predictedSpeaker {
            requestNature(playback.nature, mode: playback.mode, speaker: started.outputIsSpeaker,
                          crossfadeSeconds: Self.crossfadeSeconds)
        }
        if metering, started.meterActive {
            meter.start(rangeDB: values.followRoomRangeDB, initialOffsetDB: keepRoomOffset ? roomOffsetDB : 0)
            followRoomActive = true
        } else {
            followRoomActive = false
        }
    }

    /// Fades out, then rebuilds the graph for `playback` (Följ rummet or
    /// Naturlig rymd changed, or the microphone must start or stop).
    private func restartGraph(fadeOutMs: Double) {
        guard engine.isRunning, graph != nil, playback != nil else { return }
        restartTask?.cancel()
        generation += 1
        let token = generation
        graph?.stale = true
        meter.stop(keepOffset: true)
        followRoomActive = false
        renderer.fadeOut(ms: fadeOutMs)
        restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(fadeOutMs) + 50))
            guard let self, self.generation == token, let current = self.playback else { return }
            self.restartTask = nil
            self.engine.stop(deactivateSession: false)
            self.graph = nil
            do {
                try self.startGraph(fadeInMs: Self.startFadeMs, keepRoomOffset: self.follows(current))
            } catch {
                self.fail(error)
            }
        }
    }

    /// Band and nature for `next` on the running graph, crossfading.
    private func switchLayers(to next: Playback) {
        let band = next.profile.map { makeBand(mode: next.mode, profile: $0) }
        renderer.setNoiseBand(band)
        graph?.band = band
        requestNature(next.nature, mode: next.mode, speaker: outputIsSpeaker, crossfadeSeconds: Self.crossfadeSeconds)
    }

    /// Följ rummet after a crossfade: the meter keeps running, starts again
    /// on the graph's microphone, or the offset goes back to 0.
    private func updateMeter(for next: Playback) {
        guard let current = graph else { return }
        let follow = follows(next)
        if follow, current.metering, current.meterActive {
            if !meter.isRunning {
                meter.start(rangeDB: settings.sanitized.followRoomRangeDB, initialOffsetDB: roomOffsetDB)
            }
            followRoomActive = meter.isRunning
            applyRoomOffset(meter.offsetDB)
        } else if follow {
            // No microphone in this graph: the sound stays at the last level.
            followRoomActive = false
            applyRoomOffset(roomOffsetDB)
        } else {
            meter.stop(keepOffset: false)
            followRoomActive = false
            applyRoomOffset(0)
        }
    }

    // MARK: - Nature loops

    /// Sets the loop for `sound` at once when it is decoded, otherwise when the
    /// decode finishes (unless the session moved on meanwhile).
    private func requestNature(_ sound: NatureSound?, mode: SoundMode, speaker: Bool, crossfadeSeconds: Double) {
        guard graph != nil else { return }
        guard let sound else {
            wantedNatureKey = nil
            if graph?.natureKey != nil {
                renderer.setNature(nil, gain: 0, crossfadeSeconds: crossfadeSeconds)
                graph?.natureKey = nil
                graph?.natureLoop = nil
            }
            return
        }
        let key = LoopCache.key(for: sound, darker: mode.darker, speaker: speaker)
        wantedNatureKey = key
        if graph?.natureKey == key, let loop = graph?.natureLoop {
            renderer.setNatureGain(sound.gain(levelDB: settings.sanitized.natureLevelDB, loop: loop))
            return
        }
        if let loop = loops.cached(key) {
            attachNature(sound, key: key, loop: loop, crossfadeSeconds: crossfadeSeconds)
            return
        }
        let token = generation
        Task { @MainActor [weak self] in
            guard let self else { return }
            let loop = await self.loops.loop(for: sound, darker: key.darker, speaker: key.speaker)
            guard self.generation == token, self.wantedNatureKey == key, self.graph != nil else { return }
            guard let loop else {
                self.natureUnavailable()
                return
            }
            self.attachNature(sound, key: key, loop: loop, crossfadeSeconds: Self.crossfadeSeconds)
        }
    }

    private func attachNature(_ sound: NatureSound, key: LoopCache.Key, loop: RecordedMaskLoop,
                              crossfadeSeconds: Double) {
        renderer.setNature(loop, gain: sound.gain(levelDB: settings.sanitized.natureLevelDB, loop: loop),
                           crossfadeSeconds: crossfadeSeconds)
        graph?.natureKey = key
        graph?.natureLoop = loop
        applyRoomOffset(meter.isRunning ? meter.offsetDB : roomOffsetDB)
    }

    private func natureUnavailable() {
        wantedNatureKey = nil
        if playback?.kind == .naturePreview { stop() }
        message = SoundSessionError.soundUnavailable.errorDescription
    }

    /// Decodes, ahead of any tap, the loop every mode plays for the
    /// listener's choice (at most four, `LoopCache.capacity` five), so a tap
    /// never waits for a decode.
    private func preloadModes() {
        let onSpeaker = !TonaAudioEngine.hasHeadphones()
        var seen = Set<LoopCache.Key>()
        for mode in SoundMode.allCases {
            let sound = SoundSessionRules.natureSound(for: mode, chosenID: settings.natureSoundID)
            let key = LoopCache.key(for: sound, darker: mode.darker, speaker: onSpeaker)
            if seen.insert(key).inserted { loops.preload(sound, darker: key.darker, speaker: key.speaker) }
        }
    }

    // MARK: - Följ rummet

    private func follows(_ playback: Playback) -> Bool {
        (playback.kind == .mode || playback.kind == .preview) && settings.followsRoom(in: playback.mode)
    }

    /// Headphones only (not a line out, which may feed speakers in the room).
    private func wantsMeter(_ playback: Playback) -> Bool {
        SoundSessionRules.meters(followsRoom: follows(playback),
                                 microphoneAllowed: TonaAudioEngine.microphoneAllowed,
                                 headphones: TonaAudioEngine.hasMeterSafeOutput(),
                                 foreground: UIApplication.shared.applicationState == .active)
    }

    private func wantsSpatial(_ playback: Playback, onSpeaker: Bool) -> Bool {
        SoundSessionRules.spatial(setting: settings.sanitized.spatial, onSpeaker: onSpeaker,
                                  matching: playback.kind == .matching, ear: playback.profile?.ear ?? .both)
    }

    /// Naturlig rymd must come or go, or the microphone must stop (Följ
    /// rummet is off) or can start now.
    private func needsRestart(for next: Playback, on current: Graph) -> Bool {
        if wantsSpatial(next, onSpeaker: outputIsSpeaker) != current.spatial { return true }
        if current.metering { return !follows(next) }
        return wantsMeter(next)
    }

    /// Applies `offset`, limited so no layer goes above `SoundSafety.layerCeilingDBFS`.
    /// The meter is held under the same headroom, so it climbs from what is
    /// applied and a noisier room lowers the sound at once.
    private func applyRoomOffset(_ offset: Double) {
        let headroom = headroomDB()
        meter.maxOffsetDB = headroom
        let value = SoundSessionRules.clampedRoomOffset(offset, headroomDB: headroom)
        if roomOffsetDB != value { roomOffsetDB = value }
        if graph != nil { renderer.setRoomOffsetDB(value) }
    }

    private func headroomDB() -> Double {
        var levels: [Double] = []
        if let band = graph?.band { levels.append(band.levelDBFS) }
        if graph?.natureKey != nil || wantedNatureKey != nil {
            levels.append(SoundSessionRules.natureLevelDBFS(levelDB: settings.sanitized.natureLevelDB))
        }
        return SoundSessionRules.headroomDB(layerLevelsDBFS: levels)
    }

    private func meterLost() {
        followRoomActive = false
        TonaLog.audio.info("room level meter lost the microphone; the sound keeps its last level")
    }

    // MARK: - Settings

    private func applySettings(changedFrom old: SoundSettings) {
        let new = settings.sanitized
        let before = old.sanitized
        guard new != before else { return }
        let soundChanged = new.natureSoundID != before.natureSoundID
        guard let current = playback, let live = graph, engine.isRunning, !live.stale, stopTask == nil,
              current.kind != .matching else {
            if soundChanged { preloadModes() }
            return
        }
        if soundChanged, current.kind != .naturePreview {
            // Before a restart too: it plays the new choice.
            playback?.nature = SoundSessionRules.natureSound(for: current.mode, chosenID: new.natureSoundID)
        }
        let followChanged = new.followsRoom(in: current.mode) != before.followsRoom(in: current.mode)
        if followChanged || new.spatial != before.spatial, needsRestart(for: current, on: live) {
            restartGraph(fadeOutMs: Self.restartFadeMs)
            if soundChanged { preloadModes() }
            return
        }
        if new.volumeDB != before.volumeDB { renderer.setVolumeDB(new.volumeDB) }
        if new.bandOffsetDB != before.bandOffsetDB || new.bandWidthOctaves != before.bandWidthOctaves,
           let profile = current.profile {
            let band = makeBand(mode: current.mode, profile: profile)
            renderer.setNoiseBand(band)
            graph?.band = band
        }
        if soundChanged, current.kind != .naturePreview {
            requestNature(playback?.nature, mode: current.mode, speaker: outputIsSpeaker,
                          crossfadeSeconds: Self.crossfadeSeconds)
        } else if new.natureLevelDB != before.natureLevelDB, let sound = current.nature, let loop = live.natureLoop {
            renderer.setNatureGain(sound.gain(levelDB: new.natureLevelDB, loop: loop))
        }
        if soundChanged { preloadModes() }
        if new.followRoomRangeDB != before.followRoomRangeDB { meter.setRange(new.followRoomRangeDB) }
        if follows(current) {
            // A smaller range takes effect at once, also without the meter.
            let range = new.followRoomRangeDB
            let offset = meter.isRunning ? meter.offsetDB : roomOffsetDB
            applyRoomOffset(min(range, max(-range, offset)))
        } else {
            meter.stop(keepOffset: false)
            followRoomActive = false
            applyRoomOffset(0)
        }
    }

    private func makeBand(mode: SoundMode, profile: TinnitusProfile) -> NoiseBand {
        let values = settings.sanitized
        return NoiseBand.from(profile,
                              offsetDB: SoundSessionRules.bandOffsetDB(settingsOffsetDB: values.bandOffsetDB, mode: mode),
                              widthOctaves: values.bandWidthOctaves)
    }

    // MARK: - Timer

    /// A timer that fades as `mode` does (`SoundMode.timerFadeSeconds`).
    private static func makeTimer(_ seconds: TimeInterval?, mode: SoundMode) -> SleepTimer? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        return SleepTimer(start: Date(), duration: seconds, fadeSeconds: mode.timerFadeSeconds)
    }

    /// A preview's timer: full level until the last `previewFadeSeconds`.
    private static func makePreviewTimer(_ seconds: TimeInterval?) -> SleepTimer? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        return SleepTimer(start: Date(), duration: seconds, fadeSeconds: previewFadeSeconds)
    }

    private static func previewSeconds(_ seconds: TimeInterval) -> TimeInterval {
        seconds.isFinite && seconds > 0 ? seconds : 20
    }

    /// A one-second main-run-loop tick while a timer runs: pushes its gain and
    /// stops at its end (also while interrupted).
    private func startTicker() {
        stopTicker()
        pushTimerGain()
        guard timer != nil else { return }
        let next = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        RunLoop.main.add(next, forMode: .common)
        ticker = next
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick() {
        guard let timer else {
            stopTicker()
            return
        }
        let now = Date()
        if timer.isFinished(at: now) {
            stop()
            return
        }
        pushTimerGain(at: now)
    }

    private func pushTimerGain(at date: Date = Date()) {
        guard graph != nil else { return }
        renderer.setTimerGain(Float(timer?.gain(at: date) ?? 1))
    }

    // MARK: - Calls, Siri, alarms

    /// The engine has torn its graph down and kept the session active.
    private func interruptionBegan() {
        graph = nil
        wantedNatureKey = nil
        switch status {
        case .playing(let mode):
            let route = AVAudioSession.sharedInstance().currentRoute
            interruptedOutputs = Set(route.outputs.map(\.uid))
            interruptedOnSpeaker = outputIsSpeaker
            cancelPendingWork()
            meter.stop(keepOffset: true)
            followRoomActive = false
            status = .interrupted(mode)
        case .matching:
            finish(deactivate: true)
            message = Self.stoppedText
        case .previewing:
            finish(deactivate: true)
        case .stopped, .interrupted:
            break
        }
    }

    /// Resumes when iOS says so and the outputs are the same; otherwise the
    /// sound stays paused until the listener plays or stops.
    private func interruptionEnded(shouldResume: Bool) {
        guard case .interrupted = status, waitDeadline == nil, graph == nil else { return }
        let route = AVAudioSession.sharedInstance().currentRoute
        guard shouldResume, canResume(on: route) else {
            engine.stop(deactivateSession: true)
            message = Self.pausedText
            awaitsListener = true
            return
        }
        resumeAfterInterruption(attempt: 0)
    }

    /// Back in the foreground and still paused by a call or other audio,
    /// with nothing on its way to resume it: iOS does not always send an
    /// interruption's end. The mode then waits for the listener as after an
    /// end without resume, so its button starts it again. A late end that
    /// lets it resume still does.
    private func becameActive() {
        guard case .interrupted = status, !awaitsListener, waitDeadline == nil, graph == nil,
              restartTask == nil else { return }
        message = Self.pausedText
        awaitsListener = true
    }

    private func canResume(on route: AVAudioSessionRouteDescription) -> Bool {
        if interruptedOnSpeaker { return OutputSafety.hasSafeOutput(route, speaker: speaker.enabled) }
        return OutputSafety.hasSafeOutput(route, speaker: false) &&
            HeadphoneReturn.sameHeadphones(interruptedOutputs, Set(route.outputs.map(\.uid)))
    }

    /// The same mode again, the timer continues; up to three tries.
    private func resumeAfterInterruption(attempt: Int) {
        guard case .interrupted(let mode) = status, let current = playback else { return }
        do {
            try startGraph(fadeInMs: HeadphoneReturn.fadeInMs, keepRoomOffset: follows(current))
            status = .playing(mode)
            message = nil
            awaitsListener = false
        } catch {
            TonaLog.audio.error("resume after interruption failed, try \(attempt + 1): \(String(describing: error), privacy: .public)")
            guard let delay = InterruptionResume.retryDelay(after: attempt) else {
                engine.stop(deactivateSession: true)
                message = SoundSessionError(error).errorDescription
                awaitsListener = true
                return
            }
            let token = generation
            restartTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard let self, self.generation == token else { return }
                self.restartTask = nil
                self.resumeAfterInterruption(attempt: attempt + 1)
            }
        }
    }

    // MARK: - Engine stops and headphones

    /// The engine stopped by itself and has torn its graph down.
    private func engineStopped(_ reason: BackgroundLifecycleMonitor.StopReason) {
        if reason == .interruption {
            interruptionBegan()
            return
        }
        graph = nil
        wantedNatureKey = nil
        restartTask?.cancel()
        restartTask = nil
        meter.stop(keepOffset: true)
        followRoomActive = false
        switch status {
        case .playing(let mode):
            generation += 1
            TonaLog.audio.info("engine stopped by itself: \(reason.rawValue, privacy: .public)")
            if reason == .routeChange {
                routeChanged(mode)
            } else {
                // This runs inside the monitor's handler: a start from here would
                // leave its engine check thinking the engine is stopped, so the
                // restart waits for the next turn of the main actor.
                let token = generation
                restartTask = Task { @MainActor [weak self] in
                    guard let self, self.generation == token else { return }
                    self.restartTask = nil
                    self.autoRestart(mode)
                }
            }
        case .matching:
            finish(deactivate: true)
            message = Self.stoppedText
        case .previewing:
            finish(deactivate: true)
        case .stopped, .interrupted:
            break
        }
    }

    /// Pauses, lets the route settle, then continues on headphones, waits for
    /// headphones that were taken out, or continues on the speaker it played on.
    private func routeChanged(_ mode: SoundMode) {
        let wasSpeaker = outputIsSpeaker
        status = .interrupted(mode)
        let token = generation
        restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(HeadphoneReturn.settleSeconds))
            guard let self, self.generation == token else { return }
            self.restartTask = nil
            self.routeSettled(mode, wasSpeaker: wasSpeaker)
        }
    }

    private func routeSettled(_ mode: SoundMode, wasSpeaker: Bool) {
        guard status == .interrupted(mode) else { return }
        if TonaAudioEngine.hasHeadphones() {
            autoRestart(mode)
        } else if !wasSpeaker {
            beginHeadphoneWait(mode)
        } else if speaker.enabled {
            autoRestart(mode)
        } else {
            finish(deactivate: true)
            message = Self.stoppedText
        }
    }

    /// One restart; restarts that keep failing within seconds stop instead.
    private func autoRestart(_ mode: SoundMode) {
        guard restartGuard.allowsWait() else {
            finish(deactivate: true)
            message = Self.repeatedStopsText
            return
        }
        restartGuard.restarted()
        restart(mode)
    }

    private func restart(_ mode: SoundMode) {
        guard let current = playback else {
            finish(deactivate: true)
            return
        }
        do {
            try startGraph(fadeInMs: HeadphoneReturn.fadeInMs, keepRoomOffset: follows(current))
            status = .playing(mode)
            message = nil
            awaitsListener = false
        } catch {
            let failure = SoundSessionError(error)
            TonaLog.audio.error("automatic restart failed: \(String(describing: error), privacy: .public)")
            finish(deactivate: true)
            message = failure.errorDescription
        }
    }

    /// Headphones taken out: silence keeps the app running, and any headphones
    /// back within `HeadphoneReturn.window` continue the sound. Never the speaker.
    private func beginHeadphoneWait(_ mode: SoundMode) {
        guard restartGuard.allowsWait() else {
            finish(deactivate: true)
            message = Self.repeatedStopsText
            return
        }
        endHeadphoneWait()
        waitDeadline = Date().addingTimeInterval(HeadphoneReturn.window)
        hold.begin()
        status = .interrupted(mode)
        message = Self.headphonesWaitText
        let next = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkHeadphones()
            }
        }
        RunLoop.main.add(next, forMode: .common)
        waitTimer = next
    }

    private func checkHeadphones() {
        guard let deadline = waitDeadline, case .interrupted(let mode) = status else {
            endHeadphoneWait()
            return
        }
        if TonaAudioEngine.hasHeadphones() {
            endHeadphoneWait()
            restartGuard.restarted()
            HeadphoneReturn.confirm()
            restart(mode)
        } else if Date() >= deadline {
            finish(deactivate: true)
            message = Self.headphonesGoneText
        } else {
            hold.keepAlive()
        }
    }

    private func endHeadphoneWait() {
        waitTimer?.invalidate()
        waitTimer = nil
        waitDeadline = nil
        hold.end()
    }

    // MARK: - Ending

    private var isLiveGraph: Bool {
        guard let graph, engine.isRunning else { return false }
        return !graph.matching && !graph.stale
    }

    /// Before a fresh start stops the engine: a graph that may still be heard
    /// (matching, a restart or a stop fading out) fades out over `cutFadeMs`,
    /// and main waits at most `cutWaitSeconds` until the render thread has
    /// rendered the fade, so the engine stops in silence, never in a cut. Main
    /// only polls `isFadedOut` (a short lock), as the engine waits between
    /// its start tries.
    private func silenceRunningGraph() {
        guard engine.isRunning, graph != nil else { return }
        renderer.fadeOut(ms: Self.cutFadeMs)
        let deadline = Date().addingTimeInterval(Self.cutWaitSeconds)
        while !renderer.isFadedOut, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    /// Cancels every late task: a pending stop, restart, retry, nature decode
    /// result and the wait for headphones.
    private func cancelPendingWork() {
        generation += 1
        stopTask?.cancel()
        stopTask = nil
        restartTask?.cancel()
        restartTask = nil
        endHeadphoneWait()
    }

    /// Stops at once (the engine is not playing, or a start failed).
    private func finish(deactivate: Bool) {
        cancelPendingWork()
        stopTicker()
        meter.stop(keepOffset: false)
        engine.stop(deactivateSession: deactivate)
        graph = nil
        wantedNatureKey = nil
        playback = nil
        timer = nil
        followRoomActive = false
        roomOffsetDB = 0
        awaitsListener = false
        status = .stopped
    }

    private func fail(_ error: Error) {
        let failure = SoundSessionError(error)
        TonaLog.audio.error("sound restart failed: \(String(describing: error), privacy: .public)")
        finish(deactivate: true)
        message = failure.errorDescription
    }

    private func trackSleepSession() {
        if status == .playing(.sleep) || status == .interrupted(.sleep) {
            if sleepStart == nil {
                let start = Date()
                sleepStart = start
                startSleepMark(start)
            }
            return
        }
        stopSleepMark()
        guard let start = sleepStart else { return }
        sleepStart = nil
        // Never past Somna's own end (`sleepTimerEnd`): a session the ticker
        // could not stop while the app was suspended ended at its timer.
        let end = min(Date(), sleepTimerEnd ?? .distantFuture)
        let duration = end.timeIntervalSince(start)
        if duration >= Self.sleepSessionMinimum { onSleepSessionEnded?(start, duration) }
    }

    /// Reports the Somna session every `sleepSessionMinimum` while it is on
    /// (`onSleepSessionProgress`). The main run loop runs in the background
    /// while the sound keeps the app running; a suspended app (paused after a
    /// call) reports when it runs again.
    private func startSleepMark(_ start: Date) {
        stopSleepMark()
        let next = Timer(timeInterval: Self.sleepSessionMinimum, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sleepMarkFired(start)
            }
        }
        RunLoop.main.add(next, forMode: .common)
        sleepMarkTimer = next
    }

    private func sleepMarkFired(_ start: Date) {
        guard sleepStart == start else {
            stopSleepMark()
            return
        }
        let now = Date()
        // Somna's timer has ended (the app was suspended past it): the ticker
        // ends the session and saves its length up to that end.
        if let end = sleepTimerEnd, end <= now { return }
        // A timer never fires early: the session has run at least the minimum.
        let duration = max(Self.sleepSessionMinimum, now.timeIntervalSince(start))
        onSleepSessionProgress?(start, duration)
    }

    private func stopSleepMark() {
        sleepMarkTimer?.invalidate()
        sleepMarkTimer = nil
    }

    // MARK: - Texts

    private static var stoppedText: String {
        String(localized: "Ljudet stoppades. Starta det igen när du vill.")
    }

    private static var pausedText: String {
        String(localized: "Ljudet pausades av ett samtal eller ett annat ljud. Starta det igen när du vill.")
    }

    private static var repeatedStopsText: String {
        String(localized: "Ljudet stoppades flera gånger i rad. Kontrollera hörlurarna och starta igen.")
    }

    private static var headphonesWaitText: String {
        String(localized: "Hörlurarna kopplades bort. Ljudet fortsätter om de kommer tillbaka inom två minuter.")
    }

    private static var headphonesGoneText: String {
        String(localized: "Hörlurarna kom inte tillbaka. Starta ljudet igen när de är anslutna.")
    }
}

/// The session's pure decisions, tested without audio hardware.
enum SoundSessionRules {
    /// The level nature sounds are prepared at, dBFS RMS (`NatureSound.gain`).
    static let naturePreparedDBFS = NatureSound.preparedLevelDBFS
    /// What the renderer accepts for Följ rummet.
    static let roomOffsetRange: ClosedRange<Double> = SoundRenderer.roomOffsetRangeDB

    /// The chosen sound when it exists and the mode offers it (Fokus and Det
    /// tjuter nu: steady sounds only; Somna: the long recordings, which it
    /// makes darker); otherwise the mode's default sound.
    static func natureSound(for mode: SoundMode, chosenID: String?) -> NatureSound {
        NatureSoundLibrary.sound(id: chosenID, for: mode)
    }

    /// Naturlig rymd plays only on headphones, not while matching, and only
    /// for a sound in both ears: the spatial stage renders the whole stereo
    /// source, so a band panned to one ear would reach both.
    static func spatial(setting: Bool, onSpeaker: Bool, matching: Bool, ear: Ear) -> Bool {
        setting && !onSpeaker && !matching && ear == .both
    }

    /// Styrka plus the mode's own offset, inside `SoundSettings.bandOffsetRange`.
    static func bandOffsetDB(settingsOffsetDB: Double, mode: SoundMode) -> Double {
        let range = SoundSettings.bandOffsetRange
        let value = settingsOffsetDB + mode.bandOffsetDB
        guard value.isFinite else { return min(range.upperBound, max(range.lowerBound, SoundSettings().bandOffsetDB)) }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    /// The nature layer's level in dBFS for its trim `levelDB`.
    static func natureLevelDBFS(levelDB: Double) -> Double {
        naturePreparedDBFS + levelDB
    }

    /// How far Följ rummet may raise the sound before the loudest layer
    /// reaches `SoundSafety.layerCeilingDBFS`.
    static func headroomDB(layerLevelsDBFS: [Double]) -> Double {
        let loudest = layerLevelsDBFS.filter { $0.isFinite }.max() ?? -100
        return SoundSafety.layerCeilingDBFS - loudest
    }

    /// The offset limited by the headroom and by what the renderer accepts.
    static func clampedRoomOffset(_ offsetDB: Double, headroomDB: Double) -> Double {
        guard offsetDB.isFinite else { return 0 }
        let limited = headroomDB.isFinite ? min(offsetDB, headroomDB) : min(offsetDB, 0)
        return min(roomOffsetRange.upperBound, max(roomOffsetRange.lowerBound, limited))
    }

    /// The microphone starts only for Följ rummet, with permission, with
    /// headphones (on the speaker it would hear Tona) and in the foreground.
    static func meters(followsRoom: Bool, microphoneAllowed: Bool, headphones: Bool, foreground: Bool) -> Bool {
        followsRoom && microphoneAllowed && headphones && foreground
    }
}
