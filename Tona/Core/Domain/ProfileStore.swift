import Foundation
import Observation

/// The listener's saved matchings, oldest first, in one local JSON file
/// (`profiles.json` in Application Support/Tona). Matcha om adds a new
/// profile and keeps the old ones for the trend. Nothing here leaves the
/// phone.
///
/// The broad standard profile (matching skipped) is never saved, so `latest`
/// is always the newest real match and `current` falls back to the standard
/// profile until there is one. Each saved profile is read on its own, so one
/// that cannot be read hides only itself. A file that cannot be read in full
/// is never lost: the next `add` first copies it aside
/// (`profiles.unreadable-<seconds>.json` in the same folder) and then writes
/// the profiles that could be read, plus the new one, over it atomically. If
/// that write fails, the old file is still in place.
@MainActor @Observable final class ProfileStore {
    static let fileName = "profiles.json"
    /// The folder under Application Support.
    static let directoryName = "Tona"
    /// The start of the name a file that could not be read in full is copied to.
    static let unreadablePrefix = "profiles.unreadable-"

    /// Oldest first, in the order they were added.
    private(set) var profiles: [TinnitusProfile]

    /// The newest saved profile; nil until the listener has matched.
    var latest: TinnitusProfile? { profiles.last }

    /// What Tona plays: the newest match, or the standard profile.
    var current: TinnitusProfile { latest ?? .standard() }

    /// The listener has a saved match.
    var hasMatch: Bool { latest != nil }

    /// The folder that holds `profiles.json`.
    let directory: URL
    /// `profiles.json` itself.
    let fileURL: URL
    /// The file on disk could not be read in full: the next save copies it
    /// aside before it writes.
    @ObservationIgnored private var keepAside = false

    /// `directory` nil: Application Support/Tona, created when the first
    /// profile is saved. Tests pass a folder of their own.
    init(directory: URL? = nil) {
        let folder = directory ?? ProfileStore.defaultDirectory()
        let file = folder.appendingPathComponent(ProfileStore.fileName, isDirectory: false)
        let saved = ProfileStore.read(from: file)
        self.directory = folder
        fileURL = file
        profiles = saved.profiles
        keepAside = saved.unreadable
    }

    /// Appends `profile` and saves the whole list atomically. A standard
    /// profile is ignored (it is what Tona plays without a match), and so is
    /// a profile whose id is already saved (a double tap). The values are
    /// sanitized and the date is kept to whole seconds, as the file stores it.
    func add(_ profile: TinnitusProfile) {
        guard !profile.isStandard else { return }
        guard !profiles.contains(where: { $0.id == profile.id }) else { return }
        var value = profile.sanitized
        value.date = Self.wholeSeconds(value.date)
        profiles.append(value)
        save()
    }

    // MARK: - File

    private static func defaultDirectory() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent(directoryName, isDirectory: true)
    }

    /// One element of the file: nil when it cannot be read (a damaged entry,
    /// or a kind or ear this version does not know), so it hides only itself.
    private struct LossyProfile: Decodable {
        let value: TinnitusProfile?

        init(from decoder: Decoder) throws {
            value = try? TinnitusProfile(from: decoder)
        }
    }

    /// The profiles that could be read, and whether anything in the file
    /// could not (then the file is kept aside before the next save).
    private static func read(from url: URL) -> (profiles: [TinnitusProfile], unreadable: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else { return ([], false) }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try decoder().decode([LossyProfile].self, from: data)
            let readable = decoded.compactMap(\.value)
            let unreadable = readable.count != decoded.count
            if unreadable {
                TonaLog.app.error("profiles.json: \(decoded.count - readable.count, privacy: .public) saved profiles could not be read")
            }
            return (readable.filter { !$0.isStandard }.map(\.sanitized), unreadable)
        } catch {
            // Left on disk untouched; the next add copies it aside first.
            TonaLog.app.error("profiles.json could not be read; no saved profiles are used: \(String(describing: error), privacy: .public)")
            return ([], true)
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if keepAside {
                // Not copied: nothing is written, so the old file survives;
                // the new profile stays in memory and the next add tries again.
                // Copied, the old file stays in place until the atomic write
                // below replaces it, so a failed write loses nothing either.
                guard copyUnreadableFileAside() else { return }
                keepAside = false
            }
            let data = try Self.encoder().encode(profiles)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            TonaLog.app.error("profiles.json could not be written: \(String(describing: error), privacy: .public)")
        }
    }

    /// Keeps a copy of the file that could not be read in full, under a new
    /// name in the same folder, so the save that follows never destroys it.
    /// False when the copy could not be made.
    private func copyUnreadableFileAside() -> Bool {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return true }
        let seconds = Int(Date().timeIntervalSince1970)
        let aside = directory.appendingPathComponent("\(Self.unreadablePrefix)\(seconds).json", isDirectory: false)
        do {
            try FileManager.default.copyItem(at: fileURL, to: aside)
            return true
        } catch {
            TonaLog.app.error("profiles.json could not be copied aside: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// ISO 8601 in the file has whole seconds; the profile in memory keeps
    /// the same date, so a reloaded profile equals the one that was added.
    private static func wholeSeconds(_ date: Date) -> Date {
        let seconds = date.timeIntervalSince1970
        guard seconds.isFinite else { return Date(timeIntervalSince1970: 0) }
        return Date(timeIntervalSince1970: seconds.rounded(.down))
    }
}
