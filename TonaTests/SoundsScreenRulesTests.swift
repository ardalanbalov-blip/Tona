import Foundation
import Testing
@testable import Tona

/// The Ljud screen's order, collapsed rows and Följ rummet's modes.
struct SoundsScreenRulesTests {
    private func sound(_ background: BackgroundSound) -> NatureSound {
        NatureSound(source: .background(background))
    }

    private var backgrounds: [NatureSound] {
        BackgroundSound.allCases.map { sound($0) }
    }

    @Test func withoutARankingTheLibraryKeepsItsOrder() {
        let sounds = backgrounds
        #expect(SoundsScreenRules.ranked(sounds, fit: nil, range: .mid).map(\.id) == sounds.map(\.id))
    }

    @Test func aRankingPutsItsSoundsFirst() throws {
        let json = """
        {"version": 1, "ranges": {"mid": {"best": ["background.windySea"],
          "order": ["background.windySea", "background.heavyRain"]}}}
        """
        let fit = try PitchFit(data: Data(json.utf8))
        let sounds = backgrounds
        let ranked = SoundsScreenRules.ranked(sounds, fit: fit, range: .mid)
        #expect(ranked.prefix(2).map(\.id) == ["background.windySea", "background.heavyRain"])
        #expect(ranked.count == sounds.count)
        #expect(Set(ranked.map(\.id)) == Set(sounds.map(\.id)))
        // A range the file does not rank keeps the library's order.
        #expect(SoundsScreenRules.ranked(sounds, fit: fit, range: .low).map(\.id) == sounds.map(\.id))
    }

    @Test func collapsedShowsTheFirstRowsAndTheChosenSoundLast() throws {
        let sounds = backgrounds
        let chosen = try #require(sounds.last)
        let rows = SoundsScreenRules.visible(sounds, expanded: false, selectedID: chosen.id, limit: 3)
        #expect(rows.map(\.id) == sounds.prefix(3).map(\.id) + [chosen.id])
        // Chosen among the first rows, or nothing chosen: only the first rows.
        let first = SoundsScreenRules.visible(sounds, expanded: false, selectedID: sounds[1].id, limit: 3)
        #expect(first.map(\.id) == sounds.prefix(3).map(\.id))
        let none = SoundsScreenRules.visible(sounds, expanded: false, selectedID: nil, limit: 3)
        #expect(none.map(\.id) == sounds.prefix(3).map(\.id))
        // Expanded, or few enough: every sound.
        #expect(SoundsScreenRules.visible(sounds, expanded: true, selectedID: chosen.id, limit: 3).count == sounds.count)
        #expect(SoundsScreenRules.visible(sounds, expanded: false, selectedID: chosen.id).count == sounds.count)
    }

    @Test func theWholeLibraryCollapsesToTenPlusTheChosenSound() throws {
        let all = NatureSoundLibrary.all
        try #require(all.count > SoundsScreenRules.collapsedCount + 1)
        let chosen = all[SoundsScreenRules.collapsedCount + 1]
        let rows = SoundsScreenRules.visible(all, expanded: false, selectedID: chosen.id)
        #expect(rows.count == SoundsScreenRules.collapsedCount + 1)
        #expect(rows.last?.id == chosen.id)
        #expect(SoundsScreenRules.canExpand(all.count))
    }

    @Test func canExpandOnlyPastTheLimit() {
        #expect(!SoundsScreenRules.canExpand(SoundsScreenRules.collapsedCount))
        #expect(SoundsScreenRules.canExpand(SoundsScreenRules.collapsedCount + 1))
        #expect(SoundsScreenRules.canExpand(4, limit: 3))
        #expect(!SoundsScreenRules.canExpand(3, limit: 3))
    }

    @Test func anUnknownChoiceIsTheModesOwnSound() {
        #expect(SoundsScreenRules.selectedID(nil) == nil)
        #expect(SoundsScreenRules.selectedID("background.nothing") == nil)
        #expect(SoundsScreenRules.selectedID("background.rain") == "background.rain")
    }

    @Test func offModesKeepsKnownModesOnceInModeOrder() {
        let off = SoundsScreenRules.offModes(["x", "sleep", "sleep"], mode: .focus, follows: false)
        let expected = SoundMode.allCases.filter { $0 == .sleep || $0 == .focus }.map(\.rawValue)
        #expect(off == expected)
        #expect(SoundsScreenRules.offModes(off, mode: .sleep, follows: true) == [SoundMode.focus.rawValue])
        // Turning on a mode that was not off changes nothing else.
        #expect(SoundsScreenRules.offModes([], mode: .yourSound, follows: true).isEmpty)
        let all = SoundMode.allCases.reduce([String]()) { current, mode in
            SoundsScreenRules.offModes(current, mode: mode, follows: false)
        }
        #expect(all == SoundMode.allCases.map(\.rawValue))
    }
}
