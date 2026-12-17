// Kopierad från Misoki: Misoki/Core/Audio/HeadphoneReturn.swift @ 2c4107c7
import AVFoundation
import Foundation

/// The same headphones back within `window` start the sound again by
/// themselves, also with the screen locked. Always on in Tona: there is no
/// setting for it.
enum HeadphoneReturn {
    /// How long Tona waits for the headphones.
    static let window: TimeInterval = 120
    /// A restart by itself fades the sound in over this long.
    static let fadeInMs: Double = 400
    /// The route settles this long before it is checked.
    static let settleSeconds: TimeInterval = 0.5

    /// One key per Bluetooth device: "AA:BB:CC:DD:EE:FF-tacl" (A2DP) and
    /// "AA:BB:CC:DD:EE:FF-tsco" (HFP) give the same. Other UIDs stay as they are.
    static func deviceKey(_ uid: String) -> String {
        guard let dash = uid.lastIndex(of: "-") else { return uid }
        let prefix = uid[..<dash]
        guard prefix.count == 17,
              prefix.split(separator: ":", omittingEmptySubsequences: false).count == 6 else { return uid }
        return String(prefix)
    }

    /// The outputs now are the saved headphones, in either Bluetooth profile.
    static func sameHeadphones(_ saved: Set<String>, _ current: Set<String>) -> Bool {
        guard !saved.isEmpty else { return false }
        return saved == current || Set(saved.map(deviceKey)) == Set(current.map(deviceKey))
    }

    /// A short vibration for a restart by itself. It plays before the
    /// microphone opens, because iOS mutes haptics while recording; iOS may
    /// still not play it in the background.
    @MainActor static func confirm() { Haptics.success() }

    /// Stops automatic restarts that keep failing: after three restarts that
    /// each stopped within `quickSeconds`, the next loss does not wait.
    struct RestartGuard {
        static let quickSeconds: TimeInterval = 5
        static let maxQuickStops = 3
        private(set) var lastRestart: Date?
        private(set) var quickStops = 0

        /// Called when the headphones are lost; false when it should not wait.
        mutating func allowsWait(now: Date = Date()) -> Bool {
            if let lastRestart, now.timeIntervalSince(lastRestart) < Self.quickSeconds {
                quickStops += 1
            } else {
                quickStops = 0
            }
            return quickStops < Self.maxQuickStops
        }

        mutating func restarted(at now: Date = Date()) { lastRestart = now }
    }
}

/// Silence while waiting for the headphones. It keeps iOS running the app,
/// so the session stays active and the microphone may start again from the
/// background; the microphone itself is off during the wait. Used from main.
final class HeadphoneReturnHold {
    private var engine: AVAudioEngine?
    var isActive: Bool { engine != nil }

    /// Starts the silence; true only when it plays.
    @discardableResult
    func begin() -> Bool {
        end()
        let next = AVAudioEngine()
        let rate = next.outputNode.outputFormat(forBus: 0).sampleRate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate > 0 ? rate : 48_000, channels: 1) else {
            return false
        }
        // The render block only writes silence: no allocation, lock or log.
        let source = AVAudioSourceNode(format: format) { _, _, _, list in
            for buffer in UnsafeMutableAudioBufferListPointer(list) {
                if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
            }
            return noErr
        }
        var started = false
        let failure = TonaSafePerform {
            next.attach(source)
            next.connect(source, to: next.mainMixerNode, format: format)
            started = (try? next.start()) != nil
        }
        guard failure == nil, started else {
            _ = TonaSafePerform { next.stop() }
            return false
        }
        engine = next
        return true
    }

    /// A route change stops an AVAudioEngine; this starts the silence again.
    func keepAlive() {
        if let engine, engine.isRunning { return }
        begin()
    }

    /// Stops the silence. The session is left as it is.
    func end() {
        guard let engine else { return }
        _ = TonaSafePerform { engine.stop() }
        self.engine = nil
    }
}
