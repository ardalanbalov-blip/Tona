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

First compile, 2026-12-15 (GitHub Actions, Xcode 26.6, the test gate
`tona-tests.yml`): the unsigned Release build for iPhone (app and widget
extension) compiles, and the unit tests pass in the simulator (222 Swift
Testing tests and 7 XCTest tests). Nothing has been signed, uploaded or run
on a phone yet, so every "unbuilt" status below still stands: read it as
"compiles, unit tests pass, untested on a device".

| Milestone | Content | Status |
| --- | --- | --- |
| M0 Grund | Copies from Misoki adapted to compile on their own, an empty app that starts, `project.yml`, the local checks, the release chain, docs | Written, unbuilt |
| M1 Ljud | Sound engine: generator, noise band, mixer, limiter, nature sounds, sleep-timer logic, microphone level meter, `SoundSession` | Written, unbuilt (untested on a device) |
| M2 Matchning och Hem | Onboarding, tone matching with octave check, profiles, Hem, Ljud, Mer | Written, unbuilt (untested on a device) |
| M3 Sömn och dagbok | Somna timer, speaker mode, diary, widget, Live Activity, controls, Siri | Written, unbuilt (untested on a device) |
| M4 Betalning och butik | Tona Plus, paywall, six languages complete, store texts, privacy label | Written, unbuilt (untested on a device; nothing set up in App Store Connect) |
| M5 Test | TestFlight with 10–20 people who have tinnitus (owner) | Not started |

## Out of scope for 1.0

No account and no server, no notched music, no CBT exercises and no sound
recognition of any kind. No Apple Watch, no Android. The microphone is in 1.0,
but only to measure the room's level.

## First run

Status: written, unbuilt, untested on a device (M2: `RootView`, `FirstRun`,
`OnboardingView`, `MatchingFlowView`; M4: the paywall, `PaywallView`).

The first run reaches the paywall in under three minutes, and the user has
already heard their own sound by then.

1. **Välkommen.** Two screens: what the app does, and that headphones give
   the best match. The microphone is asked for here, with the explanation that
   it only measures the room's sound level. A user who says no gets everything
   except Följ rummet.
2. **Hitta din ton.** Tone matching (below). The button is "Det här liknar
   mitt". It can be skipped; then a broad standard sound is used.
3. **Ditt ljud.** The app plays the user's sound at once for 20 seconds.
4. **Paywall** (M4, see Tona Plus).
5. **Hem.**

The onboarding and Om appen carry three texts: Tona does not replace care;
new, one-sided or pulsing tinnitus and sudden hearing loss should be examined
by healthcare; keep the sound at a comfortable level.

As written in M2:

- `RootView` shows the first run while `tona.firstrun.done` (`FirstRun.key`)
  is absent: `OnboardingView`, then `MatchingFlowView(isFirstRun: true)`.
  The key is set when the matching flow ends (after Ditt ljud), and the tabs
  follow, under the paywall without Tona Plus (M4). The step is not saved,
  so a first run closed half-way starts again from the welcome page.
- `OnboardingView` has two pages and, only while iOS has never asked, a third
  for the microphone. Page 1: what Tona does and the three texts. Page 2:
  headphones give the best match, with a chip that shows live whether
  headphones are connected; the phone speaker works too. Page 3: the
  microphone only measures the room's level, and without it everything works
  except Följ rummet. Its main button, "Fortsätt" (beside "Tillbaka"), shows
  iOS's own question and continues whatever the answer (App Review 5.1.1(iv): no "Tillåt" and no
  "Inte nu" before the system question). This is one page more than the
  build spec's two.
- In the first run the matching flow has "Hoppa över" and no way back to the
  welcome pages. Ditt ljud plays for 20 seconds at full level (it fades only
  over its last 3 seconds, `SoundSession.previewFadeSeconds`); "Fortsätt"
  appears when it ends, or at once when it could not play.

## Screens

Status: written, unbuilt, untested on a device (M2: `HomeView`, `SoundsView`,
`MoreView` and its pages; M3: Dagbok, `DiaryView`, Somna's length on Hem and
the phone's speaker on Ljud; M4: Mer › Abonnemang, `TonaPlusSection`).

| Tab | Content |
| --- | --- |
| Hem | A large play/pause button for Ditt ljud, the three modes below it (Det tjuter nu, Somna, Fokus) and the volume slider |
| Ljud | The library, ordered by how well each sound fits the user's pitch range; the noise band's strength (Styrka); natural spatial sound (Naturlig rymd); the phone's speaker; Följ rummet on or off |
| Dagbok | How is it today, 1 to 5, an optional note, the trend over 14 and 90 days, and the number of nights with sound |
| Mer | Matcha om, Språk, subscription, Integritet, Om appen |

As written in M3, the tab bar reads Hem, Ljud, Dagbok, Mer (`RootView`; the
tab ids stay home 0, sounds 1, more 2 and diary 3, and the order comes from
the bar's item list).

As written in M2 (tabs Hem, Ljud and Mer under Tona's full-width tab bar,
each in its own navigation stack; a tab's page is kept once it has been
opened):

- **Hem.** A serif "Tona" heading and the profile in one line ("Din ton" or
  "Standardljud", then kind · pitch · ear, Sus as "från 4 kHz"; the standard
  profile adds that matching is under Mer). The large button plays or stops
  Ditt ljud and grows with Dynamic Type up to 200 pt. A card shows what
  plays: the mode with "Spelar" or "Pausad" (or "Provlyssnar" for a
  preview), the time left once a second, "+5 min" while Det tjuter nu plays,
  "Följer rummet" while the meter runs, and the session's message (a stop
  by the user dismisses it). Three
  mode cards start a mode, or stop it when it is the one playing; another
  mode crossfades in. A mode left paused after a call that iOS did not let
  resume (`SoundSession.awaitsListener`) shows play, not stop, and one tap
  starts it again (`TonaCommands.toggle`, with the mode's own timer from
  the start); "Stoppa" in the card ends the pause without sound. iOS does
  not always say that a call is over: back in the foreground, a mode still
  paused with nothing on its way to resume it waits for the listener in the
  same way (a late "resume" from iOS still resumes it). The selection
  haptic follows the listener's own taps on Hem, not a mode change made
  elsewhere. Volym is the master volume (−30…0 dB) with the note to
  keep the sound at a comfortable level. A failed start shows the session's
  error in an alert. (M2 had no timer choice for Somna; M3 adds it, see
  Sleep timer and speaker.)
- **Ljud.** Bibliotek: the user's pitch range, then "Lägets standard" (each
  mode's own sound) and the sounds in `pitch_fit.json`'s order for that
  range, the best three marked "Passar ditt tonläge". Without a match the
  order follows the standard sound's pitch, a note says so and points to
  Matcha om, and no sound is marked as fitting. The first 10 rows show,
  plus the chosen sound; "Visa alla N ljud" opens the rest. A tap chooses
  the sound for every mode that offers it (a note says which modes offer
  which); while nothing plays it is heard for 8 seconds. Brusband: Styrka
  (−18…0 dB, normal −6). Naturljud: the level (−30…+6 dB, normal −8).
  Rumslig ljudbild: Naturlig rymd, headphones only (and only for a sound in
  both ears). Följ rummet: on or off, while it runs the change it makes
  now (the room's own level is not shown: it is on the microphone's scale,
  not a sound level), the ± range (2…10 dB, saved when the drag ends), and one switch per
  mode. Notes say that the microphone only measures the level, that iOS
  shows an orange dot while it does, and that Följ rummet is off on the
  phone speaker. Without permission (shown while Följ rummet is on) a button
  shows iOS's question when it was never asked, otherwise opens Settings.
  Allowed there while a mode plays, Följ rummet starts on that sound once
  the app is active again (a short restart, as a start in the foreground).
  Every change copies `SoundSession.settings`, changes one field and assigns
  it back; the session saves and applies it.
- **Mer.** Matchning: Matcha om (the matching flow full screen, with
  "Avbryt" instead of "Hoppa över" while matching, and "Stäng" once the new
  match is saved; "Avbryt" starts again a mode that played when Matcha om
  opened, for the time its timer had left, rounded up to whole minutes, or
  until stopped when it had none; a timer that ran out meanwhile starts
  nothing) and Tidigare matchningar (every saved
  profile, newest first, with date, kind, pitch and ear, and "Används nu" on
  the newest; the level is never shown). Inställningar: Språk and Utseende.
  Integritet and Om appen (what Tona is, the three texts, the sound credits,
  the version, "Tona görs av Enovira AB."). As written in M4, a section
  Abonnemang sits between Matchning and Inställningar (`TonaPlusSection`):
  "Tona Plus" with Aktivt or Inte aktivt, Hantera abonnemang (Apple's own
  sheet), Återställ köp (which also says when Tona Plus is found) and Lös in
  kod (the renewal-terms alert, then Apple's code sheet).

## Modes

Status: logic written, unbuilt (M1: `SoundMode`, `SoundSession`); Hem's
mode buttons written, unbuilt (M2: `TonaCommands`, `HomeView`); Somna's
length and the speaker setting written, unbuilt (M3: `SleepChoice`,
`HomeView`, `SoundsView`). Untested on a device.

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
matching, `TinnitusProfile`); the flow and its screen written, unbuilt (M2:
`MatchingFlowModel`, `MatchingFlowView`, `MatchingScale`, `ProfileStore`,
`MatchingStats`). Nobody has listened to it yet.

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

As written in M2:

- **Steps.** Hitta din ton: kind (Ton, Brus, Sus), Tonhöjd (a slider on the
  log scale plus − and + buttons of 1/24 octave), ear and level → the octave
  check → Nästan klart (the level once more) → "Det här liknar mitt" →
  Ditt ljud for 20 seconds. "Tillbaka" moves between the steps without
  stopping the sound.
- **Grid.** Every frequency lies on the 1/24-octave grid counted from
  250 Hz (`MatchingScale`). The grid cannot hit 14 kHz, so its top is the
  last step under it, about 13.85 kHz.
- **Sus** has no frequency slider: it plays from 4 kHz up, and a Sus profile
  is saved with 4000 Hz; on Ljud it counts as Högt tonläge
  (`TinnitusProfile.pitchRange`). The frequency chosen for Ton or Brus is
  kept if the user goes back to them.
- **Octave check.** Three large buttons, A, B and C: an octave under, the
  choice, an octave over, keeping those inside 250 Hz–14 kHz. A tap plays
  that frequency, and the one playing is kept. It is skipped for Sus and
  when only one choice fits the range.
- **Level.** A slider without numbers (the level is Tona's own output, never
  a hearing value) over −80…−20 dBFS RMS, always starting at −70, also when
  matching again after a louder profile, and again at −70 whenever the kind
  (Ton, Brus, Sus) changes, since the same level can sound much louder as
  another kind.
- **One matching session** runs from the first step to "Det här liknar
  mitt" or "Hoppa över"; changes update it (slider moves about 30 times a
  second). It stops when the flow moves on to Ditt ljud, leaves the screen,
  or the app goes to the background. If iOS stops it, or it cannot start,
  the screen shows why and "Starta ljudet igen" (quiet again); the user can
  also go on or skip without sound, but "Det här liknar mitt" only works
  once the matching sound has played the current choices since it last
  started (`MatchingFlowModel.heardSinceStart`), so no profile is saved that
  nobody heard. A choice changed while the sound is stopped (or a slider
  move the stop cut off) needs "Starta ljudet igen" first.
- **Saving.** "Det här liknar mitt" saves exactly one profile
  (`ProfileStore.add`): JSON in `Application Support/Tona/profiles.json`,
  oldest first, written atomically, dates in whole seconds. The standard
  profile is never saved, so the newest saved profile is always a real
  match, and Tona plays the standard profile until there is one. A file
  that cannot be read gives no profiles. Each saved profile is decoded on
  its own, so one damaged entry (or a kind this version does not know) hides
  only itself. A file that could not be read in full is never lost: the
  next match first copies it to `profiles.unreadable-<seconds>.json` in the
  same folder, then writes the profiles that could be read plus the new one
  over it atomically, so a failed write leaves the old file in place.
- **Skipping.** "Hoppa över" (first run only; from Mer the flow has "Avbryt"
  until "Det här liknar mitt", which closes it without saving) saves nothing and plays the standard sound
  for 20 seconds.
- **Matcha om** starts from the newest profile's kind, frequency and ear,
  never from its level.
- **Above 12 kHz** a note and "Prova Sus".
- **Local counts.** `MatchingStats` counts started, completed and skipped
  matchings in UserDefaults (`tona.matching.stats.v1`). Nothing shows them
  yet and they never leave the phone.

## Ditt ljud (the sound)

Status: written, unbuilt, untested on a device (M1: `ShapedNoiseLayer`,
`NoiseBand`, `NatureSound`, `NatureSoundLibrary`, `SoundRenderer`,
`SoundSession`); the Ljud screen written, unbuilt (M2: `SoundsView`,
`PitchFit`).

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
2 kHz, Medelhögt tonläge 2–6 kHz, Högt tonläge above, and a Sus profile,
broadband from 4 kHz up, always Högt tonläge; "tonläge" in the names
because a bare "Högt" is the volume slider's "loud") by how much steady energy
each sound has in that band. Fokus and Det tjuter nu offer only the sounds marked
steady (`NatureSound.isSteady`); Somna offers only the long recordings. The
ranking is computed once, offline, by `Scripts/make_pitch_fit.py` into
`Resources/Soundscapes/pitch_fit.json` (M2), like Misoki's `fit.json`.

As written in M2: `pitch_fit.json` orders 85 sounds per range (7
backgrounds, 18 mask loops, 60 lab textures; the 17 lab events are listed as
excluded). Each sound is decoded as Tona decodes it (ffmpeg, 48 kHz, on
headphones, not darker) and scaled as Tona plays it, all at the same nature
level (which leaves the order unchanged); the measure is the 10th percentile of its level in 100 ms
frames within the band (low 250–2000 Hz, mid 2–6 kHz, high 6–12 kHz), then
the share of its energy there, then the id. The first three are "best". The
script's `--check` fails when the file is out of date, and
`Scripts/test_pitch_fit.py` runs in the local checks. iOS's own AAC decoding
may differ slightly from ffmpeg's.

Open (found in M2, not changed): at the same nature level the long
recordings play about 5–13 dB quieter than the loops and lab textures
(measured −37 to −45 dBFS against about −32). `RecordedMaskLoop.load` bounds
their peak, and `NatureSound.gain` does not correct for that for the
backgrounds. This is also why the backgrounds, the default rain included,
rank low. If the gain is changed, `make_pitch_fit.py` must be run again.

## Följ rummet

Status: written, unbuilt, untested on a device (M1: `RoomLevelTap`,
`AmbientLevelMeter`, `FollowRoomRule`, `TonaAudioEngine`); the switches
written, unbuilt (M2: the Ljud screen).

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
8. As written in M3: under Somna's own switch on Ljud a note says that with
   headphones Följ rummet keeps the microphone on all night, that the orange
   dot shows and the phone uses more battery, and that it can be turned off
   for Somna there. A Somna started from Siri, a control or the Live
   Activity (in the background) plays without the microphone (item 7). The
   battery cost has not been measured (owner, on a phone).

Levels are digital (dBFS), not sound pressure (dB SPL).

## Sleep timer and speaker

Status: logic written, unbuilt (M1: `SleepTimer`, `SleepDuration`, the
session's timer, interruption resume and headphone wait); the length on Hem
and the speaker setting on Ljud written, unbuilt (M3: `SleepChoice`,
`HomeView`, `SoundsView`). Untested on a device; no night has been played.

The timer fades the sound over its last five minutes (or half the time, if
shorter; Det tjuter nu over its last 30 seconds; the 20-second Ditt ljud
after matching and the 8-second previews on Ljud over their last 3 seconds)
and ends at exactly zero, then stops. It can be extended. Somna can
play through the phone speaker when no headphones are connected (on by
default, can be turned off). Interruptions (calls, alarms) resume when iOS
allows; otherwise the mode stays paused with a message, and one tap on it
starts it again. Headphones removed pause the sound, and it resumes if they
return within two minutes.

As written in M3:

- **Somna's length.** Somna's card on Hem holds a "Timer" chip that opens a
  menu: 15, 30, 45 or 60 minutes or Hela natten
  (`SleepDuration.sleepChoices`). The choice is remembered
  (`SleepChoice`, `tona.sleep.duration`, `SleepDuration.id`; 30 minutes
  until the listener chooses, and for a saved value Somna does not offer).
  It can be chosen before Somna starts and while it plays or is paused: then
  the new length counts from now and fades as Somna does
  (`SoundSession.setTimer`). Every start of Somna without a length (Hem's
  card, Siri, a control, a Shortcut) plays the remembered length
  (`TonaCommands.start`). Under Somna's time left a line says that the sound
  fades over the last five minutes (or "mjukt mot slutet" when the timer is
  too short for that). VoiceOver reads the chip as "Timer för Somna" with the
  length in words.
- **Speaker.** Ljud has a section Telefonens högtalare with the switch "Spela
  i telefonens högtalare" (`SoundSession.speaker`, `tona.speaker.v1`): on,
  Tona plays through the phone's own speaker without headphones (the note
  says this suits Somna on the bedside table and that Följ rummet is off
  there); off, Tona plays only in headphones, a start without them shows
  "Anslut hörlurar, eller tillåt telefonens högtalare under Ljud.", and sound
  already playing in the speaker stops.

## Diary

Status: written, unbuilt, untested on a device (M3: `DiaryEntry`,
`SoundNight`, `DiaryStore`, `DiaryView`, `DiaryTodayCard`,
`DiaryTrendChart`, `DiaryPeriod`).

A daily rating from 1 to 5 with an optional note, the trend over 14 and
90 days, and the number of nights with sound (counted from Somna sessions).
SwiftData and Swift Charts, on the phone only. The diary is health data in
the GDPR sense even when it stays local.

As written in M3:

- **Storage.** One SwiftData store, `Application Support/Tona/diary.store`
  (`cloudKitDatabase: .none`; nothing in Tona sends it). One entry per
  calendar day (`Calendar.current`): the rating (clamped to 1–5), the note
  (trimmed, at most 500 characters) and when it was changed; choosing again
  the same day updates that entry. A day is kept by its date (yyyymmdd,
  `DiaryEntry.dayKey`), so a day rated before a journey to another time zone
  is still that day after it: no second entry, and the trend shows it on
  its own date. A store that cannot be opened is never
  deleted or overwritten: the diary runs in memory for that launch, Dagbok
  says so, and the file is left for a later version. The diary is not kept
  out of the phone's own iCloud backup (as `profiles.json`).
- **Nights with sound.** A Somna session counts once it has been on for ten
  minutes (paused time included), also when it runs in the background with
  no screen open. `SoundSession` reports it while it is still on, after ten
  minutes and every ten minutes after that (`onSleepSessionProgress`), and
  once more when it ends (`onSleepSessionEnded`); `TonaCommands` saves it
  through `DiaryStore.recordNight`, which keeps one row per session (the
  same start gets the longer length). So the night is kept when iOS ends
  the app, it crashes or the battery runs out after those ten minutes; it
  then keeps the length of its last save. When iOS ends an app that runs
  (the listener swipes it away while Somna plays), Tona stops first and
  saves the real length. A session paused by a call within its first ten
  minutes and ended by iOS while suspended is not counted. A session's
  length ends at its timer's end at the latest, also when the app was
  suspended (paused after a call) and sees that end hours later; a session
  whose timer ended before ten minutes is then not counted. Dagbok counts
  nights, not starts: a night runs from noon to noon on the clock (also on
  the days the clocks change) and belongs to the day of its evening
  (`DiaryRules.nightDay`), so Somna at 23:30 and again at 03:00 is one
  night.
- **Dagbok.** "Hur är det i dag?": five buttons 1–5 (at least 44 pt; the ends
  read "Mycket svårt" and "Bra"); a tap saves at once. An optional note,
  saved with Spara, when the field is left, when the app leaves the
  foreground, or with a rating; a note written before any rating waits for
  one, and a line says so. A rating, Spara and "Klar" above the keyboard
  close the keyboard (Return makes a new line). "Trend": 14 or 90 days,
  each rated day as a point
  on a 1–5 line (straight lines, no smoothing, no average; days without a
  rating have no point) and the number of rated days in words; VoiceOver
  reads each point's date and "N av 5". "Nätter med ljud": N of the last 14
  or 90 days, following the same choice, with the note that a night counts
  when Somna "har varit igång" at least ten minutes. The day moves on at
  midnight and when the app returns on a new day: the note being written is
  saved on its own date, and one still waiting for a rating keeps waiting,
  for the new day's (unless a change of time zone lands on a date that
  already has a rating); a change of time zone on the same date keeps the
  note being written. The card reads and saves by the date of its note,
  never by an instant, so a change of time zone never saves on another
  date. The texts describe how
  the listener says it is; nothing measures, diagnoses or promises a change.
- **Privacy.** Mer › Integritet says the diary (ratings, notes and nights
  with sound) is kept on the phone, "aldrig hos oss" (an iCloud backup of
  the phone contains it too, as the profiles), that Tona never sends it, and
  that it is deleted with the app. Dagbok's intro says "sparas på
  telefonen, aldrig hos oss". Neither says "bara på telefonen".
- `DiaryStoreTests`: the diary survives a restart (a second store on the same
  file), one entry per day, clamping, the note limit, the periods, the
  nights (one night across midnight, one row per session with its longest
  length, noon on the days the clocks change), a day rated in Stockholm and
  read in London, a note saved by its date after a move west, and a file
  that cannot be opened is left as it is. Never run.

## Widgets, Live Activity and Siri

Status: written, unbuilt, untested on a device (M3: the widget extension
`TonaWidgets`, `Widgets/Shared`, `TonaLiveActivityController`,
`App/Intents`; M4: `AccessGate`). Needs the App Group before the first
archive (below).

A Live Activity while sound plays, a lock-screen widget, a control, and App
Intents with App Shortcuts, so Det tjuter nu starts with one tap without
opening the app. They all go through `SoundSession`.

As written in M3:

- **Controls** (Control Center, the lock screen, the Action Button): Ditt
  ljud and Det tjuter nu, each on while its mode plays (paused by a call
  counts). A tap runs `SetTonaRunningIntent` in the app's process, which
  starts or stops the sound without opening the app; Det tjuter nu plays its
  ten minutes.
- **Lock-screen widget** (circular and rectangular): whether Tona plays, the
  mode, and the time left when a timer runs. A tap opens the app.
- **When the app ends without a stop.** When iOS ends an app that runs (the
  listener swipes it away while sound plays in the background), Tona stops
  first, so the controls and the widget show stopped. A mode with a timer
  (Somna, Det tjuter nu) shows stopped at the timer's end in the controls
  and the widget, also when iOS suspended or ended the app before it could
  say so (`TonaWidgetState.showing(at:)`). A mode without a timer that iOS
  ends while the app is suspended (paused after a call), or a crash, still
  shows as playing until the next launch; a tap on the control then stops
  nothing and a second tap starts.
- **Live Activity** (lock screen and Dynamic Island) while a mode plays: the
  mode, the time left when a timer runs, "Pausad" while a call or removed
  headphones pause it, and Stoppa (in the app's process). It ends at once
  on a stop. If the app was closed while it showed, it goes stale after two
  minutes and says "Stoppad"; the next launch ends it. Paused, it stays
  "Pausad" for up to an hour without the app (during a call nothing plays
  and iOS suspends Tona), so a call of any length up to an hour shows
  "Pausad". With a timer (Somna, Det tjuter nu) it stays "Pausad" until the
  timer's end at the latest and then says "Stoppad", as the controls and
  the widget do: the sound does not come back after that end. An app ended
  while paused shows "Stoppad" after that hour (or that end), and the next
  launch ends it. iOS ends every Live
  Activity after eight hours: Tona then removes it and starts a new one
  while the sound plays (iOS may refuse that in the background; then it
  starts when the app comes to the front). A switch of mode updates it
  once, with the new mode and its timer together.
- **Siri and Shortcuts:** Starta Tona (Ditt ljud, or a chosen mode), Stoppa
  Tona and Starta eller stoppa Tona (for the Action Button). App Shortcuts
  in all six languages: "Starta/Spela Tona", "Starta/Spela <läge> i Tona",
  "Stoppa/Pausa Tona" (`Resources/AppShortcuts.xcstrings`). None opens the
  app. Before the first run is over (welcome pages, matching and the advice
  about a comfortable level), Siri, Shortcuts and the controls refuse to
  start and say "Öppna Tona först och hitta din ton." A start that fails
  (no headphones with the speaker off, say) gives the app's own message in
  Siri, Shortcuts and the controls alike (`TonaIntentRefusal`).
- **Tona Plus for Siri and the controls** (written in M4, `AccessGate`).
  An intent can launch Tona in the background without any screen, where the
  paywall's lock never runs, so every start from Siri, Shortcuts, the Action
  Button or a control asks `AccessGate` first: the first run, then Tona Plus
  (`TonaPlusStore.hasAccess()`, StoreKit's verified entitlements on the
  phone, no connection needed). Without Tona Plus they start nothing and say
  "Ljudet ingår i Tona Plus. Öppna Tona för att fortsätta."; a refused control
  writes the state that stands and reloads, so it flips back to off. "Starta
  eller stoppa Tona" asks only when it would start. A stop (Stoppa Tona, the
  Live Activity's Stoppa, a control turned off) is always allowed. When the
  gate finds Tona Plus while the sound is still locked (Tona was suspended
  with the paywall up, and Tona Plus came outside the app: Settings, an
  offer code in the App Store, an Ask to Buy approval), it brings the app's
  store up to date and releases the lock before the start, so a subscriber
  is never refused.
- **Background starts** play without the microphone (Följ rummet at offset
  0) and may start the Live Activity, as App Intents that are
  `AudioPlaybackIntent` and `LiveActivityIntent`. That iOS really allows
  both in the background is unverified (owner, on a phone).
- **Owner, before the first archive:** register the App Group
  `group.com.enovira.tona`, enable it on App ID `com.enovira.tona` and
  regenerate that profile, create App ID `com.enovira.tona.widgets` with the
  group and an App Store profile for it, and add the secret
  `TONA_WIDGETS_PROVISION_PROFILE_BASE64`. The control kinds and the group id
  must never change once users have placed a control.

## Tona Plus

Status: written, unbuilt, untested on a device (M4: `TonaPlusStore`,
`TonaPlusRules`, `PaywallView`, `TonaPlusSection`, `TonaLinks`, `AccessGate`
and the lock in `RootView`). Nothing is set up in App Store Connect yet, and
no purchase, restore or code has been tried in the sandbox.

A hard paywall after tone matching, no free tier. Both plans have a free
trial as an introductory offer; the yearly plan is preselected. Lös in kod
and Återställ köp as in Misoki. The trial's length is chosen in App Store
Connect, not in the code (`docs/decisions/0002-provperiodens-langd.md`: the
build spec's length is not one App Store Connect offers). The app reads it
from StoreKit, and no text in the app or the store names it (only ADR 0002
and `AppStore/subscriptions.md` discuss the choice, for the owner).

| Product | Price (start point) |
| --- | --- |
| `com.enovira.tona.plus.monthly` | 79 kr, 5.99 USD |
| `com.enovira.tona.plus.yearly` | 599 kr, 49.99 USD |

Own subscription group under Enovira, separate from Misoki's. Family Sharing
off. Free access for testers through offer codes. Access comes from verified
`Transaction.currentEntitlements`, so billing grace keeps access and refunded
purchases never unlock: Misoki's logic unchanged, with the products as a
parameter. The app counts locally how many users complete the matching; the
count never leaves the phone (written in M2: `MatchingStats`).

As written in M4:

- **Paywall** (`PaywallView`). An overlay in `RootView` over the tabs and
  the tab bar whenever the first run is done and there is no Tona Plus
  (`TonaPlusStore.needsPaywall`, false until the first entitlement check has
  answered, so a subscriber never sees it flash). It cannot be closed. From
  the top: "Ljud som gör tinnitus lättare att leva med", four benefits and
  "Inget konto" (what is saved stays on the phone, never with us); the two
  plans with StoreKit's own prices, yearly first and preselected; in each
  the amount billed ("<pris> per år" or "<pris> per månad") is the largest
  price on the screen, and the yearly plan's monthly equivalent ("Motsvarar
  <pris> i månaden") and saving follow it, smaller (App Review 3.1.2); then,
  only while StoreKit says this Apple Account can get the trial, the line
  "Gratis i <längd>, sedan <pris> per år" (or per månad) and the button
  "Prova gratis i <längd>", both smaller than the billed price, otherwise
  "Fortsätt"; the renewal terms in the normal text colour at footnote size
  (the trial sentence only with a trial; renewal at the price shown, cancel
  at least 24 hours before the period ends, managed in the App Store); Lös
  in kod (the renewal-terms alert, then Apple's code sheet) and Återställ
  köp; Användarvillkor (Apple's standard EULA, `TonaLinks.terms`) and
  Integritet (the app's own page in a sheet). Prices that cannot load show
  the error with Försök igen; after a purchase that needs approval (Ask to
  Buy) it says "Om köpet godkänns låses Tona upp automatiskt.", which stays
  true when the request is declined or runs out (StoreKit sends nothing
  then). VoiceOver starts on the title and
  reads nothing beneath; nothing beneath takes a touch.
- **Lock.** While the paywall shows, `TonaCommands.setLocked(true)`: play,
  the previews and matching throw `.locked` and whatever sounds stops,
  matching included; sound that starts anyway is stopped at once (`RootView`
  watches `session.status`). Matcha om, a full-screen cover above the
  paywall, closes when Tona Plus ends while it is open. The first run
  (welcome, matching, 20 seconds of Ditt ljud) is never locked: the paywall
  comes after it.
- **Access** is a verified, unrevoked current entitlement for one of the two
  products (`TonaPlusRules.grantsAccess`), asked at launch, each time the app
  comes to the front, after every `Transaction.updates` event, a purchase, a
  restore and a code. An expiry while the app stays open is noticed the next
  time it comes to the front.
- **Trial.** `TonaPlusStore.trialEligible` is false until StoreKit says yes
  (`isEligibleForIntroOffer`, once per subscription group), asked again in
  every refresh, after a successful price load and after a restore, and false
  when the prices cannot load and while Tona Plus is active (a paywall that
  returns after a refund asks StoreKit again before any trial shows). The
  length is the plan's introductory offer when it is free
  (`TonaPlusRules.freeTrialPeriod`), written in the app's language
  (`TonaPlusRules.trialLength`).
- **Siri and the controls:** `AccessGate` (Widgets, Live Activity and Siri).
  **Mer:** the Abonnemang section (Screens).
- **Unlock argument.** `-TonaPlusUnlocked` skips the paywall in Debug and
  sandbox builds only, for UI tests and screenshots.
- `TonaPlusRulesTests` (Swift Testing: the product ids, access, the saving,
  the unlock argument, the plan Fortsätt buys, the error texts, the trial
  length in Swedish and English) and `AccessGateTests`. Never run.

## App Store

Status: written (M4); nothing is entered in App Store Connect.

`Tona/AppStore/` is never compiled or bundled (no target has a source
there). Per language (sv, en-US, de-DE, nl-NL, es-ES, fr-FR):
`description.txt`, `promotional_text.txt` and `support.txt`. Beside them
`name_subtitle_keywords.md` (the name, "Tona: ljud vid tinnitus" in Swedish
and its equivalents, the subtitles and the keywords), `review_notes.txt`,
`app_privacy.md` (Data Not Collected, flow by flow), `subscriptions.md`,
`screenshots.md` and `release_checklist.md` (the release runbook, blockers
first). `docs/testchecklista.md` is the device walk-through in Swedish.
fastlane uploads no metadata: the owner pastes the texts into App Store
Connect. The texts name no trial length and no price, and use the app's mode
names. Each description ends with Apple's standard EULA and
`[INTEGRITETSPOLICY-URL]`, and each support text with `[SUPPORT-E-POST]`:
placeholders the owner replaces before the first submission
(`release_checklist.md`, section 0). `Scripts/test_store_texts.py` checks
the limits, the three files per language, the closing lines, the three
required notes, the "Skriv inte" words and that no sentence about the trial
names a length. No native speaker has read the de, nl, es or fr texts.

## Languages

Status: written, complete in six languages (M4), unbuilt. Every text in the
M0 to M4 code has all six languages: `Localizable.xcstrings` (391 keys after
M4), the widget extension's own catalog (18 keys), the Siri phrases in
`AppShortcuts.xcstrings` (6 phrases) and `InfoPlist.xcstrings` (4 keys).
`localization_audit.py check` is silent, and the store checker's "Skriv
inte" lists find nothing in any catalog. No translation has been read by a
native speaker.

Swedish (source and key), English, German, Dutch, Spanish and French from day
one. Mer › Språk chooses the app's language (the phone's, or one of the six),
applied from the next start (`AppLanguage`, copied from Misoki).

## Privacy

Status: unbuilt (rules apply from M0).

Nothing leaves the phone in 1.0: no account, no server, no analytics and no
crash SDK. Profiles and the diary are stored on the phone, never on a Tona
server (the phone's own iCloud backup contains them when the user has it
on). The
microphone measures the room's sound level; its sound is never played,
recorded, stored or sent, and no recording or upload code is in the app. The
App Store privacy label can therefore say Data Not Collected. Crash reports
come from Apple's own reports, which the user chooses to share and which
appear in App Store Connect. The only background mode is `audio`.

The microphone usage text says exactly this in one sentence, because Apple
reviews that the text matches what the app does.

As written in M2, Mer › Integritet says it in plain words: no account and no
server; the microphone only measures how loud the room is; Naturlig rymd
uses the headphones' motion sensors and keeps nothing; matchings and
settings are kept on the phone, "aldrig hos oss" (an iCloud backup of the
phone contains them too); crash reports only through Apple; and without the
microphone everything works except Följ rummet, with a button to Settings.
M3 adds that the diary is kept on the phone, "aldrig hos oss" (the same
backup note applies), that Tona never sends it, and that it is deleted with
the app. The widget extension reads only what plays now (mode, title,
symbol, timer) from the App Group `group.com.enovira.tona`; it has no
microphone, audio or network code and no background mode. As written in M4,
purchases, the trial and offer codes go through Apple's StoreKit on the
phone, and Tona sends nothing anywhere; `AppStore/app_privacy.md` gives the
App Privacy answer, Data Not Collected, flow by flow.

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
`SoundSessionRulesTests`). M2 wrote `ProfileStoreTests` (a profile survives
a restart), `MatchingScaleTests`, `MatchingStatsTests`, `PitchFitTests`,
`MatchingFlowModelTests` (the flow with recorded sound calls, no audio),
`HomeFormatTests` and `SoundsScreenRulesTests`. M3 wrote `DiaryStoreTests`
(the diary survives a restart), `SleepChoiceTests`, `TonaWidgetStateTests`,
`TonaCommandsTests` and `TonaLiveActivityControllerTests`, and a HomeFormat
test for Somna's fade line. M4 wrote `AccessGateTests` and rewrote
`TonaPlusRulesTests` in Swift Testing, with the trial length.
None of the Swift tests has run yet; `Scripts/test_pitch_fit.py`,
`Scripts/test_app_shortcuts.py` and `Scripts/test_store_texts.py` run and
pass locally.

Digital level limits say nothing about the sound pressure at the ear, and
green tests in a simulator prove neither sound quality nor endurance in the
background.
