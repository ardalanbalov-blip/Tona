# Tona Plus subscriptions

Tona Plus is the only thing Tona sells. There is no free tier: the first run
(welcome, matching and 20 seconds of Ditt ljud) plays without it, and after
that every sound needs Tona Plus. Both plans start with a free trial (an
introductory offer). Free access for testers and partners is given with App
Store offer codes. Family Sharing is off.

Status 2026-11-16: nothing is set up in App Store Connect yet, and the M4
code (`Core/Purchases/TonaPlusStore.swift`, `Features/Paywall/`) is unbuilt.
Prices are the build spec's starting point.

## App Store Connect setup (must match the code exactly)

The app record `com.enovira.tona` under Enovira must exist first
(release_checklist.md, section 0).

**Subscription group:** a new group in Tona's own app record, reference name
`Tona Plus`. It is separate from Misoki's group (`com.misoki.miso.premium`,
in Misoki's record): nobody's Misoki subscription unlocks Tona, and a free
trial used in one app does not count in the other.

**Products** (the IDs live in `TonaPlusProduct`, `Core/Purchases/TonaPlusStore.swift`):

| Level | Product ID | Reference name | Duration | Sweden | United States |
| --- | --- | --- | --- | --- | --- |
| 1 | `com.enovira.tona.plus.yearly` | Tona Plus yearly | 1 year | 599 kr | 49.99 USD |
| 2 | `com.enovira.tona.plus.monthly` | Tona Plus monthly | 1 month | 79 kr | 5.99 USD |

- **Level order:** the yearly plan is level 1 (the most), the monthly plan
  level 2 (Edit Order in the group). The app also lists the yearly plan first
  and preselects it.
- **Prices:** set the Sweden price and check the United States price, then
  check the other storefronts App Store Connect fills in. The app never shows
  a price of its own: it shows StoreKit's `displayPrice` in the buyer's
  currency.
- **Family Sharing:** off on both products. Apple does not let it be turned
  off again once it is on, so leave the switch alone.
- **Billing Grace Period:** may be turned on. Access trusts
  `Transaction.currentEntitlements`, where StoreKit keeps a subscription in
  grace period, so a subscriber whose renewal Apple is retrying keeps the
  sound.
- **Availability:** every storefront where the app is sold.
- **Review information** on each product: a screenshot of the paywall from a
  sandbox build, and the note "Tona Plus unlocks all sound after the first
  run; see the app's review notes."
- **Agreements:** the Paid Apps agreement, tax and banking must be active, or
  StoreKit returns no products and the paywall shows only its error with
  Försök igen.

## Introductory offer: the free trial

On **both** products: Subscription Prices › introductory offer, all
storefronts, start now, no end date, type **Free**, the same duration on
both.

- **Lengths App Store Connect offers** for a free trial: 3 days, 1 or 2 weeks,
  1, 2, 3 or 6 months, or 1 year (Apple's help page "Set up introductory
  offers for auto-renewable subscriptions", read 2026-11-16). The build
  spec's 4 days is **not** offered.
- **Decision:** the owner chooses **3 days or 1 week** and enters the choice
  in `docs/decisions/0002-provperiodens-langd.md` (ADR 0002). Chosen length:
  _not chosen yet_.
- **Eligibility:** Apple gives each person one introductory offer per
  subscription group. Someone who had the trial on the monthly plan gets no
  trial on the yearly plan, and the other way round. The app asks StoreKit
  (`isEligibleForIntroOffer`, `TonaPlusStore.trialEligible`) and promises a
  trial only when StoreKit says yes; it is false until StoreKit answers.
- **No number anywhere else:** the app reads the length from StoreKit
  (`introductoryOffer.period` with `paymentMode == .freeTrial`, through
  `TonaPlusRules.freeTrialPeriod` and `TonaPlusRules.trialLength`) and shows
  it in the app's language. No store text, screenshot, product name or
  description, review note or app string names a number of days. A later
  change of length therefore needs no new build: end the old offer and set up
  the new one.
- **After the trial** the subscription renews at the plan's price unless it
  is cancelled at least 24 hours before the trial ends. The paywall says so in
  normal text colour, with the price.

## Localized names and descriptions

Enter these under the group (App Store Localization: display name, and the
app name as it is) and under each product (display name and description).
Short, from the Skriv column of AGENTS.md rule 8, no trial length, no price.
Display names are at most 30 characters and descriptions at most 45 (keep to
whatever limit App Store Connect shows beside the field). If App Store
Connect refuses a character, write the name without it and note it here
(Apple's reference page for subscription information lists control
characters, markup, emoji, diacritics and special characters as not allowed
in display names, so å, ä, é and ñ may be refused there; the descriptions
are a separate field).

| Language | Group display name | Yearly: display name | Yearly: description | Monthly: display name | Monthly: description |
| --- | --- | --- | --- | --- | --- |
| Swedish | Tona Plus | Tona Plus årsvis | Ljud anpassat efter din tinnitus, per år | Tona Plus månadsvis | Ljud anpassat efter din tinnitus, per månad |
| English (U.S.) | Tona Plus | Tona Plus Yearly | Sound tailored to your tinnitus, per year | Tona Plus Monthly | Sound tailored to your tinnitus, per month |
| German | Tona Plus | Tona Plus jährlich | Klang passend zu deinem Tinnitus, pro Jahr | Tona Plus monatlich | Klang passend zu deinem Tinnitus, pro Monat |
| Dutch | Tona Plus | Tona Plus per jaar | Geluid afgestemd op je tinnitus, per jaar | Tona Plus per maand | Geluid afgestemd op je tinnitus, per maand |
| Spanish (Spain) | Tona Plus | Tona Plus anual | Sonido adaptado a tus acúfenos, al año | Tona Plus mensual | Sonido adaptado a tus acúfenos, al mes |
| French (France) | Tona Plus | Tona Plus annuel | Un son adapté à vos acouphènes, à l'année | Tona Plus mensuel | Un son adapté à vos acouphènes, au mois |

The descriptions use the app's own words for tinnitus in each language
(acúfenos, acouphènes) and the Skriv phrase "anpassat efter hur din tinnitus
låter", shortened to fit.

## Offer codes for testers

Created in App Store Connect under a subscription (the yearly plan), Offer
Codes. A redeemed code is a normal subscription for StoreKit, so it appears in
`Transaction.currentEntitlements` and unlocks Tona like a purchase.

1. **Sandbox codes first:** one-time sandbox codes (10 to 10,000, valid for
   up to six months) to test the redemption flow on a phone with a sandbox
   account (iOS 16.3 or later).
2. **One-time use codes**, type Free, for the people who test the App Store
   version and for partners. Customer eligibility: new and expired
   subscribers. One-time codes expire at most six months after they are
   created; make a new batch when they run out.
3. Optionally a **custom code** with an expiry date, for a group the owner
   chooses.

Codes are redeemed in the app (Lös in kod on the paywall and under Mer ›
Abonnemang, after the renewal-terms alert) or through Apple's redemption
link. After the free period a code renews at the plan's price unless it is
cancelled. Whether a person who redeemed a code can still get the free trial
is StoreKit's answer; the app only shows what StoreKit says.

TestFlight testers (M5) need no code: purchases in TestFlight builds use the
sandbox and are not charged. A tester whose sandbox subscription has ended
sees the paywall again and subscribes again at no cost.

## Sandbox testing

- **Testers:** App Store Connect › Users and Access › Sandbox › Testers.
  Use an e-mail address that is not an Apple Account. Make one tester with
  the Sweden storefront (prices in kronor) and one with the United States
  storefront (USD).
- **On the phone, a TestFlight build** (the one `docs/testchecklista.md`
  requires): it always buys in the sandbox but never asks for a sandbox
  tester. While the phone's own Apple Account is signed in to Media &
  Purchases, purchases go to that account, and the tester's storefront,
  renewal rate and Clear Purchase History do not apply. Before the first
  purchase: turn on Developer Mode (Settings › Privacy & Security ›
  Developer Mode), sign out of Settings › your name › Media & Purchases,
  then sign in with the tester under Settings › Developer › Sandbox Apple
  Account.
- **On the phone, a build from Xcode:** sign in with the sandbox tester when
  the first purchase asks; iOS 18 then lists it under Settings › Developer ›
  Sandbox Apple Account.
- **Subscriptions outside the app:** a sandbox subscription is managed under
  Settings › Developer › Sandbox Apple Account › Manage › Subscriptions (for
  example, resubscribing after it has expired), not under Settings › your
  name › Subscriptions.
- **Renewal rate:** Users and Access › Sandbox › the tester › Subscription
  Renewal Rate (default: one month renews every five minutes; the free trial
  is shortened the same way). Auto-renewal stops after 12 renewals, and the
  subscription then expires: the next time Tona comes to the front, the
  paywall returns and the sound stops.
- **The trial is once per group per Apple Account**, also in the sandbox. To
  see the trial line again with the same tester, clear its purchase history:
  Users and Access › Sandbox › select the tester › Clear Purchase History
  (cannot be undone), or on the phone Settings › Developer › Sandbox Apple
  Account › Manage › Clear Purchase History, then sign out of the sandbox
  account (that clears the phone's cached purchases) and sign in again.
  Clearing can take a while; a new sandbox tester is the sure way.
- **What to test:** the list in `docs/testchecklista.md`, section 12 (trial
  line only when eligible, purchase, restore, code, the error with Försök
  igen in Airplane Mode, expiry, Mer › Abonnemang).
- **StoreKit configuration file:** none exists in the repo (it needs Xcode on
  a Mac). One can be added later and attached to the scheme's Run action for
  local tests without App Store Connect. It is also the only way to approve
  or decline an Ask to Buy request (Xcode's Transaction Manager): the
  sandbox can only leave a purchase pending, so the checklist tests only
  that.

## The unlock argument (`-TonaPlusUnlocked`)

`TonaPlusRules.unlockArgument`. Launched with `-TonaPlusUnlocked` (Xcode ›
the scheme's Run › Arguments Passed On Launch, or a UI test's
`launchArguments`), Tona skips the paywall. It is honoured only in Debug and
sandbox builds (TestFlight, Xcode): `TonaPlusRules.bypassAllowed` needs
`ListeningBuildFeatures.experimentsAvailable`, which is false for an App
Store build (Apple's signed app transaction says production, or the receipt
is not a sandbox receipt). Use it for UI tests and screenshots, never as a
way to give anyone access: that is what offer codes are for.

## Before release

The same points are in release_checklist.md, sections 0 and 5.

- The privacy policy at `[INTEGRITETSPOLICY-URL]` describes the subscription,
  the free trial and that purchases go through Apple; the Terms of Use are
  Apple's standard EULA
  (https://www.apple.com/legal/internet-services/itunes/dev/stdeula/), linked
  in the paywall and at the end of every store description.
- Both products are Ready to Submit, attached to the app version, with the
  localized names, descriptions and a review screenshot.
- The free trial is set up on both products with the chosen length.
- App Review notes: `review_notes.txt`.
