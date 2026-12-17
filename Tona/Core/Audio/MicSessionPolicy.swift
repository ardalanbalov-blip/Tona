// Kopierad från Misoki: Misoki/Core/Audio/MicSessionPolicy.swift @ 2c4107c7
import AVFoundation

/// Ways to route the microphone and the output between the iPhone, Bluetooth
/// headphones and an external microphone. Tona uses only `.phoneMicA2DP` and
/// `.externalUSB` (`AutomaticMicrophone.choose`): a Bluetooth microphone would
/// drop the headphones to telephone quality. The enum is kept whole, as copied.
enum MicMode: String, Codable, CaseIterable, Sendable {
    /// HFP: the Bluetooth headset microphone through the Hands-Free Profile,
    /// a 16/24 kHz mono telephony codec. Not used by Tona.
    case hfp

    /// Bluetooth High Quality Recording (iOS 26+, WWDC25 session 251): a 48 kHz
    /// mono microphone link on recent AirPods, with HFP as the automatic
    /// fallback when the hardware or firmware cannot deliver it. Before iOS 26
    /// it degrades to the `.hfp` options. Not used by Tona.
    case bhqr

    /// The iPhone's built-in microphone in, A2DP stereo out to Bluetooth
    /// headphones. Full bandwidth at 48 kHz from the phone's microphone, so it
    /// hears the room where the phone is, not at the ear.
    case phoneMicA2DP

    /// An external microphone (USB audio, a wired headset or line in) in, A2DP
    /// out. Bypasses Bluetooth HFP entirely, so the headphones keep full quality.
    case externalUSB

    /// Short technical label (not localized).
    var shortLabel: String {
        switch self {
        case .hfp:          return "HFP"
        case .bhqr:         return "HQ"
        case .phoneMicA2DP: return "iPhone"
        case .externalUSB:  return "Lav"
        }
    }

    /// SF Symbol for the microphone.
    var iconName: String {
        switch self {
        case .hfp:          return "airpods"
        case .bhqr:         return "airpodspro"
        case .phoneMicA2DP: return "iphone"
        case .externalUSB:  return "cable.connector"
        }
    }
}

/// The AVAudioSession options for a `MicMode`, in one place so every session
/// configuration agrees.
enum MicSessionPolicy {

    /// Which input port to prefer in a mode.
    enum PreferredInputKind {
        case bluetooth
        case builtIn
        case external
    }

    /// Base options for the category. The caller adds extras such as
    /// `.defaultToSpeaker` (speaker allowed) or `.mixWithOthers` itself.
    static func categoryOptions(for mode: MicMode) -> AVAudioSession.CategoryOptions {
        var opts: AVAudioSession.CategoryOptions = [.allowBluetoothA2DP]
        switch mode {
        case .hfp:
            if #available(iOS 26.0, *) {
                opts.insert(.allowBluetoothHFP)
            } else {
                opts.insert(.allowBluetooth)
            }
        case .bhqr:
            if #available(iOS 26.0, *) {
                // Per Apple WWDC25: HFP is the automatic fallback when the HQ
                // route cannot be negotiated. Both flags must be set together.
                opts.insert(.allowBluetoothHFP)
                opts.insert(.bluetoothHighQualityRecording)
            } else {
                // Before iOS 26 the HQ flag does not exist. Degrade to HFP.
                opts.insert(.allowBluetooth)
            }
        case .phoneMicA2DP, .externalUSB:
            // IMPORTANT: no HFP flag. Apple Developer Forums thread 741513 (Apple
            // WWDC lab): with both .allowBluetooth/.allowBluetoothHFP AND
            // .allowBluetoothA2DP set, Core Audio picks HFP. A phone or USB
            // microphone with A2DP out needs only the A2DP flag.
            break
        }
        return opts
    }

    static func preferredInput(for mode: MicMode) -> PreferredInputKind {
        switch mode {
        case .hfp, .bhqr: return .bluetooth
        case .phoneMicA2DP: return .builtIn
        case .externalUSB: return .external
        }
    }

    /// Preferred sample rate. `nil` lets iOS choose.
    static func preferredSampleRate(for mode: MicMode) -> Double? {
        switch mode {
        case .bhqr:
            if #available(iOS 26.0, *) { return 48000 }
            return nil
        case .hfp, .phoneMicA2DP, .externalUSB:
            return nil
        }
    }
}
