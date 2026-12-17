// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/AudioRouteLabController.swift @ 2c4107c7
import AVFoundation

/// Which outputs Tona may play through. Headphones (wired, USB, Bluetooth or
/// line out) always; the phone's built-in speaker only when the speaker is
/// allowed (`speaker`, from `SpeakerSettings.enabled`). Never the earpiece
/// receiver, AirPlay or any other output.
enum OutputSafety {
    /// Outputs that are headphones (or treated as such): never the phone's speaker.
    static var headphonePorts: [AVAudioSession.Port] { [.headphones, .bluetoothHFP, .bluetoothA2DP, .bluetoothLE, .usbAudio, .lineOut] }

    /// `speaker`: the phone's built-in speaker is also a safe output.
    static func hasSafeOutput(_ route: AVAudioSessionRouteDescription, speaker: Bool) -> Bool {
        isSafeOutput(route.outputs.map(\.portType), speaker: speaker)
    }

    /// Only the phone's speaker plays: no headphones are connected.
    static func isSpeakerOnly(_ route: AVAudioSessionRouteDescription) -> Bool {
        isSpeakerOnly(route.outputs.map(\.portType))
    }

    static func isSpeakerOnly(_ outputs: [AVAudioSession.Port]) -> Bool {
        !outputs.isEmpty && outputs.allSatisfy { $0 == .builtInSpeaker }
    }

    static func isSafeOutput(_ outputs: [AVAudioSession.Port], speaker: Bool) -> Bool {
        // Never the earpiece or AirPlay.
        if speaker { return !outputs.isEmpty && outputs.allSatisfy { $0 == .builtInSpeaker || headphonePorts.contains($0) } }
        return !outputs.isEmpty && outputs.allSatisfy { headphonePorts.contains($0) }
    }
}
