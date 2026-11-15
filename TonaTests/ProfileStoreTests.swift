import Foundation
import Testing
@testable import Tona

/// The spec: the profile survives a restart. Each test uses its own folder
/// under the temporary directory and removes it.
@MainActor
struct ProfileStoreTests {
    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ProfileStoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    private func profile(_ kind: ToneKind, _ hz: Double, _ ear: Ear, _ level: Double,
                         seconds: TimeInterval) -> TinnitusProfile {
        TinnitusProfile(kind: kind, frequencyHz: hz, ear: ear, levelDBFS: level,
                        date: Date(timeIntervalSince1970: 1_800_000_000 + seconds))
    }

    @Test func aProfileSurvivesARestart() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = profile(.tone, 6_000, .left, -42, seconds: 0)
        let second = profile(.hiss, 9_500, .both, -55.5, seconds: 60)

        let before = ProfileStore(directory: directory)
        #expect(before.profiles.isEmpty)
        before.add(first)
        before.add(second)
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent(ProfileStore.fileName).path))

        // A new store on the same folder is the app after a restart.
        let after = ProfileStore(directory: directory)
        #expect(after.profiles == [first, second])
        #expect(after.profiles == before.profiles)
        #expect(after.latest == second)
        #expect(after.current == second)
    }

    @Test func matchingAgainKeepsTheOldProfiles() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileStore(directory: directory)
        let old = profile(.noise, 3_000, .right, -50, seconds: 0)
        let new = profile(.tone, 4_000, .right, -48, seconds: 86_400)
        store.add(old)
        store.add(new)
        #expect(store.profiles.map(\.id) == [old.id, new.id])
        #expect(store.latest?.id == new.id)

        let reloaded = ProfileStore(directory: directory)
        #expect(reloaded.profiles.map(\.id) == [old.id, new.id])
    }

    /// The files a store copied aside because it could not read them in full.
    private func asideFiles(in directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(ProfileStore.unreadablePrefix) }
    }

    /// One profile as the file stores it (sorted keys, ISO 8601 date).
    private func entry(id: UUID = UUID(), kind: String, hz: Int, ear: String, level: Int, date: String,
                       standard: Bool = false) -> String {
        "{\"date\": \"\(date)\", \"ear\": \"\(ear)\", \"frequencyHz\": \(hz), \"id\": \"\(id.uuidString)\", "
            + "\"isStandard\": \(standard), \"kind\": \"\(kind)\", \"levelDBFS\": \(level)}"
    }

    @Test func aCorruptFileIsCopiedAsideNotOverwritten() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(ProfileStore.fileName)
        let garbage = Data("{ not a list of profiles".utf8)
        try garbage.write(to: file)

        let store = ProfileStore(directory: directory)
        #expect(store.profiles.isEmpty)
        #expect(store.latest == nil)
        #expect(store.current.isStandard)
        // Reading never rewrites the file.
        let untouched = try Data(contentsOf: file)
        #expect(untouched == garbage)

        let match = profile(.tone, 5_000, .both, -45, seconds: 0)
        store.add(match)
        #expect(ProfileStore(directory: directory).profiles == [match])
        // The unreadable file is kept under another name, unchanged.
        let aside = try asideFiles(in: directory)
        #expect(aside.count == 1)
        let moved = try Data(contentsOf: try #require(aside.first))
        #expect(moved == garbage)

        // Only once: the next add writes over its own readable file.
        let later = profile(.noise, 3_000, .left, -50, seconds: 60)
        store.add(later)
        let stillAside = try asideFiles(in: directory)
        #expect(stillAside.count == 1)
        #expect(ProfileStore(directory: directory).profiles == [match, later])
    }

    @Test func oneUnreadableProfileHidesOnlyItself() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(ProfileStore.fileName)
        let good = profile(.noise, 3_000, .left, -50, seconds: 0)
        // The second entry has a kind this version does not know.
        let text = "[" + entry(id: good.id, kind: "noise", hz: 3_000, ear: "left", level: -50,
                                date: "2027-01-15T08:00:00Z") + ", "
            + entry(kind: "buzz", hz: 5_000, ear: "both", level: -40, date: "2027-01-15T08:01:00Z") + "]"
        try Data(text.utf8).write(to: file)

        let store = ProfileStore(directory: directory)
        #expect(store.profiles == [good])

        let next = profile(.tone, 6_000, .right, -45, seconds: 120)
        store.add(next)
        #expect(ProfileStore(directory: directory).profiles == [good, next])
        // The whole old file, the unreadable entry with it, is kept aside.
        let aside = try asideFiles(in: directory)
        #expect(aside.count == 1)
        let moved = try Data(contentsOf: try #require(aside.first))
        #expect(moved == Data(text.utf8))
    }

    @Test func standardProfilesInTheFileAreIgnored() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(ProfileStore.fileName)
        let real = profile(.tone, 6_000, .left, -42, seconds: 0)
        let text = "[" + entry(kind: "noise", hz: 4_000, ear: "both", level: -50, date: "2027-01-14T08:00:00Z",
                                standard: true) + ", "
            + entry(id: real.id, kind: "tone", hz: 6_000, ear: "left", level: -42, date: "2027-01-15T08:00:00Z") + "]"
        try Data(text.utf8).write(to: file)

        let store = ProfileStore(directory: directory)
        #expect(store.profiles == [real])
        #expect(store.latest == real)
        // A standard entry is not unreadable: nothing is copied aside.
        store.add(profile(.hiss, 8_000, .both, -55, seconds: 60))
        let aside = try asideFiles(in: directory)
        #expect(aside.isEmpty)
    }

    @Test func datesAreStoredAsISO8601() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileStore(directory: directory)
        store.add(profile(.tone, 6_000, .left, -42, seconds: 0))
        let data = try Data(contentsOf: directory.appendingPathComponent(ProfileStore.fileName))
        let list = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        #expect((list?.first?["date"] as? String) == "2027-01-15T08:00:00Z")
    }

    @Test func standardProfilesAreNeverSaved() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileStore(directory: directory)
        store.add(.standard())
        #expect(store.profiles.isEmpty)
        #expect(store.latest == nil)
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(ProfileStore.fileName).path))

        let match = profile(.noise, 2_500, .left, -60, seconds: 0)
        store.add(match)
        store.add(.standard())
        #expect(ProfileStore(directory: directory).profiles == [match])
    }

    @Test func currentFallsBackToTheStandardProfile() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileStore(directory: directory)
        let standard = store.current
        #expect(standard.isStandard)
        #expect(standard.kind == TinnitusProfile.standard().kind)
        #expect(standard.frequencyHz == TinnitusProfile.standardFrequencyHz)
        #expect(standard.levelDBFS == TinnitusProfile.standardLevelDBFS)
        #expect(standard.ear == .both)

        let match = profile(.hiss, 8_000, .right, -52, seconds: 0)
        store.add(match)
        #expect(store.current == match)
        #expect(!store.current.isStandard)
    }

    @Test func addingTheSameProfileTwiceSavesItOnce() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileStore(directory: directory)
        let match = profile(.tone, 7_000, .both, -40, seconds: 0)
        store.add(match)
        store.add(match)
        #expect(store.profiles.count == 1)
        #expect(ProfileStore(directory: directory).profiles.count == 1)
    }

    @Test func savedValuesAreSanitizedAndDatesKeepWholeSeconds() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileStore(directory: directory)
        let wild = TinnitusProfile(kind: .tone, frequencyHz: 99_000, ear: .left, levelDBFS: .nan,
                                   date: Date(timeIntervalSince1970: 1_800_000_000.75))
        store.add(wild)
        let saved = store.latest
        #expect(saved?.frequencyHz == ToneGenerator.maximumHz)
        #expect(saved?.levelDBFS == TinnitusProfile.standardLevelDBFS)
        #expect(saved?.date == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(ProfileStore(directory: directory).latest == saved)
    }
}
