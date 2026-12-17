import Foundation
import Testing
@testable import Tona

struct PitchFitTests {
    private static let json = """
    {
      "version": 1,
      "about": "fields PitchFit does not read are ignored",
      "ranges": {
        "low": {
          "best": ["background.heavyRain"],
          "order": ["background.heavyRain", "background.rain", "background.forestRain"],
          "excluded": [{"id": "lab.165331", "reason": "one-shot"}]
        },
        "mid": {
          "best": ["background.windySea", "background.lightRain"],
          "order": ["background.windySea", "background.lightRain", "background.rain"]
        }
      }
    }
    """

    private func makeFit() throws -> PitchFit {
        try PitchFit(data: Data(Self.json.utf8))
    }

    private func sound(_ background: BackgroundSound) -> NatureSound {
        NatureSound(source: .background(background))
    }

    @Test func decodesWhatItNeeds() throws {
        let fit = try makeFit()
        #expect(fit.version == 1)
        #expect(Set(fit.ranges.keys) == ["low", "mid"])
        #expect(fit.ranges["low"]?.excluded?.map(\.id) == ["lab.165331"])
        #expect(fit.ranges["mid"]?.excluded?.count == nil)
    }

    @Test func rankedPutsKnownIdsInFileOrderAndUnknownLastInTheirOrder() throws {
        let fit = try makeFit()
        let sounds = [sound(.rain), sound(.lightRain), sound(.heavyRain), sound(.windySea), sound(.forestRain),
                      sound(.nightForest)]
        let low = fit.ranked(sounds, for: .low).map(\.id)
        #expect(low == ["background.heavyRain", "background.rain", "background.forestRain",
                        "background.lightRain", "background.windySea", "background.nightForest"])
        let mid = fit.ranked(sounds, for: .mid).map(\.id)
        #expect(mid == ["background.windySea", "background.lightRain", "background.rain",
                        "background.heavyRain", "background.forestRain", "background.nightForest"])
    }

    @Test func aRangeTheFileLacksKeepsTheOriginalOrder() throws {
        let fit = try makeFit()
        let sounds = [sound(.windySea), sound(.rain), sound(.heavyRain)]
        #expect(fit.ranked(sounds, for: .high).map(\.id) == sounds.map(\.id))
        #expect(fit.ranked([], for: .low).isEmpty)
    }

    @Test func rankedKeepsEverySoundOnce() throws {
        let fit = try makeFit()
        let sounds = BackgroundSound.allCases.map { sound($0) }
        for range in PitchRange.allCases {
            let ranked = fit.ranked(sounds, for: range)
            #expect(ranked.count == sounds.count)
            #expect(Set(ranked.map(\.id)) == Set(sounds.map(\.id)))
        }
    }

    @Test func isBestFollowsTheBestList() throws {
        let fit = try makeFit()
        #expect(fit.isBest("background.heavyRain", for: .low))
        #expect(!fit.isBest("background.rain", for: .low))
        #expect(!fit.isBest("background.heavyRain", for: .mid))
        #expect(fit.isBest("background.lightRain", for: .mid))
        #expect(!fit.isBest("background.heavyRain", for: .high))
        #expect(!fit.isBest("no.such.sound", for: .low))
    }

    /// Sus is saved at its lower edge (4 kHz) but is broadband from there up:
    /// the library ranks it as a high pitch. Ton and Brus follow their frequency.
    @Test func aHissProfileCountsAsAHighPitch() {
        let hiss = TinnitusProfile(kind: .hiss, frequencyHz: ToneGenerator.hissLowerEdgeHz, ear: .both, levelDBFS: -50)
        #expect(hiss.pitchRange == .high)
        let tone = TinnitusProfile(kind: .tone, frequencyHz: 4_000, ear: .both, levelDBFS: -50)
        #expect(tone.pitchRange == .mid)
        let noise = TinnitusProfile(kind: .noise, frequencyHz: 1_000, ear: .left, levelDBFS: -50)
        #expect(noise.pitchRange == .low)
        #expect(TinnitusProfile.standard().pitchRange == .mid)
    }

    @Test func brokenDataThrows() {
        #expect(throws: (any Error).self) { try PitchFit(data: Data("{\"version\": 1}".utf8)) }
        #expect(throws: (any Error).self) { try PitchFit(data: Data("not json".utf8)) }
    }

    /// The bundled file (make_pitch_fit.py) ranks every sound the library offers, in every range.
    @Test func bundledFileRanksTheWholeLibrary() throws {
        let fit = try #require(PitchFit.load())
        #expect(fit.version >= 1)
        let ids = NatureSoundLibrary.all.map(\.id)
        #expect(!ids.isEmpty)
        for range in PitchRange.allCases {
            let ranking = try #require(fit.ranges[range.rawValue])
            #expect(Set(ranking.order).isSuperset(of: ids))
            let best = ranking.best ?? []
            #expect(!best.isEmpty)
            #expect(Array(ranking.order.prefix(best.count)) == best)
            #expect(best.allSatisfy { fit.isBest($0, for: range) })
            let ranked = fit.ranked(NatureSoundLibrary.all, for: range).map(\.id)
            #expect(Array(ranked.prefix(best.count)) == best)
        }
    }
}
