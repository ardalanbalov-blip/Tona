// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/MaskV5/BackgroundLifecycleMonitor.swift @ 2c4107c7
import Foundation
import AVFoundation
import Combine
import UIKit
import os.log

/// Watches every iOS event that can stop background audio: AVAudioSession
/// interruptions, route changes, a media services reset and the app's
/// lifecycle, and polls the engine's `isRunning` once a second while bound.
/// It asks the owner to stop safely (`stopHandler`) or passes interruptions on
/// (`interruptionHandler`). Keeps a short in-memory event log; nothing is saved.
@MainActor
final class BackgroundLifecycleMonitor: ObservableObject {

    struct Event: Identifiable {
        let id = UUID()
        let timestamp: Date
        let category: Category
        let detail: String

        enum Category: String {
            case lifecycle      // didEnterBackground / willResignActive / didBecomeActive
            case interruption   // AVAudioSession interruption began/ended
            case routeChange    // headphones unplugged etc.
            case mediaReset     // mediaServicesWereReset (rare, fatal)
            case engineState    // audioEngine.isRunning change
            case backgroundTime // background time expired (not recorded)
            case error          // configuration errors (not recorded)
        }
    }

    @Published private(set) var events: [Event] = []
    @Published private(set) var isInBackground: Bool = false
    @Published private(set) var lastBackgroundEnteredAt: Date?
    @Published private(set) var lastForegroundReturnAt: Date?
    @Published private(set) var backgroundSurvivalSec: TimeInterval = 0
    @Published private(set) var audioRunningInBackground: Bool = true

    private weak var audioEngine: AVAudioEngine?
    var stopHandler: (() -> Void)?

    /// Why the last safe stop was requested, read by `stopHandler`.
    enum StopReason: String {
        case interruption
        case routeChange = "route_change"
        case mediaServicesReset = "media_services_reset"
        case engineStoppedInBackground = "engine_stopped_background"
        case engineStoppedInForeground = "engine_stopped_foreground"

        /// Everyday events (a call, Siri, headphones taken out) stop the sound
        /// by design; the owner need not treat them as errors.
        var isRoutine: Bool { self == .interruption || self == .routeChange }
    }
    private(set) var lastStopReason: StopReason = .interruption
    /// `otherApp`: the interruption began because another app (music, a call)
    /// took the audio (`interruptionFromOtherApp`); false when it ended.
    var interruptionHandler: ((_ began: Bool, _ shouldResume: Bool, _ otherApp: Bool) -> Void)?
    /// The phone's built-in speaker is a safe output for this session
    /// (`SpeakerSettings.enabled` with no headphones). Reset by `unbind`.
    var allowsSpeaker = false
    private var observersInstalled = false
    private var waitingForInterruptionEnd = false
    private var routeSignature = ""
    /// The route's format at the start, for the log line of a route-change stop.
    private var routeFacts = RouteFacts()
    private var engineCheckTimer: Timer?
    private let maxEvents = 100
    private let logger = Logger(subsystem: "com.enovira.tona", category: "lifecycle")

    func bind(audioEngine: AVAudioEngine) {
        self.audioEngine = audioEngine
        waitingForInterruptionEnd = false
        audioRunningInBackground = audioEngine.isRunning
        routeSignature = currentRouteSignature()
        routeFacts = RouteFacts.current()
        installObservers()
        startEngineCheck()
        record(.lifecycle, "monitor bound to engine")
    }

    func unbind() {
        audioEngine = nil
        allowsSpeaker = false
        engineCheckTimer?.invalidate()
        engineCheckTimer = nil
        // Keep one observer set: the interruption-ended event must still reach
        // the owner after its graph was torn down at interruption-began.
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        engineCheckTimer?.invalidate()
    }

    // MARK: - Observers

    private func installObservers() {
        guard !observersInstalled else { return }
        observersInstalled = true
        let nc = NotificationCenter.default

        nc.addObserver(self,
                       selector: #selector(handleInterruption(_:)),
                       name: AVAudioSession.interruptionNotification,
                       object: nil)
        nc.addObserver(self,
                       selector: #selector(handleRouteChange(_:)),
                       name: AVAudioSession.routeChangeNotification,
                       object: nil)
        nc.addObserver(self,
                       selector: #selector(handleMediaReset(_:)),
                       name: AVAudioSession.mediaServicesWereResetNotification,
                       object: nil)
        nc.addObserver(self,
                       selector: #selector(handleDidEnterBackground),
                       name: UIApplication.didEnterBackgroundNotification,
                       object: nil)
        nc.addObserver(self,
                       selector: #selector(handleWillResignActive),
                       name: UIApplication.willResignActiveNotification,
                       object: nil)
        nc.addObserver(self,
                       selector: #selector(handleDidBecomeActive),
                       name: UIApplication.didBecomeActiveNotification,
                       object: nil)
        nc.addObserver(self,
                       selector: #selector(handleWillTerminate),
                       name: UIApplication.willTerminateNotification,
                       object: nil)
    }

    // MARK: - Handlers

    @objc nonisolated private func handleInterruption(_ note: Notification) {
        Task { @MainActor in
            guard let info = note.userInfo,
                  let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
            var detail: String
            switch type {
            case .began:
                detail = "BEGAN"
                let reasonRaw = info[AVAudioSessionInterruptionReasonKey] as? UInt
                if let reasonRaw, let reason = AVAudioSession.InterruptionReason(rawValue: reasonRaw) {
                    detail += " reason=\(reason.debugName)"
                }
                let wasSuspended = info[AVAudioSessionInterruptionWasSuspendedKey] as? Bool
                if let wasSuspended {
                    detail += " wasSuspended=\(wasSuspended)"
                }
                guard audioEngine != nil else { return }
                if wasSuspended == true || reasonRaw == AVAudioSession.InterruptionReason.appWasSuspended.rawValue {
                    // iOS deactivated the session while the app was suspended. No
                    // ended event follows, so this is a stop, not a pause to wait out.
                    attemptRecovery(reason: "interruption while suspended", kind: .engineStoppedInBackground)
                } else {
                    waitingForInterruptionEnd = true
                    if let interruptionHandler { interruptionHandler(true, false, Self.interruptionFromOtherApp(reasonRaw: reasonRaw)) }
                    else { attemptRecovery(reason: "interruption began", kind: .interruption) }
                }
            case .ended:
                detail = "ENDED"
                if let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt {
                    let opts = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                    detail += " shouldResume=\(opts.contains(.shouldResume))"
                }
                if waitingForInterruptionEnd {
                    waitingForInterruptionEnd = false
                    let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
                    interruptionHandler?(false, options.contains(.shouldResume), false)
                }
            @unknown default:
                detail = "unknown(\(typeRaw))"
            }
            record(.interruption, detail)
        }
    }

    /// An interruption that began because another app (music, a call) took the
    /// audio. iOS gives its own reasons for a suspended app, a muted built-in
    /// microphone and a lost route; no reason at all is the default.
    private static func interruptionFromOtherApp(reasonRaw: UInt?) -> Bool {
        guard let reasonRaw else { return true }
        return AVAudioSession.InterruptionReason(rawValue: reasonRaw) == .default
    }

    @objc nonisolated private func handleRouteChange(_ note: Notification) {
        Task { @MainActor in
            guard let info = note.userInfo,
                  let reasonRaw = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }
            record(.routeChange, reason.debugName)
            // A route can change in the middle of a render callback. Tear the
            // graph down first; the owner then decides whether to start again
            // on the new route.
            if !OutputSafety.hasSafeOutput(AVAudioSession.sharedInstance().currentRoute, speaker: allowsSpeaker) ||
                currentRouteSignature() != routeSignature || reason == .oldDeviceUnavailable ||
                reason == .noSuitableRouteForCategory ||
                (reason == .routeConfigurationChange && currentRouteSignature() != routeSignature) {
                attemptRecovery(reason: "unsafe route change: \(reason.debugName)", kind: .routeChange)
            }
        }
    }

    /// Every stop for a route change, and for an engine that stopped by itself
    /// (a new sample rate stops AVAudioEngine), logs the format at the start and
    /// now, so a device log shows whether only the sample rate changed with the
    /// same outputs. Port types only; names and UIDs never leave memory.
    private func logRouteStop(reason: String) {
        let old = routeFacts, new = RouteFacts.current()
        let sameOutputs = old.outputIDs == new.outputIDs
        let onlyRateChanged = RouteFacts.onlyRateChanged(old, new)
        logger.info("route change-stop \(reason, privacy: .public) rate \(Int(old.sampleRate))->\(Int(new.sampleRate)) in \(old.inputChannels)->\(new.inputChannels) out \(old.outputChannels)->\(new.outputChannels) outputs \(old.outputTypes.joined(separator: "+"), privacy: .public)->\(new.outputTypes.joined(separator: "+"), privacy: .public) sameOutputs \(sameOutputs) onlyRateChanged \(onlyRateChanged)")
    }

    @objc nonisolated private func handleMediaReset(_ note: Notification) {
        Task { @MainActor in
            record(.mediaReset, "mediaServicesWereReset: the session must be configured again")
            // The owner also replaces its AVAudioEngine before the next start.
            attemptRecovery(reason: "mediaServicesWereReset", kind: .mediaServicesReset)
        }
    }

    // MARK: - Safe shutdown request

    private func attemptRecovery(reason: String, kind: StopReason) {
        guard audioEngine != nil, let handler = stopHandler else { return }
        // After a media services reset the old graph is gone; touching its mixer could raise.
        if kind != .mediaServicesReset { audioEngine?.mainMixerNode.outputVolume = 0 }
        lastStopReason = kind
        record(.engineState, "safe shutdown requested: \(reason)")
        logRouteStop(reason: reason)
        handler()
    }

    private func currentRouteSignature() -> String {
        let session = AVAudioSession.sharedInstance()
        // Used only in memory, never exported (UIDs can identify accessories).
        return (session.currentRoute.inputs + session.currentRoute.outputs)
            .map { $0.uid + ":" + $0.portType.rawValue }.joined(separator: "|") +
            ":\(session.sampleRate):\(session.inputNumberOfChannels):\(session.outputNumberOfChannels)"
    }

    @objc nonisolated private func handleDidEnterBackground() {
        Task { @MainActor in
            isInBackground = true
            lastBackgroundEnteredAt = Date()
            record(.lifecycle, "didEnterBackground: active audio uses UIBackgroundModes audio")
        }
    }

    @objc nonisolated private func handleWillResignActive() {
        Task { @MainActor in
            record(.lifecycle, "willResignActive")
        }
    }

    @objc nonisolated private func handleDidBecomeActive() {
        Task { @MainActor in
            if isInBackground, let started = lastBackgroundEnteredAt {
                backgroundSurvivalSec = Date().timeIntervalSince(started)
                lastForegroundReturnAt = Date()
                record(.lifecycle, "didBecomeActive: background survival \(Int(backgroundSurvivalSec)) s")
            } else {
                record(.lifecycle, "didBecomeActive (fresh)")
            }
            isInBackground = false
        }
    }

    @objc nonisolated private func handleWillTerminate() {
        Task { @MainActor in
            record(.lifecycle, "willTerminate: iOS is ending the app")
        }
    }

    // MARK: - Engine polling (background survival)

    private func startEngineCheck() {
        engineCheckTimer?.invalidate()
        engineCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let engine = self.audioEngine else { return }
                let isRunning = engine.isRunning
                if self.isInBackground {
                    if !isRunning && self.audioRunningInBackground {
                        self.record(.engineState, "audioEngine stopped in the background (suspended by iOS?)")
                        self.attemptRecovery(reason: "engine stopped in background", kind: .engineStoppedInBackground)
                    }
                    self.audioRunningInBackground = isRunning
                } else if !isRunning && self.audioRunningInBackground {
                    // The engine stopped in the foreground: ask the owner to stop safely.
                    self.record(.engineState, "audioEngine stopped in the foreground")
                    self.attemptRecovery(reason: "engine stopped in foreground", kind: .engineStoppedInForeground)
                    self.audioRunningInBackground = isRunning
                }
            }
        }
    }

    // MARK: - Record

    private func record(_ category: Event.Category, _ detail: String) {
        let event = Event(timestamp: Date(), category: category, detail: detail)
        events.insert(event, at: 0)
        if events.count > maxEvents {
            events.removeLast(events.count - maxEvents)
        }
        logger.info("[\(category.rawValue, privacy: .public)] \(detail, privacy: .public)")
    }

    /// The latest `count` events, newest first.
    func recent(_ count: Int = 20) -> [Event] {
        Array(events.prefix(count))
    }
}

/// A route's format: rates, channel counts and output port types. The output
/// UIDs are only compared in memory.
struct RouteFacts: Equatable {
    var sampleRate: Double = 0
    var inputChannels = 0
    var outputChannels = 0
    var outputTypes: [String] = []
    var outputIDs: Set<String> = []

    static func current() -> RouteFacts {
        let session = AVAudioSession.sharedInstance()
        return RouteFacts(sampleRate: session.sampleRate, inputChannels: session.inputNumberOfChannels,
                          outputChannels: session.outputNumberOfChannels,
                          outputTypes: session.currentRoute.outputs.map(\.portType.rawValue),
                          outputIDs: Set(session.currentRoute.outputs.map(\.uid)))
    }

    /// The same outputs and channels at another sample rate.
    static func onlyRateChanged(_ old: RouteFacts, _ new: RouteFacts) -> Bool {
        old.outputIDs == new.outputIDs && old.inputChannels == new.inputChannels &&
            old.outputChannels == new.outputChannels && old.sampleRate != new.sampleRate
    }
}

// MARK: - Debug names for enums

private extension AVAudioSession.InterruptionReason {
    var debugName: String {
        switch self {
        case .default: return "default"
        case .appWasSuspended: return "appWasSuspended"
        case .builtInMicMuted: return "builtInMicMuted"
        case .routeDisconnected: return "routeDisconnected"
        @unknown default: return "unknown"
        }
    }
}

private extension AVAudioSession.RouteChangeReason {
    var debugName: String {
        switch self {
        case .unknown: return "unknown"
        case .newDeviceAvailable: return "newDeviceAvailable"
        case .oldDeviceUnavailable: return "oldDeviceUnavailable (headphones removed?)"
        case .categoryChange: return "categoryChange"
        case .override: return "override"
        case .wakeFromSleep: return "wakeFromSleep"
        case .noSuitableRouteForCategory: return "noSuitableRouteForCategory"
        case .routeConfigurationChange: return "routeConfigurationChange"
        @unknown default: return "unknown"
        }
    }
}
