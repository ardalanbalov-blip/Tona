import Foundation
import SwiftData
import Testing
@testable import Tona

/// The spec: the diary survives a restart. Tests that use a file have their
/// own folder under the temporary directory and remove it; the others keep
/// the diary in memory. Days follow `Calendar.current`, as the store does.
@MainActor
struct DiaryStoreTests {
    private func makeFolder() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("DiaryStoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    /// 15 January 2027 plus `days`, at `hour` o'clock (noon unless said).
    private func day(_ days: Int, hour: Int = 12) throws -> Date {
        let calendar = Calendar.current
        let base = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: hour)))
        return try #require(calendar.date(byAdding: .day, value: days, to: base))
    }

    private func startOfDay(_ date: Date) -> Date {
        Calendar.current.startOfDay(for: date)
    }

    /// A Gregorian calendar in the time zone `identifier`.
    private func calendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return calendar
    }

    private func date(_ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    @Test func theDiarySurvivesARestart() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(DiaryStore.fileName)
        let evening = try day(0, hour: 21)
        let night = try day(0, hour: 22)

        do {
            let before = DiaryStore(url: url)
            #expect(!before.fellBackToMemory)
            #expect(before.fileURL == url)
            before.setRating(4, note: "Lugn kväll", on: evening)
            before.recordNight(start: night, duration: 3_600)
        }
        #expect(FileManager.default.fileExists(atPath: url.path))

        // A new store on the same file is the app after a restart.
        let after = DiaryStore(url: url)
        #expect(!after.fellBackToMemory)
        let entry = try #require(after.entry(on: evening))
        #expect(entry.rating == 4)
        #expect(entry.note == "Lugn kväll")
        #expect(entry.day == startOfDay(evening))
        #expect(after.entries(lastDays: 14, now: evening).count == 1)
        #expect(after.nights(lastDays: 14, now: evening) == 1)
    }

    @Test func oneEntryPerDayWithTheLastValues() throws {
        let store = DiaryStore(inMemory: true)
        let morning = try day(0, hour: 8)
        let evening = try day(0, hour: 20)

        store.setRating(2, note: "Morgon", on: morning)
        store.setRating(5, note: "Kväll", on: evening)

        let entries = store.entries(lastDays: 1, now: evening)
        #expect(entries.count == 1)
        #expect(entries.first?.rating == 5)
        #expect(entries.first?.note == "Kväll")
        #expect(store.entry(on: morning)?.rating == 5)
        let saved = try store.container.mainContext.fetch(FetchDescriptor<DiaryEntry>())
        #expect(saved.count == 1)
    }

    @Test func ratingsAreClampedToOneThroughFive() throws {
        let store = DiaryStore(inMemory: true)
        let first = try day(0)
        let second = try day(-1)
        let third = try day(-2)

        store.setRating(0, note: "", on: first)
        store.setRating(9, note: "", on: second)
        store.setRating(-3, note: "", on: third)

        #expect(store.entry(on: first)?.rating == 1)
        #expect(store.entry(on: second)?.rating == 5)
        #expect(store.entry(on: third)?.rating == 1)
    }

    @Test func notesAreTrimmedAndCapped() throws {
        let store = DiaryStore(inMemory: true)
        let today = try day(0)
        let yesterday = try day(-1)

        store.setRating(3, note: "  Hej\n", on: today)
        #expect(store.entry(on: today)?.note == "Hej")

        store.setRating(3, note: String(repeating: "a", count: 600), on: yesterday)
        #expect(store.entry(on: yesterday)?.note.count == DiaryRules.noteLimit)
        #expect(DiaryRules.noteLimit == 500)
    }

    @Test func entriesCoverTheLastDaysOldestFirst() throws {
        let store = DiaryStore(inMemory: true)
        let now = try day(0)
        // Saved out of order; +1 is tomorrow and never part of "the last N days".
        for (offset, rating) in [(0, 3), (-20, 1), (-13, 2), (1, 5), (-3, 4), (-14, 5)] {
            let date = try day(offset, hour: 9)
            store.setRating(rating, note: "", on: date)
        }

        let twoWeeks = store.entries(lastDays: 14, now: now)
        #expect(twoWeeks.map(\.rating) == [2, 4, 3])
        let expectedDays = try [day(-13), day(-3), day(0)].map { startOfDay($0) }
        #expect(twoWeeks.map(\.day) == expectedDays)
        #expect(store.entries(lastDays: 1, now: now).map(\.rating) == [3])
        #expect(store.entries(lastDays: 90, now: now).map(\.rating) == [1, 5, 2, 4, 3])
        #expect(store.entries(lastDays: 0, now: now).isEmpty)
        #expect(store.entries(lastDays: -5, now: now).isEmpty)
    }

    @Test func nightsCountDistinctDaysAndIgnoreBadDurations() throws {
        let store = DiaryStore(inMemory: true)
        let now = try day(0)
        let tonight = try day(0, hour: 22)
        let laterTonight = try day(0, hour: 23)
        let twoDaysAgo = try day(-2, hour: 22)
        let longAgo = try day(-20, hour: 22)
        let yesterday = try day(-1, hour: 22)
        store.recordNight(start: tonight, duration: 3_600)
        store.recordNight(start: laterTonight, duration: 1_800)   // the same day: one night
        store.recordNight(start: twoDaysAgo, duration: 7_200)
        store.recordNight(start: longAgo, duration: 3_600)        // outside 14 days, inside 90
        store.recordNight(start: yesterday, duration: -5)
        store.recordNight(start: yesterday, duration: .infinity)
        store.recordNight(start: yesterday, duration: .nan)

        #expect(store.nights(lastDays: 14, now: now) == 2)
        #expect(store.nights(lastDays: 90, now: now) == 3)
        #expect(store.nights(lastDays: 1, now: now) == 1)
        #expect(store.nights(lastDays: 0, now: now) == 0)
        let saved = try store.container.mainContext.fetch(FetchDescriptor<SoundNight>())
        #expect(saved.count == 4)
    }

    @Test func aNightAcrossMidnightCountsOnceOnItsEvening() throws {
        let store = DiaryStore(inMemory: true)
        let now = try day(0)
        let evening = try day(-1, hour: 23)
        let afterMidnight = try day(0, hour: 3)     // woke up and started Somna again
        store.recordNight(start: evening, duration: 1_800)
        store.recordNight(start: afterMidnight, duration: 1_800)

        #expect(store.nights(lastDays: 14, now: now) == 1)
        // The night belongs to yesterday's evening; tonight has not come yet.
        #expect(store.nights(lastDays: 1, now: now) == 0)
        #expect(store.nights(lastDays: 2, now: now) == 1)
        #expect(DiaryRules.nightDay(of: afterMidnight) == startOfDay(evening))
        #expect(DiaryRules.nightDay(of: evening) == startOfDay(evening))
    }

    /// Rated in Stockholm in the morning of 10 March, opened in London the
    /// same day: still 10 March's entry, never a second one, and the trend
    /// shows it on 10 March (Stockholm's midnight is 9 March in London).
    @Test func aDayRatedInOneTimeZoneIsTheSameDayInAnother() throws {
        let stockholm = try calendar("Europe/Stockholm")
        let london = try calendar("Europe/London")
        let store = DiaryStore(inMemory: true)
        let rated = try date(stockholm, 2027, 3, 10, hour: 9)
        store.setRating(4, note: "", on: rated, calendar: stockholm)

        let londonToday = london.startOfDay(for: rated)
        let londonYesterday = try date(london, 2027, 3, 9, hour: 12)
        #expect(DiaryRules.dayKey(of: rated, calendar: stockholm) == 20_270_310)
        #expect(DiaryRules.dayKey(of: stockholm.startOfDay(for: rated), calendar: london) == 20_270_309)
        #expect(store.entry(on: londonToday, calendar: london)?.rating == 4)
        #expect(store.entry(on: londonYesterday, calendar: london) == nil)

        store.setRating(3, note: "Landat", on: londonToday, calendar: london)
        let saved = try store.container.mainContext.fetch(FetchDescriptor<DiaryEntry>())
        #expect(saved.count == 1)
        #expect(saved.first?.rating == 3)
        #expect(saved.first?.note == "Landat")

        let trend = store.entries(lastDays: 2, now: londonToday, calendar: london)
        #expect(trend.count == 1)
        let shown = try #require(trend.first)
        #expect(DiaryRules.date(ofKey: shown.dayKey, calendar: london) == londonToday)
        #expect(store.entries(lastDays: 1, now: londonYesterday, calendar: london).isEmpty)
    }

    /// 9 and 10 March rated in Stockholm, then Dagbok's note saved after a
    /// move to London, as DiaryTodayCard saves it: through the draft's date
    /// (`date(ofKey:)`), it lands on 10 March and 9 March keeps its note. The
    /// card's old instant (Stockholm's midnight) is 9 March in London.
    @Test func aNoteSavedByItsDateAfterAMoveWestStaysOnThatDate() throws {
        let stockholm = try calendar("Europe/Stockholm")
        let london = try calendar("Europe/London")
        let store = DiaryStore(inMemory: true)
        let ninth = try date(stockholm, 2027, 3, 9)
        let tenth = try date(stockholm, 2027, 3, 10)
        store.setRating(3, note: "Sov dåligt", on: ninth, calendar: stockholm)
        store.setRating(4, note: "", on: tenth, calendar: stockholm)
        let draftDay = DiaryRules.dayKey(of: tenth, calendar: stockholm)
        #expect(draftDay == 20_270_310)
        #expect(DiaryRules.dayKey(of: tenth, calendar: london) == 20_270_309)

        let written = try #require(DiaryRules.date(ofKey: draftDay, calendar: london))
        let entry = try #require(store.entry(on: written, calendar: london))
        #expect(entry.rating == 4)
        store.setRating(entry.rating, note: "Bättre", on: written, calendar: london)

        #expect(store.entry(on: ninth, calendar: stockholm)?.note == "Sov dåligt")
        #expect(store.entry(on: tenth, calendar: stockholm)?.note == "Bättre")
        let saved = try store.container.mainContext.fetch(FetchDescriptor<DiaryEntry>())
        #expect(saved.count == 2)
    }

    /// Noon on the clock splits the nights, also on the days the clocks
    /// change (Sweden, 2027: forward on 28 March, back on 31 October).
    @Test func aNightBeginsAtNoonOnTheDaysTheClocksChange() throws {
        let stockholm = try calendar("Europe/Stockholm")
        let saturday = try date(stockholm, 2027, 3, 27)
        let springSunday = try date(stockholm, 2027, 3, 28)
        let napAfterNoon = try date(stockholm, 2027, 3, 28, hour: 12, minute: 30)
        let lateMorning = try date(stockholm, 2027, 3, 28, hour: 11, minute: 30)
        #expect(DiaryRules.nightDay(of: napAfterNoon, calendar: stockholm) == springSunday)
        #expect(DiaryRules.nightDay(of: lateMorning, calendar: stockholm) == saturday)

        let autumnSaturday = try date(stockholm, 2027, 10, 30)
        let autumnSunday = try date(stockholm, 2027, 10, 31)
        let autumnMorning = try date(stockholm, 2027, 10, 31, hour: 11, minute: 30)
        let autumnAfternoon = try date(stockholm, 2027, 10, 31, hour: 12, minute: 30)
        #expect(DiaryRules.nightDay(of: autumnMorning, calendar: stockholm) == autumnSaturday)
        #expect(DiaryRules.nightDay(of: autumnAfternoon, calendar: stockholm) == autumnSunday)

        let store = DiaryStore(inMemory: true)
        let saturdayEvening = try date(stockholm, 2027, 3, 27, hour: 22)
        store.recordNight(start: saturdayEvening, duration: 3_600)
        store.recordNight(start: napAfterNoon, duration: 1_200)
        #expect(store.nights(lastDays: 2, now: springSunday, calendar: stockholm) == 2)
        #expect(store.nights(lastDays: 1, now: springSunday, calendar: stockholm) == 1)
    }

    @Test func aNightSavedWhileItPlaysKeepsOneRowWithTheLongestLength() throws {
        let store = DiaryStore(inMemory: true)
        let now = try day(0)
        let start = try day(0, hour: 22)
        store.recordNight(start: start, duration: 600)      // ten minutes in
        store.recordNight(start: start, duration: 1_200)    // twenty minutes in
        store.recordNight(start: start, duration: 900)      // never shorter

        let saved = try store.container.mainContext.fetch(FetchDescriptor<SoundNight>())
        #expect(saved.count == 1)
        #expect(saved.first?.duration == 1_200)
        #expect(store.nights(lastDays: 1, now: now) == 1)
    }

    @Test func everySaveBumpsTheRevision() throws {
        let store = DiaryStore(inMemory: true)
        let today = try day(0)
        let start = store.revision

        store.setRating(3, note: "", on: today)
        #expect(store.revision == start + 1)
        store.recordNight(start: today, duration: 900)
        #expect(store.revision == start + 2)
        // Ignored: nothing is saved.
        store.recordNight(start: today, duration: -1)
        #expect(store.revision == start + 2)
    }

    @Test func inMemoryNeedsNoFile() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(DiaryStore.fileName)
        let today = try day(0)

        let tonight = try day(0, hour: 22)
        let store = DiaryStore(url: url, inMemory: true)
        store.setRating(3, note: "Anteckning", on: today)
        store.recordNight(start: tonight, duration: 3_600)

        #expect(store.entry(on: today)?.rating == 3)
        #expect(store.entry(on: today)?.note == "Anteckning")
        #expect(store.nights(lastDays: 1, now: today) == 1)
        #expect(store.fileURL == nil)
        #expect(!store.fellBackToMemory)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        // Another store in memory starts empty.
        #expect(DiaryStore(inMemory: true).entry(on: today) == nil)
    }

    /// Not part of the spec's list: a file SwiftData cannot open is left as it
    /// is, and the diary runs in memory. Expects SwiftData to throw (not trap)
    /// on a file that is not a store.
    @Test func aFileThatCannotBeOpenedIsLeftAsItIs() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(DiaryStore.fileName)
        let garbage = Data(String(repeating: "This is not a diary store. ", count: 64).utf8)
        try garbage.write(to: url)
        let today = try day(0)

        let store = DiaryStore(url: url)
        #expect(store.fellBackToMemory)
        #expect(store.fileURL == nil)
        store.setRating(2, note: "", on: today)
        #expect(store.entry(on: today)?.rating == 2)
        let after = try Data(contentsOf: url)
        #expect(after == garbage)
    }

    @Test func periodsAreTodayAndTheDaysBefore() throws {
        let now = try day(0, hour: 15)
        let firstDay = try startOfDay(day(-13))
        let tomorrow = try startOfDay(day(1))
        let period = try #require(DiaryRules.period(lastDays: 14, now: now))
        #expect(period.start == firstDay)
        #expect(period.end == tomorrow)
        let one = try #require(DiaryRules.period(lastDays: 1, now: now))
        #expect(one.start == startOfDay(now))
        #expect(one.end == tomorrow)
        // A tuple is not Equatable: compare a part of it.
        #expect(DiaryRules.period(lastDays: 0, now: now)?.start == nil)
        #expect(DiaryRules.clampedRating(0) == 1)
        #expect(DiaryRules.clampedRating(9) == 5)
        #expect(DiaryRules.clampedRating(3) == 3)
    }
}
