# ADR 0002: Provperiodens längd väljs i App Store Connect, inte i koden

## Status

Gäller från M4 (2026-11-16) för koden och texterna. Själva längden väljer
ägaren i App Store Connect före första inskicket och skriver in den här:

**Vald längd:** _ej vald än_ (3 dagar eller 1 vecka).

Obyggt: ingenting i Tona är kompilerat eller provat på en telefon ännu, och
ingen provperiod är upplagd i App Store Connect.

## Kontext

Byggspecen (2026-11-15) säger att båda planerna i Tona Plus har fyra dagars
gratis provperiod som introduktionserbjudande, och att provperiodens längd
("4 mot 7 dagar") är en av två saker som ska testas tidigt.

App Store Connect kan inte ge fyra dagar. För en gratis provperiod finns
3 dagar, 1 eller 2 veckor, 1, 2, 3 eller 6 månader och 1 år (Apples
hjälpsida "Set up introductory offers for auto-renewable subscriptions", läst
2026-11-16). En person får ett introduktionserbjudande per
prenumerationsgrupp: den som har haft provperioden på månadsplanen får ingen
på årsplanen.

En längd som står i appen eller i butiken kan bli fel så fort erbjudandet
ändras i App Store Connect, och ett löfte om en provperiod som köparen inte
får bryter mot App Review 3.1.2.

## Beslut

- **Ägaren väljer 3 dagar eller 1 vecka**, samma längd på båda produkterna
  (`com.enovira.tona.plus.yearly` och `com.enovira.tona.plus.monthly`), och
  skriver in valet under Status här och i `Tona/AppStore/subscriptions.md`.
- **Appen läser längden från StoreKit.** Betalväggen tar
  `introductoryOffer.period` (bara när `paymentMode` är `.freeTrial`) genom
  `TonaPlusRules.freeTrialPeriod` och `TonaPlusRules.trialLength`, och skriver
  längden i appens språk. Raden och knappens provperiodstext syns bara när
  StoreKit säger att kontot kan få erbjudandet (`TonaPlusStore.trialEligible`,
  falskt tills StoreKit har svarat).
- **Ingen text nämner antalet dagar**: inte appens texter, inte
  butikstexterna, skärmdumparna, produkternas namn och beskrivningar eller
  granskningsanteckningarna. Bara App Store Connect, det här beslutet och
  `subscriptions.md` nämner längden.

## Alternativ

- **3 dagar.** Närmast specens fyra. Kortare tid till första betalningen.
  Den som börjar på kvällen hinner prova Somna två eller tre nätter innan
  provperioden tar slut.
- **1 vecka.** Specens andra längd i testet (7 dagar). Fler nätter att prova
  Somna på innan första betalningen, men senare första intäkt.
- **4 dagar.** Går inte i App Store Connect.
- **Längden hårdkodad i appen eller i butikstexten.** Avvisat: den blir fel
  när erbjudandet ändras, och appen kan då lova något StoreKit inte ger.

## Konsekvenser

- **Byte utan bygge.** Längden kan bytas utan ny version: avsluta det gamla
  erbjudandet och lägg upp ett nytt i App Store Connect. Det nya gäller nya
  erbjudanden.
- **Testet blir "3 dagar mot 1 vecka".** Det görs genom att byta längd mellan
  perioder och jämföra andelen som startar provperiod och andelen som går
  vidare till betalning i App Store Connect.
- **Texter som sa fyra dagar** rättades i samma milstolpe (M4):
  `README.md`, `AGENTS.md` (Det bara ägaren gör, punkt 2 och 3) och
  `Tona/SPEC.md` (Tona Plus).
- **Testchecklistan** (`docs/testchecklista.md`, avsnitt 12) provar att
  provperiodsraden bara syns när kontot kan få erbjudandet, och att den visar
  den längd App Store Connect har.
