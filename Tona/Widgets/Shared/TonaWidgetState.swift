// Mönster från Misoki: Misoki/Widgets/Shared/MisokiWidgetState.swift @ 2c4107c7
import Foundation
import WidgetKit

/// What the controls and the lock-screen widget show, shared through the App
/// Group. The app writes it (TonaCommands.publishWidgetState), the widget
/// extension only reads it. Compiled into the app and the extension.
///
/// Every field but `running` is optional, so a value written by an older or
/// newer Tona still decodes (synthesized decoding needs every non-optional
/// key, and a failed decode would show the stopped state). Unknown keys are
/// ignored. Unbuilt and not device-tested.
struct TonaWidgetState: Codable, Equatable {
    var running: Bool
    /// `SoundMode.rawValue` of the mode that plays (also when paused by a call).
    var modeID: String?
    /// The mode's title in the app's language, for example Ditt ljud.
    var modeTitle: String?
    /// The mode's SF Symbol (`SoundMode.symbol`).
    var modeSymbol: String?
    /// The running timer, for a countdown; nil when the mode plays until stopped.
    var timerStart: Date?
    var timerEnd: Date?
    /// When the app wrote it.
    var updated: Date?

    static let appGroup = "group.com.enovira.tona"
    static let key = "tona.widget.state"
    /// Ditt ljud on or off. Kinds and the group id are permanent once users
    /// have placed a control or a widget: never rename them.
    static let controlKind = "com.enovira.tona.control"
    /// Det tjuter nu on or off.
    static let ringingNowControlKind = "com.enovira.tona.control.ringingnow"
    static let lockScreenKind = "com.enovira.tona.lockscreen"

    /// The App Group's defaults; nil without the entitlement (an unsigned
    /// simulator build), so nothing is written then.
    static var sharedDefaults: UserDefaults? {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil else {
            return nil
        }
        return UserDefaults(suiteName: appGroup)
    }

    /// The last state the app wrote; stopped when there is none or it cannot be read.
    static func load(from defaults: UserDefaults? = TonaWidgetState.sharedDefaults) -> TonaWidgetState {
        guard let data = defaults?.data(forKey: key),
              let state = try? JSONDecoder().decode(TonaWidgetState.self, from: data) else {
            return TonaWidgetState(running: false)
        }
        return state
    }

    /// Writes the state as JSON. Nil defaults: nothing is written.
    func save(to defaults: UserDefaults? = TonaWidgetState.sharedDefaults) {
        guard let defaults, let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

extension TonaWidgetState {
    /// The mode that plays, when the app wrote a known one.
    var mode: TonaModeOption? {
        modeID.flatMap { TonaModeOption(rawValue: $0) }
    }

    /// `mode` plays (or is paused by a call): what a mode's control shows as on.
    func isRunning(_ mode: TonaModeOption) -> Bool {
        running && modeID == mode.rawValue
    }

    /// The state as it stands at `date`: a timer that has run out has
    /// stopped the sound (Somna and Det tjuter nu always stop at their end).
    /// The app writes that stop itself while it runs; this covers an app
    /// that iOS suspended or ended before it could. A mode without a timer
    /// stays as written until the app writes again.
    func showing(at date: Date) -> TonaWidgetState {
        guard running, let end = timerEnd, end <= date else { return self }
        return TonaWidgetState(running: false, updated: updated)
    }

    /// The timer's range for Text(timerInterval:); nil without a timer.
    var countdown: ClosedRange<Date>? {
        Self.countdown(start: timerStart, end: timerEnd)
    }

    /// `start...end`, or nil when either is missing or the end is not after
    /// the start: Text(timerInterval:) traps on a reversed range.
    static func countdown(start: Date?, end: Date?) -> ClosedRange<Date>? {
        guard let start, let end, end > start else { return nil }
        return start...end
    }

    /// The same for the controls and the widget: every field but `updated`.
    func showsSame(as other: TonaWidgetState) -> Bool {
        running == other.running && modeID == other.modeID && modeTitle == other.modeTitle
            && modeSymbol == other.modeSymbol && timerStart == other.timerStart && timerEnd == other.timerEnd
    }

    /// Writes the state when what it shows changed, then reloads both
    /// controls and the lock-screen widget. Synchronous, so the value is in
    /// the App Group before an intent's perform returns (a control re-reads
    /// it right after). Returns whether anything was written.
    @MainActor
    @discardableResult
    func publish(to defaults: UserDefaults? = TonaWidgetState.sharedDefaults) -> Bool {
        guard let defaults else { return false }
        if Self.load(from: defaults).showsSame(as: self) { return false }
        save(to: defaults)
        Self.reloadWidgets()
        return true
    }

    /// Asks iOS to read the state again in both controls and the lock-screen widget.
    @MainActor
    static func reloadWidgets() {
        ControlCenter.shared.reloadControls(ofKind: controlKind)
        ControlCenter.shared.reloadControls(ofKind: ringingNowControlKind)
        WidgetCenter.shared.reloadTimelines(ofKind: lockScreenKind)
    }
}
