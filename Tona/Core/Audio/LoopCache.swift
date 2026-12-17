import Foundation

/// Decoded nature loops, so a tap never waits for a decode (time from tap to
/// sound under 0.5 s). Decoding runs in a detached task off the main actor;
/// at most `capacity` loops are kept, the least recently used goes first. A
/// loop the renderer still plays stays alive through the renderer's own
/// reference after it leaves the cache. Main actor only.
@MainActor final class LoopCache {
    /// One decoded loop: the same sound decodes differently for Somna
    /// (`darker`) and for the phone's speaker. Build it with `key(for:darker:speaker:)`.
    struct Key: Hashable {
        var soundID: String
        var darker: Bool
        var speaker: Bool
    }

    /// Every mode's loop for the listener's choice (at most four) plus one.
    static let capacity = 5

    /// The key `sound` decodes under: `darker` changes only a long recording
    /// and `speaker` only a lab texture, so every other sound shares one decode.
    nonisolated static func key(for sound: NatureSound, darker: Bool, speaker: Bool) -> Key {
        Key(soundID: sound.id, darker: darker && sound.canBeDarker, speaker: speaker && sound.hasSpeakerCorrection)
    }

    /// Most recently used last.
    private var entries: [(key: Key, loop: RecordedMaskLoop)] = []
    private var inFlight: [Key: Task<DecodedLoop, Error>] = [:]

    init() {}

    var count: Int { entries.count }

    /// The decoded loop when it is ready; never decodes.
    func cached(_ key: Key) -> RecordedMaskLoop? {
        guard let index = entries.firstIndex(where: { $0.key == key }) else { return nil }
        let entry = entries.remove(at: index)
        entries.append(entry)
        return entry.loop
    }

    /// The loop, decoded off the main actor when it is not cached; nil when it
    /// cannot be read. Two requests for the same loop share one decode.
    func loop(for sound: NatureSound, darker: Bool, speaker: Bool) async -> RecordedMaskLoop? {
        let key = Self.key(for: sound, darker: darker, speaker: speaker)
        if let loop = cached(key) { return loop }
        let task: Task<DecodedLoop, Error>
        if let running = inFlight[key] {
            task = running
        } else {
            let rate = SoundSafety.sampleRate
            let keyDarker = key.darker
            let keySpeaker = key.speaker
            task = Task.detached(priority: .userInitiated) {
                try DecodedLoop(sound.load(outputRate: rate, darker: keyDarker, speaker: keySpeaker))
            }
            inFlight[key] = task
        }
        let result = await task.result
        inFlight[key] = nil
        switch result {
        case .success(let decoded):
            store(decoded.loop, for: key)
            return decoded.loop
        case .failure(let error):
            TonaLog.audio.error("nature sound \(key.soundID, privacy: .public) could not be decoded: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Starts decoding in the background; the result lands in the cache.
    func preload(_ sound: NatureSound, darker: Bool, speaker: Bool) {
        let key = Self.key(for: sound, darker: darker, speaker: speaker)
        guard cached(key) == nil, inFlight[key] == nil else { return }
        Task { @MainActor [weak self] in
            _ = await self?.loop(for: sound, darker: darker, speaker: speaker)
        }
    }

    private func store(_ loop: RecordedMaskLoop, for key: Key) {
        entries.removeAll { $0.key == key }
        entries.append((key: key, loop: loop))
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
    }
}

/// Carries one freshly decoded loop from the decode task to the main actor.
private final class DecodedLoop: @unchecked Sendable {
    let loop: RecordedMaskLoop
    init(_ loop: RecordedMaskLoop) { self.loop = loop }
}
