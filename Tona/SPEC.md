# Tona — product scope (version 1.0)

Native Swift/SwiftUI iPhone app by Enovira AB, iOS 18.0 minimum
(`project.yml`), iPhone only. Bundle id `com.enovira.tona`; in the App Store
"Tona: ljud vid tinnitus". Tona gives sound that makes tinnitus easier to live
with: the user matches their tone, then plays a sound built around it.

This page is the scope of 1.0 from the owner's build spec (2026-11-15) and the
build contract. It is the target, not a description of finished code. Every
section gives its status:

- **Unbuilt (Mx)**: the milestone that builds it. Until a milestone's code is
  compiled and tried on a phone it stays unbuilt, even when the code exists.
- **Written, unbuilt (Mx)**: the code (and its unit tests) exists, but it has
  never been compiled, its tests have never run, and it has never played on a
  phone.
- Change a section's status in the same commit that changes the code.

Nothing in Tona has been compiled or run on a phone yet (2026-11-15).

| Milestone | Content | Status |
| --- | --- | --- |
| M0 Grund | Copies from Misoki adapted to compile on their own, an empty app that starts, `project.yml`, the local checks, the release chain, docs | Written, unbuilt |
| M1 Ljud | Sound engine: generator, noise band, mixer, limiter, nature sounds, sleep-timer logic, microphone level meter, `SoundSession` | Written, unbuilt (no screen uses it yet; untested on a device) |
| M2 Matchning och Hem | Onboarding, tone matching with octave check, profiles, Hem, Ljud, Mer | Unbuilt |
| M3 Sömn och dagbok | Somna timer, speaker mode, diary, widget, Live Activity, controls, Siri | Unbuilt |
| M4 Betalning och butik | Tona Plus, paywall, six languages complete, store texts, privacy label | Unbuilt |
| M5 Test | TestFlight with 10–20 people who have tinnitus (owner) | Not started |

## Out of scope for 1.0

No account and no server, no notched music, no CBT exercises and no sound
recognition of any kind. No Apple Watch, no Android. The microphone is in 1.0,
but only to measure the room's level.

## First run

Status: unbuilt (M2; the paywall M4).

The first run reaches the paywall in under three minutes, and the user has
already heard their own sound by then.

1. **Välkommen.** Two screens: what the app does, and that headphones give
   the best match. The microphone is asked for here, with the explanation that
   it only measures the room's sound level. A user who says no gets everything
   except Följ rummet.
2. **Hitta din ton.** Tone matching (below). The button is "Det här liknar
   mitt". It can be skipped; then a broad standard sound is used.
3. **Ditt ljud.** The app plays the user's sound at once for 20 seconds.
4. **Paywall** (M4).
5. **Hem.**

The onboarding and Om appen carry three texts: Tona does not replace care;
new, one-sided or pulsing tinnitus and sudden hearing loss should be examined
by healthcare; keep the sound at a comfortable level.

## Screens

Status: unbuilt (M2; Dagbok M3).

| Tab | Content |
| --- | --- |
| Hem | A large play/pause button for Ditt ljud, the three modes below it (Det tjuter nu, Somna, Fokus) and the volume slider |
| Ljud | The library, ordered by how well each sound fits the user's pitch range; the noise band's strength (Styrka); natural spatial sound (Naturlig rymd); Följ rummet on or off |
| Dagbok | How is it today, 1 to 5, an optional note, the trend over 14 and 90 days, and the number of nights with sound (M3) |
| Mer | Matcha om, Språk, subscription, Integritet, Om appen |

## Modes

Status: logic written, unbuilt (M1: `SoundMode`, `SoundSession`); screens
unbuilt (M2); timer UI and the speaker setting unbuilt (M3).

`SoundMode`: Ditt ljud (`yourSound`), Det tjuter nu (`ringingNow`), Somna
(`sleep`), Fokus (`focus`).

| Mode | Sound | Time | Notes |
| --- | --- | --- | --- |
| Ditt ljud | Nature sound plus noise band at the saved settings | Until stopped | The big button on Hem |
| Det tjuter nu | Noise band 3 dB stronger, a calm nature sound | 10 minutes, can be extended | Starts with one tap, also from the lock screen |
| Somna | Darker sound, noise band 4 dB weaker | 15, 30, 45 or 60 minutes or the whole night | Fades out over the last five minutes; works on the phone speaker |
| Fokus | Steady sounds only (no birds, no sudden events) | Until stopped | Mixes with other audio such as Apple Music, as in Misoki |

Changing sound or mode crossfades without clicks. Nothing starts or changes
without a ramp.

As written in M1: the mode's band offset is added to Styrka and the sum stays
within Styrka's range (−18…0 dB), so Det tjuter nu is 3 dB stronger unless
Styrka is already at 0 dB, and never above the matched level. A mode change
while sound plays crossfades on the running engine (1.5 s); the engine
restarts only when the microphone must start or stop (Följ rummet off for the
new mode) or when Naturlig rymd must come or go. A start that replaces sound
still playing on another graph (tone matching, a restart or a stop fading
out) fades that sound out over 20 ms first. Det tjuter nu plays only steady
sounds, like Fokus (its "calm nature sound"); a chosen sound that is not
steady gives way to rain. Somna plays only the long recordings, which it can
make darker (a 2.5 kHz soft cutoff); a chosen loop or lab texture gives way
to heavy rain. Det tjuter nu's timer fades only over its last 30 seconds, so
the sound does not fall away in the middle of its ten minutes.

## Tone matching

Status: generator written, unbuilt (M1: `ToneGenerator`, `SoundSession`
matching, `TinnitusProfile`); the flow and its screens unbuilt (M2).

1. The frequency slider runs from 250 Hz to 14 kHz on a logarithmic scale,
   with fine steps of 1/24 octave.
2. Three kinds: pure tone, narrow-band noise (one third of an octave) and
   hiss (broadband noise from 4 kHz up; for hiss the slider moves the lower
   edge).
3. The sound starts quiet (−70 dBFS RMS) and the user raises it (as written
   in M1, the first level after the matching starts plays at most −70 dBFS
   RMS, whatever the screen asks for). The
   matching level stays within −80…−20 dBFS RMS, and nothing ever leaves Tona
   louder than the limiter allows, whatever the sliders say.
4. Octave check: after the frequency is chosen, the app plays the choice and
   one octave below and above, and the user picks the closest. Octave
   confusion is the most common error in self-matching.
5. Above 12 kHz a line says that headphones and hearing vary there, and hiss
   is offered as an alternative.
6. Ear: left, right or both.
7. The result is saved as a `TinnitusProfile` (kind, frequency, ear, level,
   date). Matcha om adds a new profile; the old ones stay for the trend.
   Skipping uses the standard profile: noise, 4 kHz, both ears, −50 dBFS.

## Ditt ljud (the sound)

Status: written, unbuilt, untested on a device (M1: `ShapedNoiseLayer`,
`NoiseBand`, `NatureSound`, `NatureSoundLibrary`, `SoundRenderer`,
`SoundSession`); the Ljud screen unbuilt (M2).

1. Two layers: a nature sound (`RecordedMaskLoop`, from Misoki) and a noise
   band (`ShapedNoiseLayer`) centred on the profile's frequency, one octave
   wide by default (0.5–2 octaves).
2. By default the band sits 6 dB below the level the user matched, just
   under the tinnitus, not over it. Styrka moves it within −18…0 dB of the
   matched level. No single layer is asked for more than −18 dBFS RMS.
3. Nature sounds use Misoki's prepared levels (about −32 dBFS RMS for the
   backgrounds) and the same trim range, −30 to +6 dB.
4. When the match was in one ear, the noise band is panned there; the nature
   sound stays stereo. Naturlig rymd is then off (as written in M1): it renders
   the whole stereo sound around the head and would carry the band to both
   ears.
5. Hiss profiles centre the band half an octave above the matched edge.

### Library

Misoki's sound library, unchanged (sources and licences in
`docs/third-party/MaskingSounds-NOTICE.txt` and
`Resources/Soundscapes/Lab/CREDITS.txt`):

- 7 backgrounds (Mixkit; the licence must be confirmed for Tona before
  release),
- 18 six-second mask loops (CC0),
- the sound lab's 60 textures (CC0). The lab's 17 short events ship in the
  bundle but are not offered.

The library is ranked per pitch range (`PitchRange`: Lågt tonläge under
2 kHz, Medelhögt tonläge 2–6 kHz, Högt tonläge above; "tonläge" in the names
because a bare "Högt" is the volume slider's "loud") by how much steady energy
each sound has in that band. Fokus and Det tjuter nu offer only the sounds marked
steady (`NatureSound.isSteady`); Somna offers only the long recordings. The
ranking is computed once, offline, by `Scripts/make_pitch_fit.py` into
`Resources/Soundscapes/pitch_fit.json` (M2), like Misoki's `fit.json`.

## Följ rummet

Status: written, unbuilt, untested on a device (M1: `RoomLevelTap`,
`AmbientLevelMeter`, `FollowRoomRule`, `TonaAudioEngine`); the switches
unbuilt (M2).

1. `AmbientLevelMeter` measures the room in 10 ms blocks and takes the median
   over three seconds, so a slamming door does not move the sound.
2. When the room gets quieter, Ditt ljud rises slowly; when it gets louder,
   it falls (0.5 dB of sound per dB of room). The change is at most 1 dB per
   second and stays within a range the user sets (±2…10 dB, default ±6).
3. Tona's own sound must not count as room. With headphones that is no
   problem. On the phone speaker the two cannot be told apart, so Tona turns
   Följ rummet off in speaker mode, and the screen says so.
4. The output ceiling always applies, even when the meter wants to raise.
5. In Somna, Följ rummet keeps the microphone on all night. That shows the
   orange dot and costs battery, so it can be turned off per mode.
6. Route and external microphone follow Misoki's logic (built-in microphone
   unless an external wired or USB microphone is connected; never the
   Bluetooth headset microphone). If the microphone drops out, the sound
   continues at the last level. Without microphone permission Tona plays
   without the meter.
7. As written in M1: the first full three-second window is the reference.
   The microphone opens only on a start in the foreground. A start in the
   background (Siri, a widget) plays without the microphone at Följ rummet
   offset 0; a restart or resume in the background keeps the last offset.
   The meter never waits above the headroom under the output ceiling: when
   Styrka or the nature level leaves room again, the sound climbs from where
   it is at 1 dB per second, and a noisier room lowers it at once. A smaller
   range takes effect at once. The room gain rises slowly and falls within
   about 10 ms, so a layer raised in the same move never passes the ceiling.
   A line out counts as speakers here (it may feed speakers in the room).

Levels are digital (dBFS), not sound pressure (dB SPL).

## Sleep timer and speaker

Status: logic written, unbuilt (M1: `SleepTimer`, `SleepDuration`, the
session's timer, interruption resume and headphone wait); UI and the speaker
setting unbuilt (M3). Untested on a device.

The timer fades the sound over its last five minutes (or half the time, if
shorter; Det tjuter nu over its last 30 seconds) and ends at exactly zero,
then stops. It can be extended. Somna can
play through the phone speaker when no headphones are connected (on by
default, can be turned off). Interruptions (calls, alarms) resume when iOS
allows; headphones removed pause the sound, and it resumes if they return
within two minutes.

## Diary

Status: unbuilt (M3).

A daily rating from 1 to 5 with an optional note, the trend over 14 and
90 days, and the number of nights with sound (counted from Somna sessions).
SwiftData and Swift Charts, on the phone only. The diary is health data in
the GDPR sense even when it stays local.

## Widgets, Live Activity and Siri

Status: unbuilt (M3).

A Live Activity while sound plays, a lock-screen widget, a control, and App
Intents with App Shortcuts, so Det tjuter nu starts with one tap without
opening the app. They all go through `SoundSession`.

## Tona Plus

Status: unbuilt (M4).

A hard paywall after tone matching, no free tier. Both plans have a four-day
free trial as an introductory offer; the yearly plan is preselected. Lös in
kod and Återställ köp as in Misoki.

| Product | Price (start point) |
| --- | --- |
| `com.enovira.tona.plus.monthly` | 79 kr, 5.99 USD |
| `com.enovira.tona.plus.yearly` | 599 kr, 49.99 USD |

Own subscription group under Enovira, separate from Misoki's. Family Sharing
off. Free access for testers through offer codes. Access comes from verified
`Transaction.currentEntitlements`, so billing grace keeps access and refunded
purchases never unlock: Misoki's logic unchanged, with the products as a
parameter. The app counts locally how many users complete the matching; the
count never leaves the phone.

## Languages

Status: unbuilt (M0 catalogs, complete in M4). Every text in the M0 and M1
code has all six languages in `Localizable.xcstrings`.

Swedish (source and key), English, German, Dutch, Spanish and French from day
one. Mer › Språk chooses the app's language (the phone's, or one of the six),
applied from the next start (`AppLanguage`, copied from Misoki).

## Privacy

Status: unbuilt (rules apply from M0).

Nothing leaves the phone in 1.0: no account, no server, no analytics and no
crash SDK. Profiles and the diary are stored on the phone only. The
microphone measures the room's sound level; its sound is never played,
recorded, stored or sent, and no recording or upload code is in the app. The
App Store privacy label can therefore say Data Not Collected. Crash reports
come from Apple's own reports, which the user chooses to share and which
appear in App Store Connect. The only background mode is `audio`.

The microphone usage text says exactly this in one sentence, because Apple
reviews that the text matches what the app does.

## Wording

Tona is sold as sound and wellbeing, not as treatment. Software intended to
treat or relieve a disease can count as a medical device in the EU, and the
line is drawn by what is claimed, in the app, the store and ads. The owner
reviews the store text against the medical-device rules before launch.

| Write (Skriv) | Never write (Skriv inte) |
| --- | --- |
| Ljud som gör tinnitus lättare att leva med (sound that makes tinnitus easier to live with) | Behandlar eller botar tinnitus (treats or cures tinnitus) |
| Hjälper dig somna när det tjuter (helps you fall asleep when it rings) | Minskar din tinnitus (reduces your tinnitus) |
| Anpassat efter hur din tinnitus låter (adapted to how your tinnitus sounds) | Kliniskt bevisad terapi (clinically proven therapy) |
| Följ hur du mår över tid (follow how you feel over time) | Ställer diagnos eller mäter din hörsel (diagnoses or measures your hearing) |

## Operation targets

Measured by the owner on a phone; none is verified.

| Requirement | Target | How it is measured |
| --- | --- | --- |
| Tap to sound | Under 0.5 seconds | On a phone, loops decoded before start |
| Night with a locked screen | 8 hours without interruption | On a phone, with and without headphones |
| Interruptions | Resumes after calls, alarms and a headphone change | Device walk-through |
| Changing sound or mode | Crossfade without clicks | Listening, and a unit test of the ramp |
| Memory | Measured for the longest loop; a ceiling is set after | Instruments |
| Battery | Measured over a night; a target is set after | On a phone |

Unit tests without a cloud build: the generator's frequency within 1 % of the
request, no invalid values in the output, continuous ramps, the timer fade
ends at zero, profiles and the diary survive a restart. M1 wrote the sound
tests (`ToneGeneratorTests`, `ShapedNoiseLayerTests`, `SoundRendererTests`,
`SleepTimerTests`, `NatureSoundLibraryTests`, `FollowRoomRuleTests`,
`SoundSessionRulesTests`); none has run yet.

Digital level limits say nothing about the sound pressure at the ear, and
green tests in a simulator prove neither sound quality nor endurance in the
background.
