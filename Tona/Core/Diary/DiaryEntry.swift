import Foundation
import SwiftData

/// One day in the diary: how it is today, from 1 (very hard) to 5 (good),
/// and an optional note. There is one entry per calendar day; `DiaryStore`
/// updates it when the listener changes the day's rating or note. It notes
/// how the listener says it is; it measures nothing.
@Model final class DiaryEntry {
    /// The start of the calendar day in the time zone of the first save
    /// (`Calendar.current`). An instant: in another time zone it can fall on
    /// the day before or after, so the diary finds and groups days by `dayKey`.
    var day: Date
    /// The calendar date as yyyymmdd (`DiaryRules.dayKey`): the same day in
    /// every time zone, so a day rated before a journey west is still that
    /// day after it.
    var dayKey: Int
    /// 1...5.
    var rating: Int
    /// Empty when there is no note; at most 500 characters.
    var note: String
    /// When the rating or the note was last changed.
    var updated: Date

    /// `day` is kept as the start of its calendar day and `rating` within
    /// 1...5; `DiaryStore` also trims and caps the note before it gets here.
    /// `calendar` sets the day (tests pass a time zone).
    init(day: Date, rating: Int, note: String, updated: Date, calendar: Calendar = .current) {
        self.day = calendar.startOfDay(for: day)
        self.dayKey = DiaryRules.dayKey(of: day, calendar: calendar)
        self.rating = min(5, max(1, rating))
        self.note = note
        self.updated = updated
    }
}
