// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/AutomaticMicrophone.swift @ 2c4107c7
import AVFoundation
import Foundation

/// The microphone Följ rummet measures with. An external microphone (USB audio,
/// a wired headset or line in) takes over once it is connected, without a
/// search or a choice; otherwise the iPhone's own microphone. Picking the
/// iPhone with one connected declines it, so it is not chosen again until it
/// is picked by hand. Never a Bluetooth microphone: HFP would drop the
/// headphones to telephone quality. Not tested on a device.
enum AutomaticMicrophone {
    static let declinedKey = "tona.microphone.declined"

    /// Input port types Tona takes as an external microphone.
    static let externalPorts: [AVAudioSession.Port] = [.usbAudio, .headsetMic, .lineIn]

    /// The microphone a start uses: the first connected external microphone
    /// that was not declined (`.externalUSB`), otherwise the built-in
    /// microphone (`.phoneMicA2DP`). `input` is nil when the list has no
    /// built-in microphone; the session then keeps iOS's own choice.
    static func choose(available: [AVAudioSessionPortDescription],
                       declined: Set<String>) -> (mode: MicMode, input: AVAudioSessionPortDescription?) {
        let picked = pick(available.map { (type: $0.portType, uid: $0.uid) }, declined: declined)
        return (picked.mode, picked.index.map { available[$0] })
    }

    /// `choose` on port types and UIDs only, so tests need no session: the mode
    /// and the index of the input to use.
    static func pick(_ ports: [(type: AVAudioSession.Port, uid: String)],
                     declined: Set<String>) -> (mode: MicMode, index: Int?) {
        if let external = ports.firstIndex(where: { externalPorts.contains($0.type) && !declined.contains($0.uid) }) {
            return (.externalUSB, external)
        }
        return (.phoneMicA2DP, ports.firstIndex(where: { $0.type == .builtInMic }))
    }

    /// The connected external microphones in `available`.
    static func externals(in available: [AVAudioSessionPortDescription]) -> [AVAudioSessionPortDescription] {
        available.filter { externalPorts.contains($0.portType) }
    }

    static func declined(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: declinedKey) ?? [])
    }

    /// A hand pick. The iPhone (`uid` nil) declines every connected external
    /// microphone (`externalUIDs`); an external microphone's UID is wanted again.
    static func remember(choice uid: String?, externalUIDs: [String], defaults: UserDefaults = .standard) {
        var set = declined(defaults: defaults)
        if let uid {
            set.remove(uid)
        } else {
            set.formUnion(externalUIDs)
        }
        defaults.set(set.sorted(), forKey: declinedKey)
    }
}
