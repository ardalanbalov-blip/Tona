# Tona architecture

How sound moves through Tona, and how the screens reach it. Written
2026-11-15 for M0, rewritten for M1 (Ljud) from the code in `Core/Audio` and
`Core/Domain`, and extended for M2 (Matchning och Hem) with the app layer:
`App/`, `Core/Domain` and `Features/`. **Everything here is unbuilt:** the
code is written but has never been compiled, its unit tests have never run,
and nothing has played on a phone. When the chain changes, update this page
in the same commit.
Product rules and limits are in `SPEC.md`. This file sits in `Tona/`, which is
not a source folder, so it is never bundled.

## The chain

All sound is 48 kHz stereo float, rendered by one `AVAudioSourceNode` that
`SoundRenderer` feeds.

```
 screens (M2), widgets, Live Activity, Siri (M3)
            │  play and stop through TonaCommands.shared (see "App layer")
            ▼
 SoundSession  (@MainActor @Observable; the only entry point to sound)
   │ LoopCache: decodes nature loops off the main actor (5 kept)
   │ AmbientLevelMeter: Följ rummet's offset
   │
   ├──► TonaAudioEngine  (@MainActor; AVAudioEngine, audio session,
   │                      BackgroundLifecycleMonitor, sink node, spatial stage)
   │
   └──► SoundRenderer ("the mixer"; setters assign under its NSLock)
          ToneGenerator ──────┐  matching only: tone, noise or hiss
          ShapedNoiseLayer ───┼─► sum ─► master volume (LevelRamp, 50 ms)
          nature loop ────────┤        ─► Följ rummet (up 1 s, down 10 ms, −12…+10 dB)
          outgoing loops ─────┘        ─► sleep-timer gain (linear, 1 s for 0…1)
          (two, linear fade out)       ─► PeakLimiter (−6 dBFS peak)
                                       ─► stop fade (linear, fadeIn / fadeOut)
                                                 │
                                                 ▼
                       AVAudioSourceNode (SoundRenderer.makeSourceNode)
                                                 │
                       [ListeningSpatialOutput, Naturlig rymd, headphones only]
                                                 │
                                                 ▼
                       main mixer ─► headphones or the phone speaker


 microphone ─► AVAudioSinkNode ─► RoomLevelTap (100 Hz–8 kHz band filter, one
 (headphones, permission,          mean square per 10 ms block in a ring of
  foreground start only)           1024; numbers only, never samples)
                                                 │ Atomic block count
                                                 ▼
                       AmbientLevelMeter (main run loop every 0.25 s: 3 s
                       median, FollowRoomRule, at most 1 dB/s, ± the range)
                                                 │ onOffset
                                                 ▼
                       SoundSession: limited by headroom ─► setRoomOffsetDB
```

### Sources

- **`ToneGenerator`** (`ToneSignal`: kind, frequency, level, ear): the
  matching sound. A sine from a Double phase accumulator (Ton), white noise
  through two RBJ band-pass sections that together are one third of an octave
  wide (Brus), or white noise through two Butterworth high-pass sections at
  `max(4 kHz, frequency)` and one low-pass section at 16 kHz (Sus). Level,
  frequency and ear glide with a 10 ms one-pole (settled in about 30 ms); a
  change of kind fades out for 10 ms and in for 10 ms. The noise kinds are
  normalised with the filters' exact noise power (closed form for the
  band-pass, `WhiteNoise.power` for the rest), so the RMS matches the request.
  Frequency 250 Hz–14 kHz, level −80…−20 dBFS RMS, nil fades to exact silence.
- **`ShapedNoiseLayer`** (`NoiseBand`: centre, width, level, ear): the noise
  band of every mode. White noise through two Butterworth high-pass sections
  at centre·2^(−w/2) (at least 40 Hz) and two low-pass sections at
  centre·2^(w/2) (at most 0.45·fs), normalised with `WhiteNoise.power`. Level
  and ear ramp with a 17 ms one-pole (about 50 ms); a new centre or width
  glides in log frequency and the filters are retuned at most every 32
  samples, so a slider never clicks or dips. Filters reset only when a band
  starts from silence or a state goes non-finite. `NoiseBand.from(profile:…)`
  centres on the matched frequency (Sus: `max(4 kHz, f)·√2`), sets the level
  to the matched level plus Styrka and the mode's offset, and holds it under
  `SoundSafety.layerCeilingDBFS`.
- **Nature sound** (`NatureSound`, `NatureSoundLibrary`): the 7 backgrounds,
  the masks.json loops whose files exist and the lab's textures (no events),
  ids `background.…`, `mask.…`, `lab.…`. `NatureSound.load` decodes a
  `RecordedMaskLoop` (Somna: the darker 2.5 kHz soft cutoff, which only the
  long recordings have, so Somna plays only them; on the phone speaker the
  lab's speaker correction). `LoopCache` runs the decode in a detached task
  and keeps five loops; its key ignores `darker` for all but the long
  recordings and `speaker` for all but the lab textures. At launch and when
  the choice changes, the session decodes the loop every mode would play, so
  a tap does not wait for a decode; when the loop is not ready the band
  starts alone and the loop crossfades in when it is. `isSteady` marks the
  sounds Fokus and Det tjuter nu offer.

### The renderer

`SoundRenderer` is a plain `final class`, not an actor and not `@MainActor`.

- **Main thread:** `prepare(sampleRate:)` resets everything (no sources,
  volume 0 dB, room offset 0 dB, timer gain 1, stop gain 0: silent until
  `fadeIn`). `setTone`, `setNoiseBand`, `setNature(_:gain:crossfadeSeconds:)`,
  `setNatureGain`, `setVolumeDB`, `setRoomOffsetDB`, `setTimerGain`, `fadeIn`
  and `fadeOut` each clamp their value and only assign under the `NSLock`.
- **Render thread:** the node's block calls `render(frames:left:right:)`,
  which holds the lock for the whole block. Tone and band requests are applied
  at the start of the next block (`configure` runs on the render thread; it
  allocates nothing). A generator set to nil keeps rendering for 0.5 s so its
  own fade is heard. The ramps start at their targets in the first block after
  `prepare`.
- **Nature crossfade:** the outgoing loop falls linearly over
  `crossfadeSeconds` (default 1.5 s) while the new one rises with a 0.4 s
  one-pole. Two loops can fade out at once, so a third choice within a fade
  fades out too; only a fourth lets go of the quietest at once. Choosing the loop that is still fading out swaps the two without a
  jump, because `LoopCache` hands out shared instances. Replaced loops are
  released on the main thread after `unlock()` (`withExtendedLifetime`).
- **Output:** channel 0 gets left, every other channel right; an interleaved
  buffer gets silence; the frame count is limited to the buffers' size. The
  block holds the renderer strongly (no `weak` load).

### Levels and safety (`Core/Audio/SoundSafety.swift`)

| Constant | Value | Meaning |
| --- | --- | --- |
| `sampleRate` | 48 000 Hz | The whole chain |
| `limiterThresholdDB` | −6 dBFS peak | The last stage before the stop fade |
| `layerCeilingDBFS` | −18 dBFS RMS | The most any single layer may ask for (`clampedLayer`) |
| `matchingLevelRange` | −80…−20 dBFS RMS | The tone generator (`clampedMatching`) |
| `matchingStartDBFS` | −70 dBFS RMS | Matching starts quiet |
| `volumeRange` | −30…0 dB | The master volume (= `SoundSettings.volumeRange`) |

`LevelRamp` clamps to −48…0 dB; a level that is not a number is −48 dB, never
full level. Följ rummet's offset is limited twice: by headroom in
`SoundSession` (`offset ≤ −18 dBFS − the loudest layer's requested level`)
and by the renderer's −12…+10 dB. The meter itself is held under the same
headroom (`AmbientLevelMeter.maxOffsetDB`), and the renderer lowers the room
gain with a 10 ms time constant (it raises it with 1 s), faster than a layer
rises, so a layer raised in the same call never passes the ceiling. Matching
plays at master volume 0 dB, so
the stored profile level is an absolute digital level.

These are digital limits. They say nothing about the sound pressure at the
ear.

### Engine

`TonaAudioEngine` is cut from Misoki's `MaskV5Controller`. It never prepares
the renderer; `SoundSession` does that before every start.

1. Tear down if running; a pending media services reset gets a new
   `AVAudioEngine`.
2. Session. With the meter and microphone permission: `.playAndRecord`,
   mode `.measurement`, options from `MicSessionPolicy` plus `.mixWithOthers`
   (and `.defaultToSpeaker` when the speaker is allowed). Without:
   `.playback`, `.default`, `.mixWithOthers`. Preferred rate 48 kHz, 10 ms IO
   buffer, no interruptions from system alerts, then active. The microphone
   is chosen after activation by `AutomaticMicrophone` (built-in unless an
   external wired or USB microphone is connected and not declined; never HFP).
3. Output check with `OutputSafety`: headphones, or the phone speaker when
   allowed; never the earpiece or AirPlay (`TonaAudioError.noSafeOutput`). On
   the speaker the meter is turned off and the session becomes `.playback`.
4. Graph: mixer muted, main mixer to output in the output's format, the
   source node (48 kHz stereo) through `ListeningSpatialOutput` for Naturlig
   rymd on headphones (a failure falls back to a plain connection), the sink
   node only with the meter, `prepare()`, `start()` with three tries 50 ms
   apart.
5. The route is checked again, the monitor is bound (the session is final by
   then), the mixer is unmuted.

The meter never turns a start into an error: when the input cannot run (bad
format, refused recording session, a failed start while metering) the start
is made again without it on a fresh `AVAudioEngine`, and `Started.meterActive`
is false. A start without the meter after one that touched `inputNode` also
gets a fresh engine. Teardown unbinds the monitor, stops the engine, detaches
the sink, the source and the spatial stage, and resets the engine; the session
is deactivated only on request.

Events: an interruption tears the graph down and keeps the session active
(`onInterruption`); the monitor's route change, engine stop and media services
reset tear the graph down and call `onStop` once. So does
`AVAudioEngineConfigurationChange` from the running engine (a new I/O format;
reported as a route change, so the session rebuilds for the new format), and
an interruption that iOS marks as "the app was suspended" (no end follows; it
is reported as an engine stop in the background). These callbacks run inside
the monitor's handlers, so `SoundSession` restarts on a later main-actor turn.

### Session

`SoundSession` is the only entry point: `play(_:profile:duration:)`, `stop()`,
`setTimer`, `extendTimer`, `startMatching` / `updateMatching` /
`stopMatching`, `preview(profile:seconds:)` and `previewNature`.

- **Start:** 250 ms fade-in. A mode change while sound plays crossfades the
  band and the nature loop (1.5 s) on the running graph. The graph restarts
  (300 ms out, 250 ms in) only when the microphone must start or stop, or when
  Naturlig rymd must come or go (it plays only for a sound in both ears). A
  fresh start over a graph that may still be heard (matching, a restart or a
  stop fading out) fades it out over 20 ms and waits for that on main (at
  most 80 ms) before the engine stops.
- **Stop:** the status is `.stopped` at once, the sound fades over 0.6 s and
  the engine stops after 650 ms; a play within that time reuses the graph.
- **Timer:** `SleepTimer` (pure logic) is read by a one-second main-run-loop
  tick that hands its gain to the renderer and stops the sound at the end,
  also while interrupted. A timer fades over at most five minutes, Det
  tjuter nu's over 30 s (`SoundMode.timerFadeSeconds`), and never over more
  than half its length; the previews (`preview`, `previewNature`) play at
  full level and fade over their last 3 s (`previewFadeSeconds`).
- **Microphone:** metering = Följ rummet on for the mode, permission,
  headphones (not a line out) and a foreground start (a permission given on
  Ljud while a mode plays restarts the graph in the foreground,
  `microphoneAccessChanged`). The first matching
  signal after `startMatching` plays at most `matchingStartDBFS`. Restarts keep the last offset and the
  meter re-anchors to it; a restart in the background plays without the
  microphone at the last level.
- **Interruptions:** status `.interrupted(mode)`; resume when iOS says
  `shouldResume` and the outputs are the same (`HeadphoneReturn.sameHeadphones`,
  or a safe output when it played on the speaker), up to three tries
  (`InterruptionResume.retryDelay`); otherwise the session is released, the
  status stays `.interrupted(mode)` with `awaitsListener` true and a message
  waits for the user. `TonaCommands.toggle` then starts the mode again (a
  fresh `play`) instead of stopping it, and Hem shows play for it, plus
  "Stoppa" (`TonaCommands.stop`) to end the pause without sound. iOS does not
  promise an end for every begin, so the session also observes
  `UIApplication.didBecomeActiveNotification`: still `.interrupted` with no
  graph, no headphone wait and no restart or retry on its way, it sets
  `awaitsListener` and the paused message itself. A late end with
  `shouldResume` still resumes. A stop by the user (`stop()`, or
  `stopMatching()` after iOS already stopped the matching) dismisses the
  message.
- **Route changes:** 0.5 s to settle; headphones present: restart; headphones
  taken out: wait up to two minutes with silence (`HeadphoneReturnHold`) for
  any headphones, never the speaker; on the speaker already: continue if it is
  still allowed. Three quick stops in a row stop the sound
  (`HeadphoneReturn.RestartGuard`).
- **Diary hook:** a Somna session of at least ten minutes calls
  `onSleepSessionEnded(start, duration)`; `onChange` follows every status and
  timer change (widgets, Live Activity in M3).

### The microphone

The microphone's samples go only into `RoomLevelTap.process`, on the audio
thread: one high-pass and one low-pass section (100 Hz–8 kHz), then one mean
square per 10 ms block in a ring of 1024 blocks. Nothing else is kept, and no
other code reads, copies, plays, stores or sends the samples. Only
`RoomLevelTap.swift` and `TonaAudioEngine.swift` mention `inputNode` or
`AVAudioSinkNode` (`Scripts/test_excluded_subsystems.py`).

`AmbientLevelMeter` reads the new blocks every 0.25 s, keeps 3 s of them,
takes the median (`FollowRoomRule.median`) as the room level in dBFS, and
takes the first full window as the reference. The offset is
0.5 dB per dB of room change, within ± the user's range, and moves at most
1 dB per second. With no blocks for 2 s it stops and keeps the last offset.
Följ rummet runs only with headphones (`TonaAudioEngine.isMeterSafe`): on the
phone speaker, or a line out that may feed speakers in the room, the meter
would hear Tona's own sound. The offset never waits above the session's
headroom (`maxOffsetDB`), and a smaller range applies at once.

## App layer (M2)

```
 TonaApp.init ─► TonaCommands.shared (created once, never by a view)
                   ├── session: SoundSession
                   └── profiles: ProfileStore ─► Application Support/Tona/profiles.json
 WindowGroup: RootView
   .environment(session) .environment(profiles) .environment(TonaPlusStore)
   ├── first run (tona.firstrun.done absent): OnboardingView ─► MatchingFlowView(isFirstRun: true)
   └── tabs: Hem (HomeView) · Ljud (SoundsView) · Mer (MoreView ─► MatchingFlowView in a cover,
             MatchHistoryView, MoreLanguageView, PrivacyView, AboutView)
```

- **`TonaCommands`** (`App/TonaCommands.swift`, `@MainActor final class`,
  `static let shared`) owns the one `SoundSession` and the one
  `ProfileStore`, so a later widget or Siri intent can start sound with no
  view on screen. `start(_:duration:)` plays a mode with `profiles.current`
  (the newest match, else `TinnitusProfile.standard()`); `toggle(_:)` stops
  the mode when it is the one playing or interrupted (`isActive`), and
  otherwise starts it, which crossfades from another mode; `stop()`;
  `setLocked(_:)` sets `session.locked` (M4's paywall). `TonaApp.init` touches
  `shared` so both exist from launch.
- **`ProfileStore`** (`Core/Domain`, `@MainActor @Observable`) holds the
  saved `TinnitusProfile`s, oldest first, in one JSON file (ISO 8601 dates in
  whole seconds, written `.atomic`, folder created on the first save; tests
  pass their own folder). `add` ignores standard profiles and an id already
  saved, and sanitizes values. `latest` is the newest saved profile and
  `current` falls back to the standard one. A file that cannot be decoded
  gives an empty list and is logged. Each element is decoded on its own
  (a damaged one hides only itself); a file not read in full is copied to
  `profiles.unreadable-<seconds>.json` by the next `add` before it writes
  (if the copy fails, nothing is written). The `.atomic` write then replaces
  the original only once the new file is complete, so a failed write leaves
  it in place and the next launch reads the same profiles.
- **`PitchFit`** (`Core/Domain`, `Decodable, Sendable`) reads
  `Soundscapes/pitch_fit.json` from the bundle (the Soundscapes folder
  reference ships it; `project.yml` is unchanged). `ranked(_:for:)` puts the
  ids the file ranks for a `PitchRange` first, in its order, and the rest
  after them in their own order; `isBest` marks its first three.
  `Scripts/make_pitch_fit.py` writes the file offline (numpy, scipy,
  ffmpeg) and is never bundled.
- **`MatchingScale`** (pure) is the matching slider's maths: log position
  ↔ Hz, the 1/24-octave grid from 250 Hz, steps, the octave choices and the
  12 kHz note. **`MatchingStats`** counts started, completed and skipped
  matchings in UserDefaults.

How the screens reach sound:

- Views read `@Environment(SoundSession.self)` and
  `@Environment(ProfileStore.self)` and observe them; every `#Preview` injects
  `TonaCommands.shared.session` and `.profiles`. Play and stop go through
  `TonaCommands.shared` (Hem's large button and mode cards). The direct
  session calls are the ones the contract gives the screens: Hem's
  `extendTimer(minutes: 5)` and `volumeDB`, Ljud's `previewNature(_:seconds: 8)`
  (only while nothing plays) and its writes to `settings` (copy, change one
  field, assign back, skipped when nothing changed), and the matching flow.
- **Matching** (`Features/Matching`): `MatchingFlowModel`
  (`@MainActor @Observable`) holds the steps and choices and reaches sound,
  storage and the counts only through `MatchingFlowModel.Actions`, a struct
  of closures, so its tests record the calls instead of playing. `.live`
  wires them to `TonaCommands.shared`: `startMatching` once on appear,
  `updateMatching` for every change (slider moves throttled to about 30 a
  second, the last one always sent), `stopMatching` only on the way to Ditt
  ljud, on disappear or in the background, `preview(profile:seconds: 20)`,
  `profiles.add` and `MatchingStats.record`. The view watches
  `session.status`: leaving `.matching` on its own means iOS stopped the
  sound (the model shows the session's message and "Starta ljudet igen"),
  and "Fortsätt" appears once the status is no longer `.previewing`
  (VoiceOver is told the layout changed). In Matcha om the view remembers
  a mode that was `.playing` when it opened, and its timer's end, and starts
  it again (through `TonaCommands.shared.start`) on "Avbryt": with the time
  left rounded up to whole minutes, `.wholeNight` (no timer) when it had
  none, and not at all when the end has passed. `heardSinceStart` is cleared
  when, with the sound stopped, the current signal differs from the last one
  sent (a change after the stop, or a throttled move the stop cancelled).
  Hem's selection haptic counts its own successful taps, so a mode change
  made elsewhere while Hem stays mounted under another tab gives none.
- **Ljud** ranks `NatureSoundLibrary.all` for `profiles.current.pitchRange`
  through `SoundsScreenRules.ranked`, which falls back to the library's order
  when `pitch_fit.json` is missing or does not return every sound once. With
  the standard profile it shows no pitch range and marks no sound as the best
  fit. The Följ rummet rows read `session.followRoomActive` and
  `session.roomOffsetDB` (the room's own level is not shown); the
  permission comes from `TonaAudioEngine.microphoneAllowed`. When the
  permission turns to allowed, the view calls
  `SoundSession.microphoneAccessChanged()` once the app is active (iOS's
  question makes it inactive); the session restarts the running graph only
  when `needsRestart` says the meter can start now. No screen reads microphone samples.
- **Onboarding** only reads `TonaAudioEngine.hasHeadphones()` (refreshed on
  route changes) and asks for the microphone with
  `AVAudioApplication.requestRecordPermission`; it starts no sound.

## What is unbuilt

All of M1 and M2, in particular:

- Nothing has been compiled. The riskiest spots are the Swift Testing
  `@Test(arguments:)` tests, `didSet` on tracked properties of the
  `@Observable` session, `MainActor.assumeIsolated` in `Timer` blocks,
  `Synchronization.Atomic` in `RoomLevelTap`, and the `@objc nonisolated`
  selector on the non-`NSObject` engine (patterns Misoki compiles).
- No unit test has run. The generator and band numbers were checked against a
  Python copy of the same filters.
- Nothing has played on a phone: the 0.5 s tap-to-sound target, a night with
  a locked screen, background starts of a recording session, route settling,
  interruption resume, the media services reset path and Naturlig rymd are
  all untested.
- M2's screens have never been drawn. The calls least certain to compile:
  `TonaFlow { … }` (a `Layout` called with a trailing closure, as Misoki's
  `MisokiFlow`), `.symbolEffect(.variableColor.iterative, isActive:)`,
  `TimelineView(.periodic(from:by:))`, `.alert(_:isPresented:presenting:…)`,
  the `@MainActor` closure types in `MatchingFlowModel.Actions`, the views'
  initialisers that read `TonaCommands.shared` (main-actor isolated through
  `View`), and `#expect(throws:)` in the tests.
- Not tried on a phone: the first run under three minutes, the octave check
  by ear, VoiceOver order and slider steps, the largest Dynamic Type sizes,
  and the microphone question's flow.

## What does not ship

- From Misoki, never compiled in: FMN10TF and all inference, Core ML, ONNX
  Runtime, `HearThroughEngine`, `ReverseHearThroughGate`, the speech models,
  Sentry, pilot recording and upload, Learning, Parent, Admin and developer
  mode. (`SoundRenderer` is written on the pattern of `HearThroughEngine`'s
  render lock; no code is copied and the type is not in the app.)
- No `URLSession`, `AVAudioRecorder`, `AVAudioFile(forWriting:)` or
  `BGTaskScheduler`. The only background mode is `audio`.
- No Swift packages (`project.yml` has no `packages:`).
- Every source folder in `project.yml` excludes `**/*.md`, so notes like this
  one never reach the bundle. `Resources/Soundscapes` and
  `Resources/SoundLab` are folder references, copied as folders.
- `Scripts/test_excluded_subsystems.py` checks the names, the imports and the
  project settings above.

## Threading rules

The project builds with Swift 5.10 and `SWIFT_STRICT_CONCURRENCY: minimal`,
so the compiler checks almost none of this. The rules, as M1 follows them:

1. **Main actor for state.** `SoundSession`, `AmbientLevelMeter`,
   `ProfileStore` and `MatchingFlowModel` are `@MainActor @Observable final
   class`; `TonaAudioEngine`, `LoopCache` and `TonaCommands` are
   `@MainActor final class`. Screens, widgets and intents call `SoundSession`
   on the main actor. `TonaAudioEngine.hasHeadphones()` and
   `microphoneAllowed` are `nonisolated` (they only read the audio session).
2. **Real-time code** is the `AVAudioSourceNode` block
   (`SoundRenderer.render` and everything under it: `ToneGenerator`,
   `ShapedNoiseLayer`, `WhiteNoise`, `RecordedMaskLoop.next`, `LevelRamp`,
   `PeakLimiter`) and the `AVAudioSinkNode` block (`RoomLevelTap.process`). It
   never allocates, grows an array, prints or logs, starts a `Task`, uses
   `DispatchQueue`, touches the main actor, loads a `weak` reference, or takes
   a lock other than the renderer's own `NSLock`. It never reads a file or
   decodes audio. The generators are value types with scalar state; their
   `configure` runs inside the render block and only computes coefficients.
3. **Real-time blocks are built in a static function of a type that is not
   `@MainActor`** (`SoundRenderer.makeSourceNode(_:format:)`,
   `RoomLevelTap.makeSinkNode(_:)`), so the closure is not main-actor
   isolated. Both hold their object strongly.
4. **Hand-over is by assignment.** The main thread decodes loops (in
   `LoopCache`'s detached task) and assigns them under the renderer's lock;
   the main-thread setters do nothing else under the lock. Old loops are
   released on the main thread, outside the lock. The render function is kept
   out of line so its own references are gone before `unlock()`.
5. **The meter crosses threads with numbers only.** `RoomLevelTap` writes a
   ring slot on the audio thread, then publishes the block count with a
   releasing `Atomic<Int>` store; `AmbientLevelMeter` loads it (acquiring) on
   the main run loop and stays 64 blocks behind the writer. `prepare` runs only
   while no sink callback can run.
6. **Timers and callbacks.** The session's tick, the headphone wait and the
   meter use `Timer` on the main run loop (`.common` modes) with
   `MainActor.assumeIsolated`. Late tasks (stop, restart, retries, decode
   results) carry a generation token and do nothing once the session has
   moved on. Restarts after an engine stop wait for the next main-actor turn
   (the monitor's handler is still running).
7. **Escapes are registered.** Every `nonisolated(unsafe)` and
   `@unchecked Sendable` is on the same line as its declaration and has an
   entry in `Scripts/concurrency_escapes.json` with its status and invariant.
   M1 adds two: `RoomLevelTap` (atomic) and `LoopCache`'s private
   `DecodedLoop` box (immutable); M2 adds none. Prefer `@MainActor`,
   `OSAllocatedUnfairLock` or `Synchronization.Atomic` (iOS 18) to a new
   escape.
