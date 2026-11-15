# Tona audio architecture

One page on how sound moves through Tona. Written 2026-11-15 for milestone M0,
from the build contract, before the engine exists: it is the design the M1
code follows, not a description of compiled code. **Everything here is
unbuilt.** When the chain changes, update this page in the same commit.
Product rules and limits are in `SPEC.md`. This file sits in `Tona/`, which is
not a source folder, so it is never bundled.

## The chain

All sound is 48 kHz stereo float, rendered by one `AVAudioSourceNode` that
`SoundRenderer` feeds.

```
 screens, widgets, Live Activity, Siri
            │
            ▼
 SoundSession  (@MainActor @Observable; the only entry point to sound)
            │ mode, profile, settings, timer
            ▼
 TonaAudioEngine  (@MainActor; AVAudioEngine, session, BackgroundLifecycleMonitor)
            │ assigns under the renderer's lock
            ▼
 SoundRenderer ("the mixer", render thread)
   ToneGenerator ─────────┐  matching only: tone, noise or hiss
   ShapedNoiseLayer ──────┼─► sum ─► master volume ramp ─► Följ rummet ramp
   nature loop ───────────┘          ─► timer gain ─► PeakLimiter (−6 dBFS peak)
   (+ outgoing loop                  ─► stop fade
    crossfading out)                        │
                                            ▼
                    AVAudioSourceNode (SoundRenderer.makeSourceNode)
                                            │
                  [ListeningSpatialOutput, optional, headphones only]
                                            │
                                            ▼
                    main mixer ─► headphones or the phone speaker


 microphone ─► AVAudioSinkNode ─► RoomLevelTap (band filter, mean square
 (headphones only,                  per 10 ms block; keeps numbers, never samples)
  with permission)                          │
                                            ▼
                    AmbientLevelMeter (main run loop every 0.25 s: 3 s median,
                    FollowRoomRule, at most 1 dB/s, within ± the user's range)
                                            │
                                            ▼
                    SoundRenderer.setRoomOffsetDB (the Följ rummet ramp above)
```

### Sources

- **`ToneGenerator`** (new): the matching signal. A sine from a phase
  accumulator, narrow-band noise (two band-pass sections, one third of an
  octave) or hiss (4th-order high-pass at the chosen edge, at least 4 kHz).
  Level and frequency glide over about 30 ms, so nothing clicks. Level is
  clamped to −80…−20 dBFS RMS.
- **`ShapedNoiseLayer`** (new): the noise band of Ditt ljud, white noise
  through two high-pass and two low-pass Butterworth sections around the
  profile's frequency, normalised to the requested RMS. Panned to the matched
  ear.
- **Nature sound**: `NatureSound` decodes a `RecordedMaskLoop` (copied from
  Misoki) from a background, a mask loop or a lab texture **before** it is
  handed to the renderer. The render thread only indexes and adds.

### The renderer

`SoundRenderer` is a plain class, not an actor. The main thread calls its
setters (`setTone`, `setNoiseBand`, `setNature`, `setVolumeDB`,
`setRoomOffsetDB`, `setTimerGain`, `fadeIn`, `fadeOut`); each only assigns
under the renderer's `NSLock`. The render block takes the same lock for the
whole block, as Misoki's engine does. A loop replaced from the main thread is
released outside the lock (`withExtendedLifetime`). The stages run in the
order of the diagram; the `PeakLimiter` (Misoki's `HearThroughPeakLimiter`)
is the last stage before the stop fade, so nothing louder than −6 dBFS peak
ever leaves Tona. Levels use `LevelRamp` (Misoki's one-pole dB ramp).

### Levels and safety (`Core/Audio/SoundSafety.swift`)

| Constant | Value | Meaning |
| --- | --- | --- |
| `sampleRate` | 48 000 Hz | The whole chain |
| `limiterThresholdDB` | −6 dBFS peak | The last stage |
| `layerCeilingDBFS` | −18 dBFS RMS | The most any single layer may ask for |
| `matchingLevelRange` | −80…−20 dBFS RMS | The tone generator |
| `matchingStartDBFS` | −70 dBFS RMS | Matching starts quiet |
| `volumeRange` | −30…0 dB | The master volume |

These are digital limits. They say nothing about the sound pressure at the
ear.

### Engine and session

`TonaAudioEngine` is cut from Misoki's `MaskV5Controller` (its intake and
graph code). It owns the `AVAudioEngine`, the session configuration, the
`BackgroundLifecycleMonitor`, the sink node with `RoomLevelTap`, and
`ListeningSpatialOutput`.

- With the meter: category `.playAndRecord`, mode `.measurement`, options
  from `MicSessionPolicy` plus `.mixWithOthers` (and `.defaultToSpeaker` when
  the speaker is allowed). Input through `AutomaticMicrophone`: the built-in
  microphone unless an external wired or USB microphone is connected. Never
  the Bluetooth headset (HFP) route.
- Without the meter (no microphone permission, Följ rummet off or not
  possible on this output, or iOS refuses to start the input in the
  background): `.playback`, mode `.default`, `.mixWithOthers`.
- The monitor is bound after the session has its final category.

`SoundSession` is the only entry point: play a mode, stop (0.6 s fade, then
the engine stops), the sleep timer, matching and previews. Interruptions
resume through `InterruptionResume` when iOS says so and the outputs are the
same; new headphones rebuild the graph and continue; removed headphones
pause, and the sound resumes if they return within two minutes; a media
services reset rebuilds the engine. Spatial sound is used only on
headphones.

### The microphone

The microphone's samples go only into `RoomLevelTap`, which keeps one band
filtered mean square per 10 ms block in a ring. No other code reads, copies,
plays, stores or sends the samples. Följ rummet runs only with headphones: on
the phone speaker the meter would hear Tona's own sound.

## What does not ship

- From Misoki, never compiled in: FMN10TF and all inference, Core ML, ONNX
  Runtime, `HearThroughEngine`, `ReverseHearThroughGate`, the speech models,
  Sentry, pilot recording and upload, Learning, Parent, Admin and developer
  mode.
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
so the compiler checks almost none of this. The rules are:

1. **Main actor for state.** Observable types (`SoundSession`,
   `AmbientLevelMeter`, stores) are `@MainActor @Observable final class`.
   `TonaAudioEngine` is `@MainActor`. Screens, widgets and intents call
   `SoundSession` on the main actor.
2. **Real-time code** is the `AVAudioSourceNode` render block, the
   `AVAudioSinkNode` block and everything they call. It never allocates, grows
   an array, prints or logs, starts a `Task`, uses `DispatchQueue`, touches the
   main actor, loads a `weak` reference, or takes a lock other than the
   renderer's own short `NSLock` around plain assignments. It never reads a
   file or decodes audio.
3. **Build real-time blocks in a static function of a type that is not
   `@MainActor`** (for example `SoundRenderer.makeSourceNode(_:format:)`), so
   the closure is not inferred to be main-actor isolated.
4. **Hand-over is by assignment.** The main thread prepares everything
   (decoded loops, filter settings) and assigns it under the lock; the render
   thread reads it under the same lock. Old loops are released on the main
   thread, outside the lock.
5. **The meter crosses threads with numbers only.** `RoomLevelTap` writes its
   ring on the audio thread with an atomic counter; `AmbientLevelMeter` reads
   it from the main run loop.
6. **Escapes are registered.** Every `nonisolated(unsafe)` and
   `@unchecked Sendable` is on the same line as its declaration and has an
   entry in `Scripts/concurrency_escapes.json` with its status (`locked`,
   `atomic`, `queue`, `immutable` or `timing`) and the invariant that makes it
   safe. Prefer `@MainActor`, `OSAllocatedUnfairLock` or
   `Synchronization.Atomic` (iOS 18) to a new escape.
