import Foundation
import Observation
import SwiftData

/// The diary: one rating (1 to 5) with an optional note per calendar day, and
/// the nights with sound, in one SwiftData store (`diary.store` in
/// Application Support/Tona). It is kept on the phone, never with us: the
/// store never syncs (`cloudKitDatabase: .none`) and nothing here sends
/// anything. Like `profiles.json` it is part of the phone's own iCloud
/// backup when the listener has that on, so the app says "på telefonen,
/// aldrig hos oss", never "bara på telefonen". The diary is health data in
/// the GDPR sense even though it is local.
///
/// A store file that cannot be opened is never deleted or overwritten: the
/// diary then runs in memory for this launch (`fellBackToMemory`), the error
/// is logged, and the file stays as it was for a later version to read.
///
/// Days follow `Calendar.current` (tests pass a `calendar`). A rated day is
/// found by its date (`DiaryEntry.dayKey`), not by an instant, so it stays
/// the same day when the phone changes time zone. "The last N days" are
/// today and the N - 1 days before it. SwiftUI bodies that read through
/// `entry(on:)`, `entries(lastDays:now:)` or `nights(lastDays:now:)` are drawn
/// again after every save, because each of them reads `revision`.
@MainActor @Observable final class DiaryStore {
    static let fileName = "diary.store"
    /// The folder under Application Support (the one `ProfileStore` uses).
    static let directoryName = "Tona"

    let container: ModelContainer
    /// The store file; nil in memory (asked for, or after a file that could not be opened).
    let fileURL: URL?
    /// The file could not be opened: what is noted now lasts only until the app quits.
    let fellBackToMemory: Bool
    /// Bumped after every save, so views that read the diary are drawn again.
    private(set) var revision = 0

    /// `url` nil: Application Support/Tona/diary.store (the folder is created).
    /// `inMemory` true: no file at all (tests and previews).
    init(url: URL? = nil, inMemory: Bool = false) {
        let opened = DiaryStore.open(url: url, inMemory: inMemory)
        container = opened.container
        fileURL = opened.fileURL
        fellBackToMemory = opened.failed
    }

    private var context: ModelContext { container.mainContext }

    // MARK: - Ratings

    /// The day's entry, or nil when the day has no rating.
    func entry(on day: Date, calendar: Calendar = .current) -> DiaryEntry? {
        _ = revision
        return entries(onDayOf: day, calendar: calendar).first
    }

    /// Sets the rating (clamped to 1...5) and the note (trimmed, at most 500
    /// characters) of `day`'s calendar day, and saves. A day that already has
    /// an entry is updated, so there is one entry per day.
    func setRating(_ rating: Int, note: String, on day: Date, calendar: Calendar = .current) {
        let value = DiaryRules.clampedRating(rating)
        let text = DiaryRules.cleanedNote(note)
        let now = Date()
        let existing = entries(onDayOf: day, calendar: calendar)
        if let entry = existing.first {
            entry.rating = value
            entry.note = text
            entry.updated = now
            // One entry per day: a second one for the same day (never made
            // here) gives way to the one just updated.
            for extra in existing.dropFirst() {
                context.delete(extra)
            }
        } else {
            context.insert(DiaryEntry(day: day, rating: value, note: text, updated: now, calendar: calendar))
        }
        save()
    }

    /// The entries of the last `lastDays` calendar days, today (`now`'s day)
    /// included, oldest first; one per day. Empty when `lastDays` < 1.
    func entries(lastDays: Int, now: Date = Date(), calendar: Calendar = .current) -> [DiaryEntry] {
        _ = revision
        guard let period = DiaryRules.period(lastDays: lastDays, now: now, calendar: calendar) else { return [] }
        // yyyymmdd keys sort as the dates do.
        let first = DiaryRules.dayKey(of: period.start, calendar: calendar)
        let last = DiaryRules.dayKey(of: now, calendar: calendar)
        let descriptor = FetchDescriptor<DiaryEntry>(
            predicate: #Predicate<DiaryEntry> { entry in entry.dayKey >= first && entry.dayKey <= last },
            sortBy: [SortDescriptor(\DiaryEntry.dayKey)]
        )
        var byDay: [Int: DiaryEntry] = [:]
        for entry in fetch(descriptor) {
            if let kept = byDay[entry.dayKey], kept.updated >= entry.updated { continue }
            byDay[entry.dayKey] = entry
        }
        return byDay.values.sorted { $0.dayKey < $1.dayKey }
    }

    // MARK: - Nights with sound

    /// Saves a Somna session. The session is saved while it is still on and
    /// again when it ends: a night with the same start gets the longer
    /// length instead of a second row. A negative or non-finite duration (or
    /// start) is ignored, and so is a length shorter than the one saved.
    func recordNight(start: Date, duration: TimeInterval) {
        guard duration.isFinite, duration >= 0, start.timeIntervalSinceReferenceDate.isFinite else {
            TonaLog.app.error("diary: a night with an invalid start or duration was ignored")
            return
        }
        let from = start.addingTimeInterval(-DiaryRules.sameStartTolerance)
        let until = start.addingTimeInterval(DiaryRules.sameStartTolerance)
        let descriptor = FetchDescriptor<SoundNight>(
            predicate: #Predicate<SoundNight> { night in night.start >= from && night.start <= until }
        )
        if let saved = fetch(descriptor).first {
            guard duration > saved.duration else { return }
            saved.duration = duration
        } else {
            context.insert(SoundNight(start: start, duration: duration))
        }
        save()
    }

    /// How many nights of the last `lastDays` days (today included) had
    /// sound. A night runs from noon to noon (the clock's noon, also on the
    /// days the clocks change) and belongs to the day of its evening
    /// (`DiaryRules.nightDay`): Somna at 23:30 and again at 03:00 is one
    /// night, counted on the first day. 0 when `lastDays` < 1.
    func nights(lastDays: Int, now: Date = Date(), calendar: Calendar = .current) -> Int {
        _ = revision
        guard let period = DiaryRules.period(lastDays: lastDays, now: now, calendar: calendar) else { return 0 }
        // The nights of those days: from noon on the first day up to noon the day after the last.
        let from = DiaryRules.noon(of: period.start, calendar: calendar)
        let until = DiaryRules.noon(of: period.end, calendar: calendar)
        let descriptor = FetchDescriptor<SoundNight>(
            predicate: #Predicate<SoundNight> { night in night.start >= from && night.start < until }
        )
        let days = Set(fetch(descriptor).map { DiaryRules.nightDay(of: $0.start, calendar: calendar) })
        return days.count
    }

    // MARK: - Store

    /// The entries of `day`'s calendar date (`DiaryRules.dayKey`), the most
    /// recently changed first. Does not read `revision` (callers do).
    private func entries(onDayOf day: Date, calendar: Calendar) -> [DiaryEntry] {
        let key = DiaryRules.dayKey(of: day, calendar: calendar)
        let descriptor = FetchDescriptor<DiaryEntry>(
            predicate: #Predicate<DiaryEntry> { entry in entry.dayKey == key },
            sortBy: [SortDescriptor(\DiaryEntry.updated, order: .reverse)]
        )
        return fetch(descriptor)
    }

    private func fetch<Stored: PersistentModel>(_ descriptor: FetchDescriptor<Stored>) -> [Stored] {
        do {
            return try context.fetch(descriptor)
        } catch {
            TonaLog.app.error("diary could not be read: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    private func save() {
        do {
            try context.save()
        } catch {
            TonaLog.app.error("diary could not be saved: \(String(describing: error), privacy: .public)")
        }
        revision &+= 1
    }

    // MARK: - Opening

    private static func open(url: URL?, inMemory: Bool) -> (container: ModelContainer, fileURL: URL?, failed: Bool) {
        let schema = Schema([DiaryEntry.self, SoundNight.self])
        if inMemory {
            return (memoryContainer(schema), nil, false)
        }
        let file = url ?? defaultURL()
        if let container = fileContainer(at: file, schema: schema) {
            return (container, file, false)
        }
        return (memoryContainer(schema), nil, true)
    }

    private static func defaultURL() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: false)
    }

    /// The store at `file`, or nil when it cannot be opened. The file is only
    /// opened, never removed or replaced.
    private static func fileContainer(at file: URL, schema: Schema) -> ModelContainer? {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        } catch {
            TonaLog.app.error("diary folder could not be created: \(String(describing: error), privacy: .public)")
        }
        let configuration = ModelConfiguration(schema: schema, url: file, allowsSave: true, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            TonaLog.app.error("diary.store could not be opened; the diary runs in memory and the file is left as it is: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private static func memoryContainer(_ schema: Schema) -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // Only a schema SwiftData rejects fails in memory, and then every
            // test of the diary fails first. Nothing else is left to fall back to.
            TonaLog.app.fault("diary: the in-memory store could not be made: \(String(describing: error), privacy: .public)")
            fatalError("diary: the in-memory store could not be made: \(error)")
        }
    }
}

/// The diary's pure rules: the rating scale, the note's limit and the span of
/// "the last N days". No isolation, so views and tests use them freely.
enum DiaryRules {
    /// 1 is very hard today, 5 is good.
    static let ratingRange = 1...5
    /// Characters (as the listener sees them) a note may have.
    static let noteLimit = 500
    /// The longest span a period may cover, in days (100 years).
    static let longestPeriod = 36_500
    /// A night with sound runs from noon to noon: a start before this hour
    /// (the clock's, also on the days the clocks change) belongs to the
    /// evening before.
    static let nightStartHour = 12
    /// Two saved starts this close (seconds) are the same Somna session.
    static let sameStartTolerance: TimeInterval = 0.001

    /// The calendar date of `date` in `calendar`'s time zone as yyyymmdd
    /// (always Gregorian, whatever calendar the phone shows). The diary keeps
    /// a rated day by this key: the same date in every time zone, and keys
    /// sort as the dates do.
    static func dayKey(of date: Date, calendar: Calendar = .current) -> Int {
        let parts = gregorian(in: calendar).dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    /// The start of the date `key` (`dayKey`) in `calendar`'s time zone; nil
    /// when the key is not a date.
    static func date(ofKey key: Int, calendar: Calendar = .current) -> Date? {
        let parts = DateComponents(year: key / 10_000, month: key / 100 % 100, day: key % 100)
        return gregorian(in: calendar).date(from: parts)
    }

    /// The Gregorian calendar in `calendar`'s time zone.
    private static func gregorian(in calendar: Calendar) -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = calendar.timeZone
        return result
    }

    /// Noon (`nightStartHour`) on `date`'s calendar day.
    static func noon(of date: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        return calendar.date(bySettingHour: nightStartHour, minute: 0, second: 0, of: day)
            ?? day.addingTimeInterval(TimeInterval(nightStartHour) * 3_600)
    }

    /// The day a night with sound belongs to: the day of its evening. Somna
    /// started at 22:00 belongs to the same day, at 03:00 to the day before.
    static func nightDay(of start: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: start)
        guard start < noon(of: day, calendar: calendar) else { return day }
        return calendar.startOfDay(for: day.addingTimeInterval(-1))
    }

    static func clampedRating(_ rating: Int) -> Int {
        min(ratingRange.upperBound, max(ratingRange.lowerBound, rating))
    }

    /// The note as it is saved: without leading and trailing spaces and line
    /// breaks, and at most `noteLimit` characters.
    static func cleanedNote(_ note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > noteLimit else { return trimmed }
        return String(trimmed.prefix(noteLimit)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The last `lastDays` calendar days, today (`now`'s day) included: from
    /// the start of the first day up to (not including) the start of
    /// tomorrow. Nil when `lastDays` < 1.
    static func period(lastDays: Int, now: Date, calendar: Calendar = .current) -> (start: Date, end: Date)? {
        guard lastDays > 0 else { return nil }
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
        let back = min(lastDays, longestPeriod) - 1
        let start = calendar.date(byAdding: .day, value: -back, to: today) ?? .distantPast
        return (start, end)
    }
}
