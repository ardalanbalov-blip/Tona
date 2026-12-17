// Mönster från Misoki: Misoki/Widgets/Shared/MisokiActivityAttributes.swift @ 2c4107c7
import ActivityKit
import Foundation

/// The Live Activity while Tona plays, on the lock screen and in the Dynamic
/// Island. The app starts, updates and ends it (TonaLiveActivityController);
/// the widget extension draws it (TonaLiveActivity). Compiled into the app and
/// the extension. Unbuilt and not device-tested.
struct TonaActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// The mode's title in the app's language, for example Ditt ljud.
        var modeTitle: String
        /// The mode's SF Symbol (`SoundMode.symbol`).
        var modeSymbol: String
        /// The running timer; both nil when the mode plays until stopped.
        var timerStart: Date?
        var timerEnd: Date?
        /// Paused by a call or by headphones taken out.
        var paused: Bool
    }
}

extension TonaActivityAttributes.ContentState {
    /// The timer's range for Text(timerInterval:); nil without a timer or when
    /// the end is not after the start (a reversed range traps).
    var countdown: ClosedRange<Date>? {
        TonaWidgetState.countdown(start: timerStart, end: timerEnd)
    }
}
