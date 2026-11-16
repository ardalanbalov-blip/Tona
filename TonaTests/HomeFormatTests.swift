import Foundation
import Testing
@testable import Tona

/// Hem's texts with logic: the clock, the pitch and the profile line. The
/// pitch is compared with `MatchingFlowModel.frequencyText`, since the
/// number style follows the listener's language.
struct HomeFormatTests {
    @Test func clockRoundsUpAndShowsHoursOnlyFromAnHour() {
        #expect(HomeFormat.clock(0) == "0:00")
        #expect(HomeFormat.clock(0.2) == "0:01")
        #expect(HomeFormat.clock(59) == "0:59")
        #expect(HomeFormat.clock(59.2) == "1:00")
        #expect(HomeFormat.clock(600) == "10:00")
        #expect(HomeFormat.clock(3_599) == "59:59")
        #expect(HomeFormat.clock(3_600) == "1:00:00")
        #expect(HomeFormat.clock(3_725) == "1:02:05")
    }

    @Test func clockShowsZeroForNoTimeAndStopsAtItsLongest() {
        #expect(HomeFormat.clock(-5) == "0:00")
        #expect(HomeFormat.clock(.nan) == "0:00")
        #expect(HomeFormat.clock(.infinity) == "0:00")
        #expect(HomeFormat.clock(1e9) == "99:59:59")
        #expect(HomeFormat.clock(HomeFormat.longestClockSeconds) == "99:59:59")
    }

    @Test func frequencyIsWrittenAsTheMatchingScreenWritesIt() {
        for hz in [250.0, 1_000, 4_000, 4_123, 12_300] {
            #expect(HomeFormat.frequency(hz) == MatchingFlowModel.frequencyText(hz))
        }
        #expect(HomeFormat.frequency(0) == "")
        #expect(HomeFormat.frequency(-100) == "")
        #expect(HomeFormat.frequency(.nan) == "")
        #expect(HomeFormat.frequency(.infinity) == "")
    }

    @Test func hissIsWrittenFromItsLowerEdgeUp() {
        let edge = MatchingFlowModel.frequencyText(ToneGenerator.hissLowerEdgeHz)
        // Saved under 4 kHz, Sus still plays from 4 kHz.
        let low = TinnitusProfile(kind: .hiss, frequencyHz: 2_000, ear: .both, levelDBFS: -50)
        #expect(HomeFormat.pitch(low).contains(edge))
        #expect(HomeFormat.pitch(low) != edge)
        let high = TinnitusProfile(kind: .hiss, frequencyHz: 8_000, ear: .both, levelDBFS: -50)
        #expect(HomeFormat.pitch(high).contains(MatchingFlowModel.frequencyText(8_000)))
        let tone = TinnitusProfile(kind: .tone, frequencyHz: 6_000, ear: .left, levelDBFS: -50)
        #expect(HomeFormat.pitch(tone) == MatchingFlowModel.frequencyText(6_000))
    }

    @Test func profileDetailsJoinKindPitchAndEar() {
        let profile = TinnitusProfile(kind: .noise, frequencyHz: 4_000, ear: .right, levelDBFS: -50)
        let parts = [profile.kind.title, HomeFormat.pitch(profile), HomeFormat.ear(.right)]
        #expect(HomeFormat.profileDetails(profile) == parts.joined(separator: " · "))
        #expect(HomeFormat.profileDetails(profile, separator: ", ") == parts.joined(separator: ", "))
        // No pitch to show: the part is left out, not shown empty.
        let broken = TinnitusProfile(kind: .tone, frequencyHz: .nan, ear: .both, levelDBFS: -50)
        #expect(HomeFormat.profileDetails(broken) == [broken.kind.title, HomeFormat.ear(.both)].joined(separator: " · "))
    }

    @Test func fiveMinuteFadeLineOnlyWhenTheTimerFadesThatLong() {
        let start = Date(timeIntervalSince1970: 0)
        for choice in SleepDuration.sleepChoices {
            guard let seconds = choice.seconds else { continue }
            let timer = SleepTimer(start: start, duration: seconds, fadeSeconds: SoundMode.sleep.timerFadeSeconds)
            #expect(HomeFormat.fadesOverLastFiveMinutes(timer), "\(choice.id)")
        }
        // A Somna resumed with four minutes left fades over two.
        let short = SleepTimer(start: start, duration: 240, fadeSeconds: SoundMode.sleep.timerFadeSeconds)
        #expect(!HomeFormat.fadesOverLastFiveMinutes(short))
    }
}
