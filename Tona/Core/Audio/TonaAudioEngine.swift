// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/MaskV5/MaskV5Controller.swift @ 2c4107c7
import AVFoundation
import Foundation
import os.log

/// Owns Tona's AVAudioEngine: the audio session, the graph (one source node
/// that `SoundRenderer` feeds, optionally through `ListeningSpatialOutput`),
/// the microphone sink that feeds `RoomLevelTap`, and the
/// `BackgroundLifecycleMonitor`. `SoundSession` is its only caller.
///
/// Order of a start (as Misoki's MaskV5Controller): session in its final
/// category and active; output check; mixer muted; main mixer to output with
/// the output's own format; source node and its output stage; sink connected
/// before `start()` (that is what opens the input); `prepare()`; `start()`
/// (three tries); monitor bound; mixer unmuted. The microphone input is only
/// touched when the room meter runs; microphone samples go to the tap alone.
@MainActor
final class TonaAudioEngine {
    struct Options: Equatable {
        /// Run the room meter (Följ rummet). Needs microphone permission and
        /// headphones; otherwise the sound plays without it.
        var metering: Bool
        /// The phone's built-in speaker is a safe output.
        var speakerAllowed: Bool
        /// Naturlig rymd is used only on headphones.
        var spatial: ListeningSpatialMode
    }

    struct Started: Equatable {
        /// The microphone feeds `levelTap`.
        var meterActive: Bool
        /// The sound plays through the phone's speaker, not headphones.
        var outputIsSpeaker: Bool
        /// Naturlig rymd is in the graph.
        var spatialActive: Bool
    }

    init() {
        // Set once: interruption-ended events reach the owner after the graph
        // was torn down at interruption-began (the monitor keeps its observers).
        monitor.interruptionHandler = { [weak self] began, shouldResume, _ in
            self?.interrupted(began: began, shouldResume: shouldResume)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(mediaServicesWereReset(_:)),
                                               name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
    }

    /// The room meter's tap. It lives as long as the engine; each metering
    /// start prepares it again for the input's rate.
    let levelTap = RoomLevelTap()
    private(set) var isRunning = false
    /// The engine stopped by itself (route change, the engine stopped, media
    /// services reset). The graph is already torn down; the session is left
    /// as it is.
    var onStop: ((BackgroundLifecycleMonitor.StopReason) -> Void)?
    /// began: the graph is torn down and the session kept active; ended:
    /// whether iOS says the sound may resume.
    var onInterruption: ((_ began: Bool, _ shouldResume: Bool) -> Void)?

    /// Replaced after a media services reset, and when a start without the
    /// meter follows one that touched the microphone input.
    private var audioEngine = AVAudioEngine()
    /// Set by a media services reset; cleared when the engine is replaced.
    private var engineNeedsReplacement = false
    /// The current engine's input node was touched (input-and-output mode).
    private var inputTouched = false
    private let monitor = BackgroundLifecycleMonitor()
    private let spatialOutput = ListeningSpatialOutput()
    private var sourceNode: AVAudioSourceNode?
    private var sinkNode: AVAudioSinkNode?
    private var stage = TonaAudioError.Stage.audioSession
    private let logger = TonaLog.audio

    /// The meter could not run on this start: the start is made again
    /// without it. Never leaves this class.
    private struct MeterUnavailable: Error {
        let reason: String
    }

    /// The current route has a headphone output.
    nonisolated static func hasHeadphones() -> Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { OutputSafety.headphonePorts.contains($0.portType) }
    }

    /// Outputs the microphone does not hear: headphones (wired, USB,
    /// Bluetooth). Not line out, which may feed speakers in the room, and
    /// never the phone's speaker: there the meter would measure Tona itself.
    nonisolated static var meterSafePorts: [AVAudioSession.Port] {
        [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .usbAudio]
    }

    /// Every output is one the microphone does not hear (`meterSafePorts`).
    nonisolated static func isMeterSafe(_ outputs: [AVAudioSession.Port]) -> Bool {
        !outputs.isEmpty && outputs.allSatisfy { Self.meterSafePorts.contains($0) }
    }

    /// Följ rummet may measure the room on the current route.
    nonisolated static func hasMeterSafeOutput() -> Bool {
        isMeterSafe(AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType))
    }

    nonisolated static var microphoneAllowed: Bool {
        AVAudioApplication.shared.recordPermission == .granted
    }

    // MARK: - Start and stop

    /// Starts the sound. The room meter runs only with `options.metering`,
    /// microphone permission and headphones; when iOS will not open the input
    /// the sound starts without it (`Started.meterActive` false). Throws
    /// `TonaAudioError`; the graph is torn down on a throw and the session is
    /// left active (call `stop(deactivateSession: true)` to release it).
    /// Does not prepare `renderer`: its owner does that before the start.
    func start(_ renderer: SoundRenderer, options: Options) throws -> Started {
        if isRunning { tearDown() }
        replaceEngineIfReset()
        do {
            do {
                return try startConfigured(renderer, options: options,
                                           metering: options.metering && Self.microphoneAllowed)
            } catch let unavailable as MeterUnavailable {
                logger.warning("room meter unavailable, starting without it: \(unavailable.reason, privacy: .public)")
                tearDown()
                return try startConfigured(renderer, options: options, metering: false)
            }
        } catch {
            tearDown()
            let failure = TonaAudioError.classify(error, stage: stage)
            logger.error("start failed: \(failure.technicalDescription, privacy: .public)")
            throw failure
        }
    }

    /// Tears the graph down. With `deactivateSession` the session is released
    /// so other apps' audio can resume; a session kept active keeps iOS
    /// running the app (an interruption that may resume).
    func stop(deactivateSession: Bool) {
        tearDown()
        if deactivateSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // MARK: - The start sequence

    private func startConfigured(_ renderer: SoundRenderer, options: Options, metering requested: Bool) throws -> Started {
        let session = AVAudioSession.sharedInstance()
        var metering = requested

        stage = .audioSession
        do {
            try configureSession(session, metering: metering, speakerAllowed: options.speakerAllowed)
        } catch let error where metering {
            // iOS may refuse a recording session (a start in the background): play without the meter.
            throw MeterUnavailable(reason: "session: " + TonaAudioError.systemCode(error))
        }
        guard OutputSafety.hasSafeOutput(session.currentRoute, speaker: options.speakerAllowed) else {
            throw TonaAudioError.noSafeOutput
        }
        var outputIsSpeaker = !OutputSafety.hasSafeOutput(session.currentRoute, speaker: false)
        if metering && (outputIsSpeaker || !Self.isMeterSafe(session.currentRoute.outputs.map(\.portType))) {
            // Följ rummet runs only with headphones: on the speaker (or a line
            // out to speakers in the room) the microphone would measure Tona's
            // own sound. The session becomes playback before the graph is
            // built and the monitor bound.
            metering = false
            try configureSession(session, metering: false, speakerAllowed: options.speakerAllowed)
            guard OutputSafety.hasSafeOutput(session.currentRoute, speaker: options.speakerAllowed) else {
                throw TonaAudioError.noSafeOutput
            }
            outputIsSpeaker = !OutputSafety.hasSafeOutput(session.currentRoute, speaker: false)
        }
        if !metering && inputTouched {
            // An engine whose input was opened stays in input-and-output mode.
            audioEngine = AVAudioEngine()
            inputTouched = false
        }

        stage = .audioGraph
        let engine = audioEngine
        engine.mainMixerNode.outputVolume = 0
        let output = engine.outputNode
        let outputFormat = output.inputFormat(forBus: 0)
        guard outputFormat.sampleRate > 0, outputFormat.channelCount > 0 else {
            throw TonaAudioError.audioGraph("output has no valid format")
        }
        if let failure = TonaSafePerform({ engine.connect(engine.mainMixerNode, to: output, format: outputFormat) }) {
            throw TonaAudioError.audioGraph("mixer to output: " + failure)
        }

        guard let sourceFormat = AVAudioFormat(standardFormatWithSampleRate: SoundSafety.sampleRate, channels: 2) else {
            throw TonaAudioError.audioGraph("no stereo source format")
        }
        let source = SoundRenderer.makeSourceNode(renderer, format: sourceFormat)
        if let failure = TonaSafePerform({ engine.attach(source) }) {
            throw TonaAudioError.audioGraph("source attach: " + failure)
        }
        sourceNode = source
        var spatialActive = false
        if options.spatial == .natural && !outputIsSpeaker {
            if let failure = spatialOutput.connect(source, format: sourceFormat, to: engine, mode: .natural) {
                // The sound plays as it is; `spatialActive` tells the owner.
                logger.warning("natural space unavailable, playing the original stage: \(failure, privacy: .public)")
            } else {
                spatialActive = true
            }
        }
        if !spatialActive {
            if let failure = TonaSafePerform({ engine.connect(source, to: engine.mainMixerNode, format: sourceFormat) }) {
                throw TonaAudioError.audioGraph("source to mixer: " + failure)
            }
        }

        var meterActive = false
        if metering {
            try installSink(on: engine)
            meterActive = true
        }

        if let failure = TonaSafePerform({ engine.prepare() }) {
            if metering { throw MeterUnavailable(reason: "prepare: " + failure) }
            throw TonaAudioError.audioGraph("prepare: " + failure)
        }

        stage = .engineStart
        var lastFailure: Error?
        for attempt in 1...3 {
            var startError: Error?
            let exception = TonaSafePerform {
                do { try engine.start() } catch { startError = error }
            }
            if exception == nil && startError == nil {
                lastFailure = nil
                break
            }
            if let exception {
                logger.warning("engine start \(attempt) raised: \(exception, privacy: .public)")
                lastFailure = TonaAudioError.engineStart(code: "exception")
            } else if let startError {
                logger.warning("engine start \(attempt) failed: \(TonaAudioError.systemCode(startError), privacy: .public)")
                lastFailure = startError
            }
            if attempt < 3 { Thread.sleep(forTimeInterval: 0.05) }
        }
        if let lastFailure {
            // iOS may refuse the input (a start in the background): play without it.
            if metering { throw MeterUnavailable(reason: "engine start: " + TonaAudioError.classify(lastFailure, stage: .engineStart).technicalDescription) }
            throw lastFailure
        }

        // The output can change while the engine starts, before the monitor watches it.
        let route = session.currentRoute
        guard OutputSafety.hasSafeOutput(route, speaker: options.speakerAllowed) else {
            throw TonaAudioError.noSafeOutput
        }
        guard outputIsSpeaker == !OutputSafety.hasSafeOutput(route, speaker: false) else {
            throw TonaAudioError.audioGraph("output changed during start")
        }

        // The session is in its final category: the monitor's route signature
        // includes the inputs, so it is bound only now.
        monitor.allowsSpeaker = options.speakerAllowed
        monitor.bind(audioEngine: engine)
        monitor.stopHandler = { [weak self] in
            self?.monitorRequestedStop()
        }
        // A new I/O format stops AVAudioEngine by itself; the monitor's poll
        // would see it up to a second later, and not at all while suspended.
        NotificationCenter.default.addObserver(self, selector: #selector(engineConfigurationChanged(_:)),
                                               name: .AVAudioEngineConfigurationChange, object: engine)
        engine.mainMixerNode.outputVolume = 1
        isRunning = true
        let outputType = route.outputs.map(\.portType.rawValue).joined(separator: "+")
        logger.info("engine running: output \(outputType, privacy: .public), meter \(meterActive), spatial \(spatialActive)")
        return Started(meterActive: meterActive, outputIsSpeaker: outputIsSpeaker, spatialActive: spatialActive)
    }

    /// With the meter: `.playAndRecord`, `.measurement`, the microphone's
    /// options plus `.mixWithOthers` (and `.defaultToSpeaker` when the speaker
    /// is allowed; without it a speakerless route would be the earpiece).
    /// Without: `.playback`, `.default`, `.mixWithOthers`. The microphone is
    /// chosen after activation (an external one unless declined; never HFP).
    private func configureSession(_ session: AVAudioSession, metering: Bool, speakerAllowed: Bool) throws {
        if metering {
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: Self.meteringOptions(for: .phoneMicA2DP, speakerAllowed: speakerAllowed))
        } else {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        }
        try? session.setPreferredSampleRate(SoundSafety.sampleRate)
        try? session.setPreferredIOBufferDuration(0.01)
        try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
        try session.setActive(true)
        guard metering else { return }
        let choice = AutomaticMicrophone.choose(available: session.availableInputs ?? [],
                                                declined: AutomaticMicrophone.declined())
        let options = Self.meteringOptions(for: choice.mode, speakerAllowed: speakerAllowed)
        if options != Self.meteringOptions(for: .phoneMicA2DP, speakerAllowed: speakerAllowed) {
            try session.setCategory(.playAndRecord, mode: .measurement, options: options)
        }
        if let input = choice.input {
            try? session.setPreferredInput(input)
        }
    }

    private static func meteringOptions(for mode: MicMode, speakerAllowed: Bool) -> AVAudioSession.CategoryOptions {
        var options = MicSessionPolicy.categoryOptions(for: mode)
        options.insert(.mixWithOthers)
        if speakerAllowed { options.insert(.defaultToSpeaker) }
        return options
    }

    /// The microphone into `levelTap`, connected before the engine starts.
    /// An input format the tap cannot read ends the metering attempt; the
    /// start is then made again without the meter.
    private func installSink(on engine: AVAudioEngine) throws {
        inputTouched = true
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw MeterUnavailable(reason: "input \(Int(inputFormat.sampleRate)) Hz, \(Int(inputFormat.channelCount)) channels")
        }
        guard inputFormat.commonFormat == .pcmFormatFloat32, !inputFormat.isInterleaved else {
            throw MeterUnavailable(reason: "input is not float32 non-interleaved")
        }
        levelTap.prepare(sampleRate: inputFormat.sampleRate)
        let sink = RoomLevelTap.makeSinkNode(levelTap)
        if let failure = TonaSafePerform({ engine.attach(sink) }) {
            throw MeterUnavailable(reason: "sink attach: " + failure)
        }
        if let failure = TonaSafePerform({ engine.connect(input, to: sink, format: inputFormat) }) {
            _ = TonaSafePerform { engine.detach(sink) }
            throw MeterUnavailable(reason: "sink connect: " + failure)
        }
        sinkNode = sink
    }

    // MARK: - Teardown

    /// Monitor unbound, engine stopped, sink, source and spatial stage
    /// detached, engine reset. The session is left as it is. Safe to call
    /// when nothing runs.
    private func tearDown() {
        monitor.unbind()
        NotificationCenter.default.removeObserver(self, name: .AVAudioEngineConfigurationChange, object: nil)
        let engine = audioEngine
        _ = TonaSafePerform { engine.stop() }
        if let sink = sinkNode {
            _ = TonaSafePerform {
                engine.disconnectNodeInput(sink)
                engine.detach(sink)
            }
            sinkNode = nil
        }
        if let source = sourceNode {
            _ = TonaSafePerform {
                if engine.attachedNodes.contains(source) { engine.detach(source) }
            }
            sourceNode = nil
        }
        spatialOutput.detach(from: engine)
        _ = TonaSafePerform { engine.reset() }
        isRunning = false
    }

    // MARK: - Events

    /// The monitor's safe stop: a route change, the engine stopped by itself,
    /// or a media services reset.
    private func monitorRequestedStop() {
        guard isRunning else { return }
        let reason = monitor.lastStopReason
        logger.info("engine stopped by itself: \(reason.rawValue, privacy: .public)")
        tearDown()
        if reason == .mediaServicesReset {
            engineNeedsReplacement = true
            replaceEngineIfReset()
        }
        onStop?(reason)
    }

    private func interrupted(began: Bool, shouldResume: Bool) {
        if began {
            // The session stays active, so iOS keeps the app running for a resume.
            tearDown()
            onInterruption?(true, false)
        } else {
            onInterruption?(false, shouldResume)
        }
    }

    /// The engine's input or output format changed (a new sample rate or
    /// channel count with the same outputs): AVAudioEngine has stopped and
    /// uninitialised itself. The graph is torn down at once and the owner
    /// rebuilds it for the new format, as after a route change. A notice from
    /// an engine that is no longer ours, or that still runs, is ignored.
    @objc nonisolated private func engineConfigurationChanged(_ note: Notification) {
        let source = (note.object as? AVAudioEngine).map { ObjectIdentifier($0) }
        Task { @MainActor [weak self] in
            guard let self, self.isRunning, source == ObjectIdentifier(self.audioEngine),
                  !self.audioEngine.isRunning else { return }
            self.logger.info("engine configuration changed: rebuilding the graph")
            self.tearDown()
            self.onStop?(.routeChange)
        }
    }

    /// Apple: after a reset, dispose of the audio objects and create new ones.
    @objc nonisolated private func mediaServicesWereReset(_ note: Notification) {
        Task { @MainActor [weak self] in self?.handleMediaServicesReset() }
    }

    private func handleMediaServicesReset() {
        engineNeedsReplacement = true
        let wasRunning = isRunning
        if wasRunning { tearDown() }
        replaceEngineIfReset()
        if wasRunning { onStop?(.mediaServicesReset) }
    }

    /// A new AVAudioEngine once per reset, only while stopped: every node is
    /// attached again by the start that follows.
    private func replaceEngineIfReset() {
        guard engineNeedsReplacement, !isRunning else { return }
        engineNeedsReplacement = false
        audioEngine = AVAudioEngine()
        inputTouched = false
        logger.info("media services were reset: new AVAudioEngine")
    }
}
