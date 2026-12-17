# Tona cost control

Owner's rule, the same as Misoki's (clarified 2026-09-28) and repeated in
Tona's build spec (2026-11-15): tests are permitted, but do not start app
builds or TestFlight releases without the owner's OK in that chat. An
ordinary request to fix or implement a feature does not authorize a build or
deployment.

Use test-only commands. Do not dispatch `deploy-tona.yml`, and do not
dispatch `tona-tests.yml` either: its macOS job builds the app. Neither
workflow has a push or pull_request trigger, so pushing and opening a PR start
nothing; keep it that way. Code changes and read-only inspection may
continue. Clearly label unbuilt changes. Do not claim device testing without
physical validation.

## Before every commit and PR (local checks, no CI)

The owner does not run tests automatically in CI. Run these from the
repository root with Python 3.9 or later (standard library only); they only
read files. Say in the PR that they passed.

- **Texts.** Swedish text is the key in `Resources/Localizable.xcstrings`
  (the keys stay Swedish). After adding or changing any user-visible text, add
  en, de, nl, es and fr, then run
  `python Tona/Scripts/localization_audit.py check` (silent, exit 0) and
  `python -m unittest discover -s Tona/Scripts -p test_localization_audit.py`.
- **Saved settings.** Every persisted key starts with `tona.` and is listed
  with owner, type and default in `Scripts/settings_keys.json`. A new key
  needs an entry; a key that replaces another needs a migration with a
  fallback and a test, so existing users keep their settings. Run
  `python -m unittest discover -s Tona/Scripts -p test_settings_keys.py`.
- **Threading.** A new `nonisolated(unsafe)` or `@unchecked Sendable`, on the
  same line as its declaration, needs its status and invariant in
  `Scripts/concurrency_escapes.json` (rules in `ARCHITECTURE.md`). Run
  `python -m unittest discover -s Tona/Scripts -p test_concurrency_escapes.py`.

All of them at once, together with the guard against excluded Misoki code
(`test_excluded_subsystems.py`):

```
python Tona/Scripts/localization_audit.py check
python -m unittest discover -s Tona/Scripts -p "test_*.py"
```
