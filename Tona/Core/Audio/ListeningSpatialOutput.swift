// Kopierad från Misoki: Misoki/Core/Audio/ListeningSpatialOutput.swift @ 2c4107c7
import AVFoundation

/// The output stage between Tona's source node and the main mixer, built while
/// the graph is stopped. Original connects the source directly; Naturlig rymd
/// inserts an AVAudioEnvironmentNode (HRTF, headphones output type). Stereo uses
/// an ambience bed, never pointSource (which would downmix to mono). Natural
/// rendering follows headphone motion when available, including stereo beds.
/// No render-thread work here. Headphones only: the owner passes `.original`
/// on the phone's speaker, because `connect` does not reject a stereo speaker.
final class ListeningSpatialOutput {
    private let headTracker = ListeningHeadTracker()
    var description: String { mode == .natural ? "\(mode.title) · \(headTracker.status)" : mode.title }

    private var environment: AVAudioEnvironmentNode?
    private(set) var mode: ListeningSpatialMode = .original

    var reportedLatencyMs: Double { (environment?.latency ?? 0) * 1000 }

    /// Stop first before the sound stage changes.
    static var stopFirstNote: String { String(localized: "Stoppa ljudet innan ljudbilden ändras.") }
    /// These headphones cannot play Naturlig rymd (no stereo output, or a format it cannot take).
    static var unsupportedNote: String { String(localized: "Naturlig rymd fungerar inte med de här hörlurarna. Stäng av Naturlig rymd.") }
    /// The failures the person can act on: the owner shows these as they are and
    /// keeps every other detail for the log. Not `stopFirstNote`: a start that
    /// fails on it has already stopped the sound, so a generic message that says
    /// to try again fits better.
    static var userNotes: [String] { [unsupportedNote] }

    /// Source must already be attached; engine must be stopped. Returns a visible
    /// setup failure rather than silently presenting bypass as natural rendering.
    func connect(_ source: AVAudioSourceNode, format: AVAudioFormat,
                 to engine: AVAudioEngine, mode: ListeningSpatialMode) -> String? {
        guard !engine.isRunning, environment == nil else {
            return Self.stopFirstNote
        }
        self.mode = .original
        guard mode == .natural else {
            return TonaSafePerform { engine.connect(source, to: engine.mainMixerNode, format: format) }
        }
        guard engine.isInManualRenderingMode || engine.outputNode.inputFormat(forBus: 0).channelCount >= 2 else {
            return Self.unsupportedNote
        }
        guard format.sampleRate > 0, (1...2).contains(Int(format.channelCount)),
              let stereo = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 2) else {
            return Self.unsupportedNote
        }
        let room = AVAudioEnvironmentNode()
        environment = room
        let error = TonaSafePerform {
            engine.attach(room)
            // Explicit stereo output and headphones make automatic ambience-bed
            // rendering binaural even when iOS does not identify the accessory.
            engine.connect(room, to: engine.mainMixerNode, format: stereo)
            room.outputType = .headphones
            room.listenerPosition = AVAudio3DPoint(x: 0, y: 0, z: 0)
            room.listenerAngularOrientation = AVAudio3DAngularOrientation(yaw: 0, pitch: 0, roll: 0)
            room.distanceAttenuationParameters.rolloffFactor = 0
            room.reverbParameters.enable = false
            engine.connect(source, to: room, format: format)
            source.position = AVAudio3DPoint(x: 0, y: 0, z: -1)
            source.reverbBlend = 0
            source.sourceMode = format.channelCount == 1 ? .spatializeIfMono : .ambienceBed
            source.renderingAlgorithm = format.channelCount == 1 ? .HRTFHQ : .auto
        }
        if let error {
            detach(from: engine)
            return error
        }
        self.mode = mode
        // Offline probes must neither request permission nor consume live sensor data.
        if !engine.isInManualRenderingMode { headTracker.start(environment: room) }
        return nil
    }

    /// Owner stops rendering and detaches its source before removing this stage.
    func detach(from engine: AVAudioEngine) {
        headTracker.stop()
        if let environment, engine.attachedNodes.contains(environment) {
            _ = TonaSafePerform { engine.detach(environment) }
        }
        environment = nil
        mode = .original
    }
}
