import AVFoundation
import Foundation
import Testing
@testable import Tona

struct SoundSessionRulesTests {
    // MARK: Nature sound for a mode

    @Test func noOrUnknownChoicePlaysTheModesDefault() {
        for mode in SoundMode.allCases {
            let standard = NatureSoundLibrary.defaultSound(for: mode).id
            #expect(SoundSessionRules.natureSound(for: mode, chosenID: nil).id == standard)
            #expect(SoundSessionRules.natureSound(for: mode, chosenID: "").id == standard)
            #expect(SoundSessionRules.natureSound(for: mode, chosenID: "background.noSuchSound").id == standard)
        }
    }

    @Test func aSteadyLongRecordingPlaysInEveryMode() throws {
        let found = NatureSoundLibrary.all.first { $0.isSteady && $0.canBeDarker }
        let steady = try #require(found)
        for mode in SoundMode.allCases {
            #expect(SoundSessionRules.natureSound(for: mode, chosenID: steady.id).id == steady.id)
        }
    }

    @Test func focusAndRingingNowReplaceAnUnsteadyChoiceWithASteadyDefault() throws {
        let found = NatureSoundLibrary.all.first { !$0.isSteady && $0.canBeDarker }
        let unsteady = try #require(found)
        for mode in [SoundMode.focus, .ringingNow] {
            #expect(mode.steadyOnly)
            let played = SoundSessionRules.natureSound(for: mode, chosenID: unsteady.id)
            #expect(played.id == NatureSoundLibrary.defaultSound(for: mode).id)
            #expect(played.isSteady)
        }
        for mode in SoundMode.allCases where !mode.steadyOnly {
            #expect(SoundSessionRules.natureSound(for: mode, chosenID: unsteady.id).id == unsteady.id)
        }
    }

    @Test func sleepReplacesALoopWithItsDarkerDefault() throws {
        let found = NatureSoundLibrary.all.first { $0.isSteady && !$0.canBeDarker }
        let loop = try #require(found)
        #expect(SoundSessionRules.natureSound(for: .sleep, chosenID: loop.id).id
            == NatureSoundLibrary.defaultSound(for: .sleep).id)
        #expect(SoundSessionRules.natureSound(for: .yourSound, chosenID: loop.id).id == loop.id)
        #expect(SoundSessionRules.natureSound(for: .focus, chosenID: loop.id).id == loop.id)
    }

    // MARK: Naturlig rymd

    @Test func spatialOnlyOnHeadphonesForBothEars() {
        #expect(SoundSessionRules.spatial(setting: true, onSpeaker: false, matching: false, ear: .both))
        #expect(!SoundSessionRules.spatial(setting: false, onSpeaker: false, matching: false, ear: .both))
        #expect(!SoundSessionRules.spatial(setting: true, onSpeaker: true, matching: false, ear: .both))
        #expect(!SoundSessionRules.spatial(setting: true, onSpeaker: false, matching: true, ear: .both))
        // A band panned to one ear stays there: the spatial stage would spread it to both.
        #expect(!SoundSessionRules.spatial(setting: true, onSpeaker: false, matching: false, ear: .left))
        #expect(!SoundSessionRules.spatial(setting: true, onSpeaker: false, matching: false, ear: .right))
    }

    // MARK: Band offset

    @Test func bandOffsetAddsTheModesOffset() {
        #expect(SoundSessionRules.bandOffsetDB(settingsOffsetDB: -6, mode: .yourSound) == -6)
        #expect(SoundSessionRules.bandOffsetDB(settingsOffsetDB: -6, mode: .focus) == -6)
        #expect(SoundSessionRules.bandOffsetDB(settingsOffsetDB: -6, mode: .ringingNow) == -3)
        #expect(SoundSessionRules.bandOffsetDB(settingsOffsetDB: -6, mode: .sleep) == -10)
    }

    @Test func bandOffsetStaysInsideItsRange() {
        let range = SoundSettings.bandOffsetRange
        // Det tjuter nu never lifts the band above the matched level, Somna never below the floor.
        #expect(SoundSessionRules.bandOffsetDB(settingsOffsetDB: 0, mode: .ringingNow) == range.upperBound)
        #expect(SoundSessionRules.bandOffsetDB(settingsOffsetDB: -18, mode: .sleep) == range.lowerBound)
        for mode in SoundMode.allCases {
            for offset in stride(from: -40.0, through: 20, by: 1.5) {
                #expect(range.contains(SoundSessionRules.bandOffsetDB(settingsOffsetDB: offset, mode: mode)))
            }
            #expect(range.contains(SoundSessionRules.bandOffsetDB(settingsOffsetDB: .nan, mode: mode)))
            #expect(range.contains(SoundSessionRules.bandOffsetDB(settingsOffsetDB: .infinity, mode: mode)))
        }
    }

    // MARK: Headroom for Följ rummet

    @Test func headroomIsTheDistanceFromTheLoudestLayerToTheCeiling() {
        let ceiling = SoundSafety.layerCeilingDBFS
        #expect(SoundSessionRules.headroomDB(layerLevelsDBFS: [ceiling - 12]) == 12)
        #expect(SoundSessionRules.headroomDB(layerLevelsDBFS: [ceiling - 12, ceiling - 6]) == 6)
        #expect(SoundSessionRules.headroomDB(layerLevelsDBFS: [ceiling]) == 0)
        #expect(SoundSessionRules.headroomDB(layerLevelsDBFS: [.nan, ceiling - 8]) == 8)
        #expect(SoundSessionRules.headroomDB(layerLevelsDBFS: []) == ceiling + 100)
        #expect(SoundSessionRules.natureLevelDBFS(levelDB: -8) == SoundSessionRules.naturePreparedDBFS - 8)
    }

    @Test func roomOffsetIsLimitedByHeadroomAndTheRenderersRange() {
        #expect(SoundSessionRules.clampedRoomOffset(5, headroomDB: 12) == 5)
        #expect(SoundSessionRules.clampedRoomOffset(8, headroomDB: 4) == 4)
        #expect(SoundSessionRules.clampedRoomOffset(6, headroomDB: 0) == 0)
        #expect(SoundSessionRules.clampedRoomOffset(-5, headroomDB: 0) == -5)
        #expect(SoundSessionRules.clampedRoomOffset(-20, headroomDB: 12) == SoundSessionRules.roomOffsetRange.lowerBound)
        #expect(SoundSessionRules.clampedRoomOffset(30, headroomDB: 100) == SoundSessionRules.roomOffsetRange.upperBound)
        #expect(SoundSessionRules.clampedRoomOffset(.nan, headroomDB: 12) == 0)
        #expect(SoundSessionRules.clampedRoomOffset(5, headroomDB: .nan) == 0)
    }

    @Test func roomOffsetNeverLiftsALayerAboveTheCeiling() {
        let natureTop = SoundSessionRules.natureLevelDBFS(levelDB: SoundSettings.natureLevelRange.upperBound)
        for band in stride(from: -60.0, through: SoundSafety.layerCeilingDBFS, by: 3) {
            let headroom = SoundSessionRules.headroomDB(layerLevelsDBFS: [band, natureTop])
            for offset in stride(from: -15.0, through: 15, by: 1.5) {
                let applied = SoundSessionRules.clampedRoomOffset(offset, headroomDB: headroom)
                #expect(max(band, natureTop) + applied <= SoundSafety.layerCeilingDBFS + 1e-9)
                #expect(SoundSessionRules.roomOffsetRange.contains(applied))
            }
        }
    }

    // MARK: Microphone

    @Test func microphoneStartsOnlyWithEverythingInPlace() {
        for follows in [false, true] {
            for allowed in [false, true] {
                for headphones in [false, true] {
                    for foreground in [false, true] {
                        let meters = SoundSessionRules.meters(followsRoom: follows, microphoneAllowed: allowed,
                                                              headphones: headphones, foreground: foreground)
                        #expect(meters == (follows && allowed && headphones && foreground))
                    }
                }
            }
        }
        // The phone's speaker would measure Tona itself; a background start never opens the microphone.
        #expect(!SoundSessionRules.meters(followsRoom: true, microphoneAllowed: true, headphones: false, foreground: true))
        #expect(!SoundSessionRules.meters(followsRoom: true, microphoneAllowed: true, headphones: true, foreground: false))
    }

    @Test func meteringNeedsHeadphonesNotALineOut() {
        #expect(TonaAudioEngine.isMeterSafe([.headphones]))
        #expect(TonaAudioEngine.isMeterSafe([.bluetoothA2DP]))
        #expect(TonaAudioEngine.isMeterSafe([.bluetoothLE]))
        #expect(TonaAudioEngine.isMeterSafe([.usbAudio]))
        // A line out may feed speakers in the room: the meter would hear Tona.
        #expect(!TonaAudioEngine.isMeterSafe([.lineOut]))
        #expect(!TonaAudioEngine.isMeterSafe([.headphones, .lineOut]))
        #expect(!TonaAudioEngine.isMeterSafe([.builtInSpeaker]))
        #expect(!TonaAudioEngine.isMeterSafe([]))
    }
}
