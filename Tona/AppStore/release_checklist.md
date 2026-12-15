# Tona release runbook

The only release runbook for Tona, from the first archive to the release of
1.0. Run the sections in order, for the exact build that is submitted.
Nothing counts as done until it is done for that build. Written 2026-11-16
for M4. Since 2026-12-15 the unsigned Release build compiles and the unit
tests pass in the simulator (`tona-tests.yml`), but **nothing has been
signed, uploaded or run on a phone yet**, and every box below is open.

Only the owner builds, deploys and submits (`Tona/AGENTS.md`, the cost rule):
no app or TestFlight build and no deploy without the owner's OK in that
chat. Store texts are pasted into App Store Connect by hand; fastlane only
uploads the build (no `deliver`).

Placeholders still in the repo until section 0 is done:
`[INTEGRITETSPOLICY-URL]` (the public privacy-policy URL) and
`[SUPPORT-E-POST]` (the support e-mail address). Find every one with
`grep -rn "INTEGRITETSPOLICY-URL\|SUPPORT-E-POST" Tona docs`.

## 0. Blockers (before the first archive)

Each of these stops the first archive, the first upload or the review.

- [ ] **Privacy policy and support.** Tona has no website. App Store Connect
      requires a Privacy Policy URL and a Support URL for every language.
      Publish a privacy policy (what app_privacy.md says: no data collected,
      matches and diary on the phone, microphone for the room's level only,
      purchases through Apple, crash reports only through Apple, the
      subscription and its free trial) and a support page (the text of
      `<locale>/support.txt`), check that both answer without a login, then
      replace `[INTEGRITETSPOLICY-URL]` everywhere (the last line of every
      `<locale>/description.txt`, app_privacy.md, subscriptions.md) and
      `[SUPPORT-E-POST]` everywhere (the end of every `<locale>/support.txt`,
      the Contact line of `review_notes.txt`). Commit the change.
- [ ] **The privacy policy inside the app.** Guideline 5.1.1(i) and Apple's
      subscription rules want a link to the privacy policy in the app too,
      not only in App Store Connect. Until the URL exists, Integritet on the
      paywall and in Mer opens the in-app page (`PrivacyView`), which does
      not cover purchases, the subscription or the trial. Once the policy is
      published: add `static let privacyPolicy: URL` to
      `Tona/App/TonaLinks.swift`, and a `Link(destination:
      TonaLinks.privacyPolicy)` labelled "Integritetspolicy" (a new catalog
      key in all six languages) beside Användarvillkor on the paywall and in
      Mer › Integritet; check on a phone that both open the published policy.
      Or record a decision that the in-app page is the policy, and then add
      purchases through Apple, the subscription and its free trial to
      `PrivacyView` in all six languages.
- [ ] **App Group.** Apple Developer › Identifiers: register the App Group
      `group.com.enovira.tona`.
- [ ] **The app's App ID and profile.** App ID `com.enovira.tona` with App
      Groups on and the group chosen; create (or regenerate, if the App ID
      changed) its App Store provisioning profile with the Apple Distribution
      certificate.
- [ ] **The widget's App ID and profile.** App ID `com.enovira.tona.widgets`
      (the widget extension `TonaWidgets`) with the same App Group, and an
      App Store profile for it. Both profiles must carry the group, or the
      workflow's Import code signing step stops (it checks each profile's App
      ID and group).
- [ ] **GitHub secrets in the Tona repo** (Settings › Secrets and variables ›
      Actions; the list is at the top of `.github/workflows/deploy-tona.yml`):
      `TONA_PROVISION_PROFILE_BASE64` (the app's profile, base64) and
      `TONA_WIDGETS_PROVISION_PROFILE_BASE64` (the widget's profile, base64),
      plus, with the same values as in the Misoki repo, `BUILD_CERTIFICATE_BASE64`,
      `P12_PASSWORD`, `KEYCHAIN_PASSWORD`, `APP_STORE_CONNECT_API_KEY_ID`,
      `APP_STORE_CONNECT_API_KEY_BASE64`, `APP_STORE_CONNECT_ISSUER_ID` and
      `APPLE_TEAM_ID`. Never on disk, never in the repo.
- [ ] **App Store Connect app record** for `com.enovira.tona` under Enovira:
      the name from `name_subtitle_keywords.md` (Swedish "Tona: ljud vid
      tinnitus"), the primary language the owner chooses, a SKU. Without the
      record the lane cannot ask for the latest build number and stops before
      the archive.
- [ ] **The subscription group and the two products** as in
      `subscriptions.md`: group "Tona Plus", `com.enovira.tona.plus.yearly`
      (level 1) and `com.enovira.tona.plus.monthly` (level 2), prices,
      Family Sharing off, localized names and descriptions. The Paid Apps
      agreement, tax and banking are active.
- [ ] **The free trial's length.** App Store Connect cannot give the build
      spec's length; the two candidates are in ADR 0002. Choose one,
      set it as the free introductory offer on both products, and write the
      choice in `docs/decisions/0002-provperiodens-langd.md` and
      `subscriptions.md`. Nothing else names it: the app reads it from
      StoreKit.
- [ ] **The name.** Creating the record reserves "Tona" only if App Store
      Connect accepts it (an unrelated app "Tona: Shade Match" exists in
      another category). Check that "Tona" is free as a trademark for
      software in Sweden (PRV) and the EU (EUIPO), in class 9 and any other
      class an adviser names, before launch.
- [ ] **Medical-device wording review (the owner's own).** Read every store
      text in all six languages (name, subtitle, keywords, description,
      promotional text, support text, screenshot captions, the subscription
      names and descriptions, review_notes.txt) and the app's own texts
      against the EU medical-device rules (Regulation (EU) 2017/745; the
      Commission's guidance MDCG 2019-11 on software). The line is drawn by
      what Tona claims: only the Skriv column of AGENTS.md rule 8, nothing
      from the Skriv inte column, no claim of an effect on tinnitus or
      hearing. Sign it off in section 9.
- [ ] **Mixkit licence.** Confirm that the Mixkit Sound Effects Free License
      allows the seven background recordings
      (`Tona/Resources/Soundscapes/Background`) in a paid iPhone app
      (`docs/third-party/MaskingSounds-NOTICE.txt`). If it does not, replace
      them and run `Tona/Scripts/make_pitch_fit.py` again. Section 3's
      Content Rights answer depends on this item.
- [ ] **Workflows on the default branch.** `deploy-tona.yml` (and
      `tona-tests.yml`, which it calls with `run_tests`) must be on `main`
      before GitHub lets anyone start them. Merge the release branch first.

## 1. Build

- [ ] The owner's OK to build, in that chat.
- [ ] The local checks pass on the commit that is built (from the repo root):
      `python Tona/Scripts/localization_audit.py check` (silent, exit 0) and
      `python -m unittest discover -s Tona/Scripts -p "test_*.py"` (with the
      store-text tests: lengths, the three files per language, review notes
      at most 4,000 characters, the forbidden-claims list).
- [ ] Start `deploy-tona.yml` with **`run_tests: true`** (the default is
      false) and leave `build_number` empty. Submit only a build whose
      `verify-tona` job is green. If the lane stops with "App Store Connect
      svarade inte om senaste byggnumret", run it again, or enter a
      `build_number` higher than the latest build in TestFlight. The first
      build is 1.
- [ ] The first compile will find errors (no compiler has seen the code):
      fix them on a branch, run the local checks again, and change the
      statuses in `Tona/SPEC.md` in the same commit.
- [ ] The lane checked that no `onnxruntime` or `Sentry` framework is in the
      IPA; `PlugIns/TonaWidgets.appex` is in it.
- [ ] The run's artifact `tona-dsyms-<run number>` (90 days) holds the dSYMs
      for reading Apple's crash reports.

## 2. Device test (TestFlight)

- [ ] Walk through `docs/testchecklista.md` on a physical iPhone with
      exactly this build, as an App Store user: no `-TonaPlusUnlocked`,
      purchases with a sandbox tester.
- [ ] Listen yourself to the matching, the octave check and the noise band:
      the app stands or falls here, and no session can hear it.
- [ ] A whole night of Somna with the screen locked, with a call in the
      middle, headphones switched, with and without Följ rummet, and one
      night on the phone speaker. Note the battery and set the battery
      target.
- [ ] Purchase, restore and an offer code in the sandbox (the M4 acceptance
      criterion), and the paywall's error with Försök igen on a first launch
      in Airplane Mode.
- [ ] Every blocker, crash and sound-route finding is fixed, and the test is
      repeated if the binary changes.

## 3. The store record

- [ ] Name, subtitle and keywords per language from
      `name_subtitle_keywords.md`: English (U.S.), Swedish, German, Dutch,
      Spanish (Spain), French (France).
- [ ] Description and promotional text from `<locale>/description.txt` and
      `<locale>/promotional_text.txt` (folders `en-US`, `sv`, `de-DE`,
      `nl-NL`, `es-ES`, `fr-FR`). Each description ends with the Terms of Use
      line (Apple's standard EULA,
      https://www.apple.com/legal/internet-services/itunes/dev/stdeula/) and
      the privacy-policy URL.
- [ ] Support URL and Privacy Policy URL in every language (section 0).
- [ ] Screenshots as in `screenshots.md`, in every language.
- [ ] The 1024 x 1024 opaque app icon in
      `Tona/Resources/Assets.xcassets/AppIcon.appiconset` is the production
      icon.
- [ ] Category: the owner chooses (Health & Fitness fits a sound and
      well-being app); not Medical.
- [ ] App Information › Content Rights: Yes, Tona contains third-party
      content (the Freesound CC0 recordings and the seven Mixkit recordings
      in `docs/third-party/MaskingSounds-NOTICE.txt`). Confirm that Enovira
      has the necessary rights only once section 0's Mixkit licence item is
      done.
- [ ] Copyright on the version page: the owner decides the year and the
      holder (for example "2026 Enovira AB").
- [ ] Age rating from the actual content: no user-generated content, no web
      browsing, no ads, no gambling; answer the health and wellness question
      as it is (a wellness app about tinnitus that gives no medical advice
      beyond seeing healthcare).
- [ ] Export compliance: no non-exempt encryption, as
      `ITSAppUsesNonExemptEncryption = false` in `Info.plist` says.
- [ ] Pricing and Availability: the app is free to download (Tona Plus is
      bought inside). Untick iPhone and iPad apps on Apple silicon Macs and
      Apple Vision Pro (Tona is iPhone only and untested there).
- [ ] App Review information: no sign-in needed; the owner's contact
      details are entered in App Store Connect, never in the repo.
- [ ] Review notes: paste the whole of `review_notes.txt` (after
      `[SUPPORT-E-POST]` is replaced; at most 4,000 characters) for every
      submitted build.

## 4. App Privacy

- [ ] App Store Connect › App Privacy: the app does not collect data
      (label "Data Not Collected"), no tracking, the Privacy Policy URL.
      Reasoning per data flow: `app_privacy.md`.
- [ ] The answer matches the privacy manifests in the archive:
      `Tona/Resources/PrivacyInfo.xcprivacy` and
      `Tona/Widgets/Extension/PrivacyInfo.xcprivacy` declare no collected
      data types and no tracking (Xcode Organizer's privacy report of the
      archive shows the same).
- [ ] Nothing in the build sends data: no `URLSession`, no web view, no
      Swift package, no SDK (`Tona/Scripts/test_excluded_subsystems.py`
      passes). If anything here ever changes, redo app_privacy.md, the
      manifests, the answer and the privacy policy in the same release.
- [ ] Re-read Apple's "App privacy details" page for the point about
      App Analytics and other Apple services (app_privacy.md) and confirm the
      answer still holds.

## 5. Subscriptions

- [ ] Both products are Ready to Submit and attached to this app version
      (the first subscriptions go to review with a version), each with its
      localized names, descriptions and a review screenshot of the paywall.
      The whole app is behind the paywall: without approved products App
      Review cannot get past it.
- [ ] The free trial is set up on both products, with the chosen length,
      in every storefront.
- [ ] Family Sharing is off on both.
- [ ] Billing Grace Period may be turned on (access trusts
      `Transaction.currentEntitlements`).
- [ ] Offer codes as in `subscriptions.md` (sandbox codes tested in
      section 2; one-time codes made for the people who need them).
- [ ] The Sweden and United States prices are 599 kr / 49.99 USD (yearly)
      and 79 kr / 5.99 USD (monthly), and the other storefronts look right.

## 6. Product and safety

- [ ] The three texts are in the app (the welcome page and Om appen): Tona
      does not replace care; new, one-sided or pulsing tinnitus and sudden
      hearing loss should be examined by healthcare; keep the sound at a
      comfortable level.
- [ ] The medical-device wording review (section 0) is signed off for this
      build's texts.
- [ ] No text in the app, the store or the review notes names a number of
      days for the free trial, and the paywall shows a trial only to an
      eligible account.
- [ ] Levels are never shown as sound pressure (dB SPL) and nothing reads as
      a hearing measurement.
- [ ] Sound credits in Om appen; `docs/third-party/MaskingSounds-NOTICE.txt`
      and `Resources/Soundscapes/Lab/CREDITS.txt` are current.

## 7. TestFlight and the M5 test

- [ ] Give the build to a limited internal TestFlight group first.
- [ ] Then an external group of 10 to 20 people with tinnitus (needs Beta
      App Review: what to test and the test information in App Store
      Connect). TestFlight purchases are not charged; testers need no code.
- [ ] M5 decision: at least half use Tona three nights in a row, and
      someone says they would pay. If testers do not come back at night, the
      sound or the matching is redone, not the store page.

## 8. Submission and release

- [ ] Submit exactly the gated build, with the products attached, only when
      every box above is checked.
- [ ] Manual release (or a phased release the owner approves); never an
      automatic release from CI.
- [ ] After a rejection: fix, repeat the sections the change touches, and
      add a row below.

## 9. Sign-off per build

One row per build that goes to App Review. "Result" is Godkänd, Avslagen
(with the reason) or Stoppad (why).

| Build number | Date | Who | Sections 0–8 done | Wording review | Result |
| --- | --- | --- | --- | --- | --- |
| | | | | | |
