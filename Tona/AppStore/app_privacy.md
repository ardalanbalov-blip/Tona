# App Privacy: Tona

The answer for App Store Connect › App Privacy, and the reasoning behind it,
data flow by data flow. Written 2026-11-16 for M4 from the code at M3
(`16acc3d`) and the M4 contract. **Unbuilt:** nothing in Tona has been
compiled or run on a phone, so check this page against the final archive
before submitting (release_checklist.md, section 4).

## The answer

- **Data collection:** the app does not collect data. The product page then
  shows the label **Data Not Collected**.
- **Tracking:** no. Tona has no tracking domains, no advertising identifier
  and no third-party code.
- **Privacy Policy URL:** required for every app, also one that collects
  nothing: `[INTEGRITETSPOLICY-URL]` (a blocker until the owner publishes the
  page, release_checklist.md section 0).

This answer must match the privacy manifests, which already say the same:
`Tona/Resources/PrivacyInfo.xcprivacy` and
`Tona/Widgets/Extension/PrivacyInfo.xcprivacy` have
`NSPrivacyTracking` false, no tracking domains and an empty
`NSPrivacyCollectedDataTypes`. Their required-reason APIs (UserDefaults:
CA92.1 for the app's own settings, 1C8F.1 for the App Group shared with the
widget extension; system boot time: 35F9.1 for elapsed-time measurement in the
app) are about API use on the phone, not data collection.

## Apple's definitions (checked 2026-11-16)

From Apple's page "App privacy details on the App Store"
(https://developer.apple.com/app-store/app-privacy-details/), in short:

- **Collect** means transmitting data off the device so that the developer or
  its partners can access it "for a period longer than" what serving the
  request in real time needs.
- Data "processed only on device" is not collected and is not disclosed.
- The developer is "not responsible for disclosing data collected by Apple".
  The same section says that data a developer collects about its app from
  Apple frameworks or services (the page's examples are MapKit, CloudKit and
  App Analytics) must be disclosed.
- Third-party SDKs count as the developer's partners: their practices must be
  declared too. Tona has none.
- Payment info that a payment service handles, where the developer never has
  access to it, is not collected.

Apple's page does not name the "Data Not Collected" label itself; it is what
App Store Connect shows when the answer is that no data is collected.

## Every data flow

| Data flow | What happens | Why it is not collection |
| --- | --- | --- |
| Microphone (Följ rummet) | Only while Följ rummet runs, with headphones, in a mode started in the foreground. `RoomLevelTap` band-filters the samples and keeps one mean square per 10 ms block in a ring of numbers in memory; `AmbientLevelMeter` takes a 3-second median and turns it into a level offset. No sample is played, copied, written to a file or sent. No `AVAudioRecorder`, no `AVAudioFile(forWriting:)`, no network code (`Scripts/test_excluded_subsystems.py`). | Processed only on device and never transmitted. No audio data exists outside memory, and the level numbers are dropped when the sound stops. |
| Headphone motion (Naturlig rymd) | With supported headphones, the head pose (`ListeningHeadTracker`, `ListeningHeadPose`) steers the spatial renderer while the sound plays. Nothing is stored or sent (`NSMotionUsageDescription` says so). | Processed only on device. |
| Tinnitus profiles (matchings) | Kind, pitch, ear, matched level and date in `Application Support/Tona/profiles.json` on the phone. Kept in the phone's own device backup (iCloud or a computer) when the user has backups on; deleted with the app. | Never transmitted by Tona. The user's own backup is not accessible to Enovira. Health data would be declared if it left the phone; it does not. |
| Diary | Daily ratings 1 to 5, notes and nights with sound in a SwiftData store, `Application Support/Tona/diary.store`, with `cloudKitDatabase: .none`. In the user's device backup like the profiles; deleted with the app. There is no export, share or sync. | Never transmitted by Tona; Enovira cannot access it. See the GDPR remark below. |
| Matching statistics | `MatchingStats` counts started, completed and skipped matchings in UserDefaults (`tona.matching.stats.v1`). Nothing shows them and nothing sends them. | Processed only on device. Product interaction would be declared if it were sent; it is not. |
| Settings | UserDefaults keys `tona.*` (sound, speaker, appearance, sleep length, declined external microphones, first run) and `AppleLanguages` for Mer › Språk. | Stored only on the device. |
| Widget state | What plays now (mode, title, symbol, timer start and end) in the App Group `group.com.enovira.tona` (`tona.widget.state`), read by Tona's own widget extension on the same phone. | Shared between two parts of Tona on the device; never transmitted. |
| Siri, Shortcuts, controls, Live Activity | App Intents run in Tona's process on the phone and reach the sound through `TonaCommands`. Siri's speech handling is Apple's. Tona receives only the intent and its mode. | Nothing leaves the phone through Tona; what Siri processes is data collected by Apple, if any. |
| Purchases and the free trial | StoreKit 2: Apple shows the price, takes the payment, runs the free trial and renews. The app reads verified transactions on the phone (`Transaction.currentEntitlements`, `isEligibleForIntroOffer`) to unlock Tona Plus and to show the trial only when the account is eligible. Tona has no server, so no receipt or transaction is sent to Enovira. | Apple collects the purchase, not Tona. Payment info is handled by Apple and never reaches Enovira. Sales and subscription reports in App Store Connect are Apple's. |
| Offer codes | Redeemed in Apple's own sheet (`.offerCodeRedemption`) or through Apple's redemption link; the app only refreshes its entitlement afterwards. | Handled by Apple. |
| Crash reports and diagnostics | No crash SDK and no analytics. Apple's own crash and energy reports reach App Store Connect and Xcode only from users who chose to share them with app developers; TestFlight feedback is Apple's too. Tona's own log (`TonaLog`, `os.Logger`) stays in the device log. | Data collected by Apple, not by Tona. Nothing from Tona is transmitted. |
| App Store Connect statistics | The owner reads Apple's aggregated figures (trial starts, conversions, renewals, search terms, App Analytics). Tona adds no code for them and receives no per-user data. | Apple collects these. Because Apple's page names App Analytics in the heading about Apple services, the owner re-checks this point at each submission (release_checklist.md, section 4). |
| Network | None. No `URLSession`, no web views, no third-party SDKs or Swift packages (`project.yml` has no `packages:`). The paywall's terms link opens Apple's standard EULA in the browser; the privacy page opens inside the app. | No transmission by Tona exists. |

## Why the label holds

Every flow above stays on the phone or is handled by Apple. Tona has no
account, no server and no network code, so nothing is transmitted "off the
device" in a way Enovira or a partner can access. That is the whole of
Apple's test for collection. The in-app privacy page (Mer › Integritet) says
the same in plain words.

## GDPR remark

The diary (ratings and notes about how the user feels with tinnitus) and the
tinnitus profiles are health data in the GDPR sense even when they stay on
the phone. As long as nothing leaves the phone, Enovira in practice processes
no personal data. That changes the day any of these is added: sync, an
export or backup to a server, an account, analytics, a crash SDK or any other
network code. In that release, before it ships:

- the App Privacy answer changes (Health and possibly other types, linked to
  the user, with their purposes), and so do both privacy manifests;
- the privacy policy at `[INTEGRITETSPOLICY-URL]` and Mer › Integritet change;
- the GDPR rules for health data start to apply to Enovira's processing.

The privacy policy for 1.0 should say that Tona collects nothing, that the
matchings and the diary stay on the phone (and in the user's own backup),
that the microphone only measures the room's level, that purchases go
through Apple, and that crash reports come only through Apple.
