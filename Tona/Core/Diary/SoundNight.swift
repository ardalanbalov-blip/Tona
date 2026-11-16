import Foundation
import SwiftData

/// A Somna session of at least ten minutes: when it started and how long it
/// played. Saved while the session is still on (`SoundSession.onSleepSessionProgress`)
/// and given its final length when it ends (`onSleepSessionEnded`); a session
/// whose end the app never saw keeps the length of its last save. The diary
/// counts nights from noon to noon on the day of the evening (`DiaryRules.nightDay`).
@Model final class SoundNight {
    var start: Date
    /// Seconds; finite and not negative (`DiaryStore.recordNight` checks).
    var duration: TimeInterval

    init(start: Date, duration: TimeInterval) {
        self.start = start
        self.duration = duration
    }
}
