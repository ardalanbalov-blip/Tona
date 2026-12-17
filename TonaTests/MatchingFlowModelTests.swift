import Foundation
import Testing
@testable import Tona

/// The matching flow's steps, choices and sound calls, recorded instead of
/// played: no audio hardware.
@MainActor
struct MatchingFlowModelTests {
    /// Records every call the model makes; the clock moves `clockStep`
    /// (one second) per reading, so no slider update waits for the throttle
    /// unless a test stops the clock.
    @MainActor
    final class Recorder {
        var starts = 0
        var updates: [ToneSignal] = []
        var stops = 0
        var previews: [TinnitusProfile] = []
        var previewStops = 0
        var saved: [TinnitusProfile] = []
        var outcomes: [MatchingFlowModel.Outcome] = []
        var startError: Error?
        var previewError: Error?
        var clock: TimeInterval = 800_000_000
        var clockStep: TimeInterval = 1

        var actions: MatchingFlowModel.Actions {
            MatchingFlowModel.Actions(
                startSound: {
                    self.starts += 1
                    if let error = self.startError { throw error }
                },
                updateSound: { self.updates.append($0) },
                stopSound: { self.stops += 1 },
                preview: { profile in
                    if let error = self.previewError { throw error }
                    self.previews.append(profile)
                },
                stopPreview: { self.previewStops += 1 },
                save: { self.saved.append($0) },
                count: { self.outcomes.append($0) },
                now: {
                    self.clock += self.clockStep
                    return Date(timeIntervalSinceReferenceDate: self.clock)
                })
        }
    }

    /// Whole 1/24-octave steps from the bottom of the range.
    private func isOnGrid(_ hz: Double) -> Bool {
        let steps = log2(hz / MatchingScale.minimumHz) * Double(MatchingScale.stepsPerOctave)
        return abs(steps - steps.rounded()) < 1e-6
    }

    private func isInRange(_ hz: Double) -> Bool {
        hz >= MatchingScale.minimumHz && hz <= MatchingScale.maximumHz
    }

    @Test func startsOneSessionQuietly() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        #expect(model.step == .find)
        #expect(model.levelDBFS == SoundSafety.matchingStartDBFS)
        #expect(model.levelDBFS == -70)
        model.begin()
        model.begin()
        #expect(recorder.starts == 1)
        #expect(recorder.outcomes == [.started])
        #expect(model.soundRunning)
        #expect(recorder.updates.first?.levelDBFS == -70)
        #expect(recorder.updates.count == 1)
    }

    @Test func matchingAgainStartsQuietFromTheLatestSound() {
        let recorder = Recorder()
        let latest = TinnitusProfile(kind: .noise, frequencyHz: 6_000, ear: .right, levelDBFS: -30)
        let model = MatchingFlowModel(startingFrom: latest, actions: recorder.actions)
        #expect(model.kind == .noise)
        #expect(model.ear == .right)
        #expect(isOnGrid(model.frequencyHz))
        #expect(model.levelDBFS == -70)
        let standard = MatchingFlowModel(startingFrom: TinnitusProfile.standard(), actions: recorder.actions)
        #expect(standard.kind == .tone)
        #expect(standard.ear == .both)
    }

    @Test func stepsWithTheOctaveCheck() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        #expect(model.kind == .tone)
        #expect(model.usesOctaveCheck)
        model.next()
        #expect(model.step == .octave)
        #expect(model.octaveChoices.count == 3)
        #expect(model.octaveChoices == model.octaveChoices.sorted())
        #expect(model.octavePick == model.frequencyHz)
        model.next()
        #expect(model.step == .level)
        model.back()
        #expect(model.step == .octave)
        model.back()
        #expect(model.step == .find)
        model.next()
        model.next()
        #expect(model.step == .level)
        // One session through every step: started once, never stopped.
        #expect(recorder.starts == 1)
        #expect(recorder.stops == 0)
    }

    @Test func hissSkipsTheOctaveCheck() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        let toneHz = model.frequencyHz
        model.setKind(.hiss)
        #expect(!model.showsFrequency)
        #expect(!model.usesOctaveCheck)
        #expect(recorder.updates.last?.kind == .hiss)
        #expect(recorder.updates.last?.frequencyHz == ToneGenerator.hissLowerEdgeHz)
        model.next()
        #expect(model.step == .level)
        model.back()
        #expect(model.step == .find)
        // Back to Ton: the chosen frequency was kept.
        model.setKind(.tone)
        #expect(model.frequencyHz == toneHz)
        #expect(recorder.starts == 1)
        #expect(recorder.stops == 0)
    }

    @Test func theHighNoteOffersHiss() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.setFrequencyPosition(1)
        #expect(model.showsHighNote)
        model.tryHiss()
        #expect(model.kind == .hiss)
        #expect(!model.showsHighNote)
        model.setKind(.tone)
        model.setFrequencyPosition(0)
        #expect(!model.showsHighNote)
    }

    @Test func thePickedOctaveIsKept() throws {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.next()
        let higher = try #require(model.octaveChoices.last)
        model.pickOctave(higher)
        #expect(model.octavePick == higher)
        #expect(recorder.updates.last?.frequencyHz == higher)
        model.next()
        #expect(model.step == .level)
        #expect(model.frequencyHz == higher)
        #expect(recorder.updates.last?.frequencyHz == higher)
    }

    @Test func soundsLikeMineSavesExactlyOneProfile() throws {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.setKind(.noise)
        model.stepFrequency(by: 2)
        model.setEar(.left)
        model.next()
        let lower = try #require(model.octaveChoices.first)
        model.pickOctave(lower)
        model.next()
        model.setLevel(-45)
        model.confirm()
        model.confirm()
        #expect(recorder.saved.count == 1)
        let profile = try #require(recorder.saved.first)
        #expect(profile.kind == .noise)
        #expect(profile.frequencyHz == lower)
        #expect(profile.ear == .left)
        #expect(profile.levelDBFS == -45)
        #expect(!profile.isStandard)
        #expect(model.savedProfile == profile)
        #expect(recorder.outcomes == [.started, .completed])
        #expect(model.step == .yourSound)
        // The matching session stops once, then Ditt ljud plays the saved profile.
        #expect(recorder.stops == 1)
        #expect(recorder.previews == [profile])
        #expect(model.previewStartedAt != nil)
        #expect(!model.didSkip)
        model.finish()
        #expect(recorder.previewStops == 1)
    }

    @Test func skipSavesNothingAndPlaysTheStandardSound() throws {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.setKind(.tone)
        model.setLevel(-40)
        model.next()
        model.skip()
        #expect(recorder.saved.isEmpty)
        #expect(model.savedProfile == nil)
        #expect(recorder.outcomes == [.started, .skipped])
        #expect(model.step == .yourSound)
        #expect(model.didSkip)
        let played = try #require(recorder.previews.first)
        #expect(recorder.previews.count == 1)
        #expect(played.isStandard)
        #expect(played.kind == TinnitusProfile.standard().kind)
        #expect(played.frequencyHz == TinnitusProfile.standardFrequencyHz)
        #expect(played.ear == .both)
        #expect(played.levelDBFS == TinnitusProfile.standardLevelDBFS)
        // Skipping again, or saving, does nothing more.
        model.skip()
        model.confirm()
        #expect(recorder.saved.isEmpty)
        #expect(recorder.outcomes == [.started, .skipped])
    }

    @Test func frequencyStaysOnTheGridAndInsideTheRange() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        #expect(isOnGrid(model.frequencyHz))
        for position in [0.0, 0.07, 0.13, 0.37, 0.5, 0.64, 0.81, 0.93] {
            model.setFrequencyPosition(position)
            #expect(isInRange(model.frequencyHz))
            #expect(isOnGrid(model.frequencyHz))
        }
        model.setFrequencyPosition(MatchingScale.position(forHz: 1_000))
        let before = model.frequencyHz
        model.stepFrequency(by: 1)
        #expect(isOnGrid(model.frequencyHz))
        #expect(abs(model.frequencyHz / before - pow(2, 1.0 / 24)) < 1e-9)
        model.stepFrequency(by: -1)
        #expect(abs(model.frequencyHz - before) < 1e-6)
        for _ in 0 ..< 400 { model.stepFrequency(by: -1) }
        #expect(abs(model.frequencyHz - MatchingScale.minimumHz) < 1e-6)
        #expect(!model.canStepDown)
        for _ in 0 ..< 400 { model.stepFrequency(by: 1) }
        #expect(isInRange(model.frequencyHz))
        #expect(!model.canStepUp)
        for signal in recorder.updates {
            #expect(isInRange(signal.frequencyHz))
        }
    }

    @Test func levelStaysInsideTheMatchingRange() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.setLevel(0)
        #expect(model.levelDBFS == SoundSafety.matchingLevelRange.upperBound)
        model.setLevel(-200)
        #expect(model.levelDBFS == SoundSafety.matchingLevelRange.lowerBound)
        model.setLevel(.nan)
        #expect(SoundSafety.matchingLevelRange.contains(model.levelDBFS))
        for signal in recorder.updates {
            #expect(SoundSafety.matchingLevelRange.contains(signal.levelDBFS))
        }
    }

    @Test func aFailedStartLetsTheListenerGoOn() {
        let recorder = Recorder()
        recorder.startError = SoundSessionError.noSafeOutput
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        #expect(!model.soundRunning)
        #expect(model.soundMessage == SoundSessionError.noSafeOutput.errorDescription)
        #expect(recorder.updates.isEmpty)
        model.next()
        #expect(model.step == .octave)
        // Started again on request, quiet again.
        recorder.startError = nil
        model.restartSound()
        #expect(recorder.starts == 2)
        #expect(model.soundRunning)
        #expect(model.soundMessage == nil)
        #expect(recorder.updates.last?.levelDBFS == -70)
        #expect(recorder.outcomes == [.started])
    }

    @Test func aSoundStoppedByIOSStartsAgainQuietly() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.setLevel(-50)
        model.soundEnded(message: nil)
        #expect(!model.soundRunning)
        #expect(model.soundMessage != nil)
        model.restartSound()
        #expect(recorder.starts == 2)
        #expect(model.levelDBFS == -70)
        #expect(recorder.updates.last?.levelDBFS == -70)
    }

    @Test func leavingOrTheBackgroundStopsTheMatchingSound() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.enterBackground()
        #expect(recorder.stops == 1)
        #expect(!model.soundRunning)
        let other = MatchingFlowModel(actions: recorder.actions)
        other.begin()
        other.cancel()
        #expect(recorder.stops == 2)
        #expect(recorder.saved.isEmpty)
    }

    @Test func aNewKindStartsQuietAgain() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.setFrequencyPosition(1)
        model.setLevel(-25)
        #expect(recorder.updates.last?.levelDBFS == -25)
        model.tryHiss()
        #expect(model.kind == .hiss)
        #expect(model.levelDBFS == -70)
        #expect(recorder.updates.last?.kind == .hiss)
        #expect(recorder.updates.last?.levelDBFS == -70)
        model.setLevel(-40)
        model.setKind(.noise)
        #expect(model.levelDBFS == -70)
        #expect(recorder.updates.last?.levelDBFS == -70)
    }

    @Test func nothingIsSavedUntilTheMatchingSoundHasPlayed() throws {
        let recorder = Recorder()
        recorder.startError = SoundSessionError.noSafeOutput
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        #expect(!model.heardSinceStart)
        model.next()
        model.next()
        #expect(model.step == .level)
        model.confirm()
        #expect(recorder.saved.isEmpty)
        #expect(model.step == .level)
        #expect(recorder.outcomes == [.started])
        // Started again, it plays, and the choice can be saved.
        recorder.startError = nil
        model.restartSound()
        #expect(model.heardSinceStart)
        model.confirm()
        #expect(recorder.saved.count == 1)
        #expect(model.step == .yourSound)
        #expect(recorder.outcomes == [.started, .completed])
    }

    @Test func aSoundThatPlayedAndThenStoppedCanStillBeSaved() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.next()
        model.next()
        model.soundEnded(message: nil)
        #expect(model.heardSinceStart)
        model.confirm()
        #expect(recorder.saved.count == 1)
    }

    @Test func aChangeMadeWhileTheSoundIsStoppedCannotBeSaved() throws {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.next()
        model.next()
        #expect(model.step == .level)
        model.soundEnded(message: nil)
        // Nothing plays the new level, so it was never heard.
        model.setLevel(-30)
        #expect(!model.heardSinceStart)
        model.confirm()
        #expect(recorder.saved.isEmpty)
        #expect(model.step == .level)
        // Started again (quiet again), it plays and can be saved.
        model.restartSound()
        #expect(model.heardSinceStart)
        model.confirm()
        let profile = try #require(recorder.saved.first)
        #expect(recorder.saved.count == 1)
        #expect(profile.levelDBFS == -70)
    }

    @Test func aSliderMoveCancelledByTheBackgroundCannotBeSaved() {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        // The clock stands still: the move waits for the throttle, then the app leaves.
        recorder.clockStep = 0
        model.next()
        model.next()
        #expect(model.step == .level)
        #expect(model.heardSinceStart)
        model.setLevel(-40)
        #expect(recorder.updates.count == 1)
        model.enterBackground()
        #expect(recorder.updates.last?.levelDBFS == -70)
        #expect(!model.heardSinceStart)
        model.confirm()
        #expect(recorder.saved.isEmpty)
    }

    @Test func octaveChoicesStayExactlyOnTheGrid() throws {
        // ×2 and ÷2 in floating point miss the grid by an ulp for some steps
        // (step 13 × 2 is not exactly step 37): every step that has both octaves.
        for gridStep in 24 ... 115 {
            for pickHigher in [false, true] {
                let recorder = Recorder()
                let model = MatchingFlowModel(actions: recorder.actions)
                model.begin()
                model.setFrequencyPosition(MatchingScale.position(forHz: MatchingScale.gridHz(step: gridStep)))
                #expect(model.frequencyHz == MatchingScale.gridHz(step: gridStep))
                model.next()
                #expect(model.step == .octave)
                for choice in model.octaveChoices {
                    #expect(MatchingScale.snapped(choice) == choice)
                }
                let pick = try #require(pickHigher ? model.octaveChoices.last : model.octaveChoices.first)
                model.pickOctave(pick)
                model.next()
                #expect(model.step == .level)
                #expect(MatchingScale.snapped(model.frequencyHz) == model.frequencyHz)
                #expect(model.frequencyHz == MatchingScale.gridHz(step: gridStep + (pickHigher ? 24 : -24)))
            }
        }
    }

    @Test func sliderMovesAreThrottledAndTheLastOneArrives() async throws {
        let recorder = Recorder()
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        #expect(recorder.updates.count == 1)
        // The clock stands still: every move now falls inside the throttle.
        recorder.clockStep = 0
        model.setLevel(-60)
        model.setLevel(-55)
        #expect(recorder.updates.count == 1)
        try await Task.sleep(for: .milliseconds(300))
        #expect(recorder.updates.count == 2)
        #expect(recorder.updates.last?.levelDBFS == -55)
        // A pending move is dropped when the app goes to the background.
        model.setLevel(-50)
        #expect(recorder.updates.count == 2)
        model.enterBackground()
        try await Task.sleep(for: .milliseconds(300))
        #expect(recorder.updates.count == 2)
        #expect(recorder.updates.last?.levelDBFS == -55)
    }

    @Test func frequencyTextUsesHzThenKHz() {
        let low = MatchingFlowModel.frequencyText(250)
        #expect(low.contains("250"))
        #expect(low.contains("Hz") && !low.contains("kHz"))
        let high = MatchingFlowModel.frequencyText(4_000)
        #expect(high.hasPrefix("4"))
        #expect(high.contains("kHz"))
        #expect(MatchingFlowModel.frequencyText(.nan).contains("kHz"))
    }

    @Test func aFailedPreviewShowsWhy() {
        let recorder = Recorder()
        recorder.previewError = SoundSessionError.locked
        let model = MatchingFlowModel(actions: recorder.actions)
        model.begin()
        model.skip()
        #expect(model.step == .yourSound)
        #expect(model.previewMessage == SoundSessionError.locked.errorDescription)
        #expect(model.previewStartedAt == nil)
        model.finish()
        #expect(recorder.previewStops == 0)
    }
}
