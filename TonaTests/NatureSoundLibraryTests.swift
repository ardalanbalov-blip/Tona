import Foundation
import Testing
@testable import Tona

struct NatureSoundLibraryTests {
    @Test func idsAreUniqueAndPrefixed() {
        let ids = NatureSoundLibrary.all.map(\.id)
        #expect(!ids.isEmpty)
        #expect(Set(ids).count == ids.count)
        for sound in NatureSoundLibrary.all {
            switch sound.source {
            case .background(let background):
                #expect(sound.id == "background." + background.rawValue)
            case .mask(let mask):
                #expect(sound.id == "mask." + mask.id)
            case .lab(let lab):
                #expect(sound.id == "lab." + lab.id)
            }
        }
    }

    @Test func catalogueHasTheBackgroundsTheLoopsAndOnlyLabTextures() {
        let all = NatureSoundLibrary.all
        let backgrounds = all.filter { if case .background = $0.source { return true } else { return false } }
        let masks = all.filter { if case .mask = $0.source { return true } else { return false } }
        let lab = all.compactMap { sound -> LabMaskSound? in
            if case .lab(let texture) = sound.source { return texture } else { return nil }
        }
        #expect(backgrounds.count == 7)
        #expect(masks.count == MaskSoundLibrary.all.count)
        #expect(!lab.isEmpty)
        #expect(lab.allSatisfy { !$0.isEvent })
        #expect(lab.count == LabMaskSoundLibrary.available.filter { !$0.isEvent }.count)
    }

    @Test func defaultsExistAndAreSteady() {
        for mode in SoundMode.allCases {
            let sound = NatureSoundLibrary.defaultSound(for: mode)
            #expect(sound.isSteady)
            #expect(NatureSoundLibrary.sound(id: sound.id) == sound)
            if case .background(let background) = sound.source {
                #expect(background.url != nil)
            } else {
                Issue.record("the default for \(mode.rawValue) is not a long recording")
            }
        }
        #expect(NatureSoundLibrary.defaultSound(for: .yourSound).id == "background.rain")
        #expect(NatureSoundLibrary.defaultSound(for: .ringingNow).id == "background.rain")
        #expect(NatureSoundLibrary.defaultSound(for: .sleep).id == "background.heavyRain")
    }

    @Test func focusDefaultIsSteadyAndFocusOffersOnlySteadySounds() {
        let focus = NatureSoundLibrary.defaultSound(for: .focus)
        #expect(focus.id == "background.lightRain")
        #expect(focus.isSteady)
        #expect(NatureSoundLibrary.choices(for: .focus).allSatisfy { $0.isSteady })
        #expect(NatureSoundLibrary.choices(for: .yourSound).count == NatureSoundLibrary.all.count)
        // A saved choice Fokus does not offer falls back to its default.
        #expect(NatureSoundLibrary.sound(id: "background.jungleRain", for: .focus) == focus)
        #expect(NatureSoundLibrary.sound(id: "background.jungleRain", for: .sleep).id == "background.jungleRain")
        #expect(NatureSoundLibrary.sound(id: "unknown", for: .sleep) == NatureSoundLibrary.defaultSound(for: .sleep))
    }

    @Test func ringingNowOffersOnlySteadySoundsAndSleepOnlyLongRecordings() throws {
        #expect(NatureSoundLibrary.choices(for: .ringingNow).allSatisfy { $0.isSteady })
        #expect(NatureSoundLibrary.sound(id: "background.jungleRain", for: .ringingNow)
            == NatureSoundLibrary.defaultSound(for: .ringingNow))
        let sleepChoices = NatureSoundLibrary.choices(for: .sleep)
        #expect(!sleepChoices.isEmpty)
        #expect(sleepChoices.allSatisfy { $0.canBeDarker })
        // Somna makes its sound darker, which only a long recording can be: a
        // chosen loop or lab texture falls back to Somna's default there.
        let found = NatureSoundLibrary.all.first { !$0.canBeDarker }
        let loop = try #require(found)
        #expect(NatureSoundLibrary.sound(id: loop.id, for: .sleep) == NatureSoundLibrary.defaultSound(for: .sleep))
        #expect(NatureSoundLibrary.sound(id: loop.id, for: .yourSound) == loop)
        for mode in SoundMode.allCases {
            #expect(NatureSoundLibrary.offers(NatureSoundLibrary.defaultSound(for: mode), in: mode))
        }
    }

    @Test @MainActor func decodesAreSharedWhereDarkerOrSpeakerChangeNothing() throws {
        let rain = NatureSoundLibrary.defaultSound(for: .yourSound)
        #expect(LoopCache.key(for: rain, darker: true, speaker: true)
            == LoopCache.Key(soundID: rain.id, darker: true, speaker: false))
        let foundMask = NatureSoundLibrary.all.first { if case .mask = $0.source { return true } else { return false } }
        let mask = try #require(foundMask)
        #expect(LoopCache.key(for: mask, darker: true, speaker: true)
            == LoopCache.Key(soundID: mask.id, darker: false, speaker: false))
        let foundLab = NatureSoundLibrary.all.first { if case .lab = $0.source { return true } else { return false } }
        let lab = try #require(foundLab)
        #expect(LoopCache.key(for: lab, darker: true, speaker: true)
            == LoopCache.Key(soundID: lab.id, darker: false, speaker: true))
        #expect(LoopCache.key(for: lab, darker: false, speaker: false)
            == LoopCache.Key(soundID: lab.id, darker: false, speaker: false))
    }

    @Test func birdsInsectsAndEventsAreNotSteady() {
        #expect(!NatureSound(source: .background(.jungleRain)).isSteady)
        #expect(!NatureSound(source: .background(.nightForest)).isSteady)
        for sound in NatureSoundLibrary.all {
            if case .lab(let lab) = sound.source, lab.maybeTrigger {
                #expect(!sound.isSteady)
            }
        }
    }

    @Test func everyIDParsesBack() {
        for sound in NatureSoundLibrary.all {
            #expect(NatureSoundLibrary.sound(id: sound.id) == sound)
            #expect(!sound.title.isEmpty)
        }
        #expect(NatureSoundLibrary.sound(id: nil) == nil)
        #expect(NatureSoundLibrary.sound(id: "") == nil)
        #expect(NatureSoundLibrary.sound(id: "rain") == nil)
        #expect(NatureSoundLibrary.sound(id: "background.") == nil)
        if let event = LabMaskSoundLibrary.all.first(where: \.isEvent) {
            #expect(NatureSoundLibrary.sound(id: event.choiceID) == nil)
        }
    }

    @Test func followRoomCanBeTurnedOffPerMode() {
        let standard = SoundSettings()
        #expect(SoundMode.allCases.allSatisfy { standard.followsRoom(in: $0) })
        var sleepOff = SoundSettings()
        sleepOff.followRoomOffModes = [SoundMode.sleep.rawValue]
        let sleepOffSettings = sleepOff
        #expect(!sleepOffSettings.followsRoom(in: .sleep))
        #expect(sleepOffSettings.followsRoom(in: .focus))
        var allOff = SoundSettings()
        allOff.followRoom = false
        let allOffSettings = allOff
        #expect(SoundMode.allCases.allSatisfy { !allOffSettings.followsRoom(in: $0) })
    }
}
