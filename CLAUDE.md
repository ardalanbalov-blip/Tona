# Tona — context for Claude Code

The product is the iPhone app in `Tona/`, by Enovira AB: sound that makes
tinnitus easier to live with. The user matches their tone, then plays a sound
built around it (a nature sound plus a noise band at their pitch) when it
rings, to fall asleep, or to focus. Swift and SwiftUI, Swift 5.10, iOS 18
minimum, generated with XcodeGen from `Tona/project.yml` (never edit the
generated Xcode project). No third-party dependencies at all, and nothing
leaves the phone: no account, no server, no analytics, no crash SDK.

This is its own repository. Much of the code is copied from Misoki (Enovira's
misophonia app) at commit `2c4107c7`; each copy says so on its first line and
is listed in `docs/misoki-kopior.md`. Never edit the Misoki repository from
Tona work.

Releases go through `.github/workflows/deploy-tona.yml` and the fastlane lane
`tona`, started by the owner only.

## Read first, in this order

1. `AGENTS.md` (Swedish): repo rules, code conventions, the local checks, the
   microphone rule and the wording rule (no medical claims).
2. `Tona/AGENTS.md`: the cost rule. No app or TestFlight build and no deploy
   without the owner's OK in that chat.
3. `Tona/SPEC.md` (what the app does, and what is still unbuilt) and
   `Tona/ARCHITECTURE.md` (the audio chain and the threading rules).
4. `docs/decisions/README.md` (decision records) and `docs/misoki-kopior.md`.

## Local checks (before every commit)

```
python Tona/Scripts/localization_audit.py check
python -m unittest discover -s Tona/Scripts -p "test_*.py"
```
