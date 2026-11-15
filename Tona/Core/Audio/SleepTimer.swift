import Foundation

/// A timer that ends a session: the sound plays at full level until the
/// last `fade` seconds, then falls along a square curve to exactly silence at
/// `end`. Pure logic; SoundSession reads `gain(at:)` and hands it to the
/// renderer, which smooths it.
struct SleepTimer: Equatable {
    /// The longest fade, seconds (Somna: the last five minutes). A short
    /// timer fades over half its length.
    static let fadeSeconds: TimeInterval = 300

    let start: Date
    let end: Date
    /// This timer's longest fade, seconds (`SoundMode.timerFadeSeconds`).
    let maxFade: TimeInterval

    /// A duration that is negative or not a number ends at once. Fades over
    /// at most `SleepTimer.fadeSeconds`.
    init(start: Date, duration: TimeInterval) {
        self.init(start: start, duration: duration, fadeSeconds: Self.fadeSeconds)
    }

    /// As `init(start:duration:)`, fading over at most `fadeSeconds` (a
    /// value that is not finite is `SleepTimer.fadeSeconds`, a negative one 0).
    init(start: Date, duration: TimeInterval, fadeSeconds: TimeInterval) {
        self.start = start
        end = start.addingTimeInterval(duration.isFinite ? max(0, duration) : 0)
        maxFade = fadeSeconds.isFinite ? max(0, fadeSeconds) : Self.fadeSeconds
    }

    private init(start: Date, end: Date, maxFade: TimeInterval) {
        self.start = start
        self.end = max(start, end)
        self.maxFade = maxFade
    }

    /// A timer for `duration` from `date`; nil for the whole night.
    static func starting(_ duration: SleepDuration, at date: Date = Date()) -> SleepTimer? {
        guard let seconds = duration.seconds else { return nil }
        return SleepTimer(start: date, duration: seconds)
    }

    /// The whole length, seconds.
    var duration: TimeInterval { end.timeIntervalSince(start) }

    var fade: TimeInterval { min(maxFade, (end.timeIntervalSince(start)) / 2) }

    /// 1 until `end - fade`, then ((end - date) / fade)², and exactly 0 at
    /// and after `end`.
    func gain(at date: Date) -> Double {
        let left = end.timeIntervalSince(date)
        guard left > 0 else { return 0 }
        let fade = self.fade
        guard fade > 0, left < fade else { return 1 }
        let fraction = left / fade
        return fraction * fraction
    }

    func isFinished(at date: Date) -> Bool { date >= end }

    /// Seconds left, never negative.
    func remaining(at date: Date) -> TimeInterval { max(0, end.timeIntervalSince(date)) }

    /// The same start and fade and a later end; a negative or non-number
    /// extension changes nothing.
    func extended(by seconds: TimeInterval) -> SleepTimer {
        SleepTimer(start: start, end: end.addingTimeInterval(seconds.isFinite ? max(0, seconds) : 0), maxFade: maxFade)
    }
}
