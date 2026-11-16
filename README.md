# Tona

Tona is an iPhone app by Enovira AB with sound that makes tinnitus easier to
live with. The user matches their tone in about two minutes (tone, noise or
hiss; pitch, ear and level) and gets a sound built around it: a nature sound
plus a soft noise band at their pitch, for when it rings (Det tjuter nu), to
fall asleep (Somna) and to focus (Fokus). A diary follows how the user feels
over time. Tona Plus is a subscription with a free trial, whose length is
set in App Store Connect (`docs/decisions/0002-provperiodens-langd.md`).
Nothing leaves the phone.

Tona is not a treatment and does not replace care. Status (2026-11-16):
M0 to M4 are written (sound, matching, Hem, sleep and diary, widgets and
Siri, Tona Plus and the store texts in six languages); nothing has been
compiled or run on a phone yet, and nothing is set up in App Store Connect;
see `Tona/SPEC.md`.

## What is where

| Path | What it is |
| --- | --- |
| `Tona/` | The iOS app (Swift, SwiftUI, XcodeGen spec `Tona/project.yml`) and its widget extension (`Tona/Widgets/`) |
| `TonaTests/` | The app's unit tests (Swift Testing) |
| `Tona/Scripts/` | The local checks: texts, saved keys, threading, excluded code, store texts |
| `Tona/AppStore/` | Store texts in six languages, review notes, App Privacy, subscriptions, screenshots and the release runbook (never bundled) |
| `fastlane/`, `.github/workflows/`, `scripts/`, `Gemfile` | The release chain (TestFlight), started by hand |
| `docs/decisions/` | Decision records (ADR) |
| `docs/testchecklista.md` | The device walk-through before a release (Swedish) |
| `docs/misoki-kopior.md` | Every file copied from Misoki (commit `2c4107c7`) |
| `docs/third-party/` | Sources and licences of the bundled sounds |

## Read next

- `AGENTS.md`: repo rules (Swedish). `Tona/AGENTS.md`: no builds or deploys
  without the owner's OK.
- `Tona/SPEC.md` and `Tona/ARCHITECTURE.md`: what the app does and how sound
  flows.
- `docs/decisions/0001-tona-eget-repo.md`: why Tona is its own repository with
  copies from Misoki.

## Tests

- The local checks (standard-library Python 3.9+), run from the repo root:
  `python Tona/Scripts/localization_audit.py check` and
  `python -m unittest discover -s Tona/Scripts -p "test_*.py"`
- Swift tests run on a Mac (Xcode, scheme Tona) or in the hand-started
  `tona-tests.yml`.

No workflow in `.github/workflows` has a push or pull_request trigger; each
is started by hand.
