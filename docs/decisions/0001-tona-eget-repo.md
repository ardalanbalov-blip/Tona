# ADR 0001: Tona i ett eget repo, med kopior från Misoki

## Status

Gäller. Beslutat av ägaren 2026-11-15. Obyggt: ingenting i Tona är
kompilerat eller provat på en telefon ännu.

## Kontext

Byggspecen för Tona (2026-11-15) sa att Tona skulle bli en egen app i
Misoki-monorepot, i mappen `Tona/`, med de återanvända filerna kopierade från
Misoki utan delat paket, så att Misoki inte rörs alls av bygget.

Misoki-monorepot innehåller också Misokis server och webbplats,
träningsverktygen, frysta äldre appar, ett tjugotal workflows och en Fastfile
som delas mellan apparna. En ny app där skulle dela den infrastrukturen: en
ändring i den delade Fastfile eller i `.gitignore` skulle röra Misoki, och
Tonas releaser, secrets och beslut skulle blandas med Misokis.

Tona behöver bara en liten del av Misoki: uppspelningen (ljudslingor, nivå
och begränsare), mikrofonintaget, livscykeln (avbrott och byte av ljudväg),
köpen, designen, språken, kontrollskripten och releasekedjan.

## Beslut

- **Eget repo.** Tona ligger i ett eget git-repo
  (Tona-repot på GitHub), inte i Misoki-monorepot. Misoki-repot
  rörs inte av arbetet i Tona.
- **Kopior, inget delat paket.** Koden som återanvänds kopieras från Misoki
  commit `2c4107c7`. Varje kopierad textfil har en källrad överst:
  `Kopierad från Misoki: <sökväg> @ 2c4107c7`, `Kopierad (utdrag) från Misoki`
  när bara en del är kvar, eller `Mönster från Misoki` när filen är omskriven
  efter Misokis mönster. Varje kopia, också JSON, plist och ljudfiler, står i
  `docs/misoki-kopior.md`.
- **Egen releasekedja.** Releasekedjan kopieras och görs om för Tona:
  `fastlane/Fastfile` med `private_lane :upload_app` och en enda publik lane
  `tona`, `.github/workflows/deploy-tona.yml`,
  `.github/workflows/tona-tests.yml`, `scripts/gen_pbxproj.py`, `Gemfile`
  och `.ruby-version`. Inga workflows startar av sig själva.
- **Egna beslut.** ADR-numreringen börjar på 0001 i det här repot (se
  `README.md` här).

## Alternativ som valdes bort

- **En mapp i Misoki-monorepot** (byggspecens förslag). Tona skulle dela
  Fastfile, workflows-mall, `.gitignore` och secrets med Misoki, och varje
  ändring i den delade infrastrukturen skulle kräva att Misokis deploy
  verifieras igen.
- **Ett delat Swift-paket** för ljudet och köpen. Det skulle kräva att Misoki
  byggs om kring paketet, och Misoki skulle då inte vara orört. Två appar är
  för tidigt för en gemensam abstraktion.

## Konsekvenser

- **Buggfixar två gånger.** En bugg som rättas i en kopierad fil kan behöva
  samma rättning i Misoki, och tvärtom. Källraden och
  `docs/misoki-kopior.md` gör det möjligt att hitta motsvarande fil. Kopiorna
  följer inte Misoki av sig själva: en rättning förs över för hand, och PR:en
  säger vilken Misoki-fil som har samma kod.
- **`docs/misoki-kopior.md` hålls aktuell.** En ny kopia får en rad där i samma
  commit, och en kopia som tas bort tas bort därifrån.
- **Egna CI-secrets.** Misoki-repots secrets gäller inte i Tona-repot. Ägaren
  lägger in dem i Tona-repot: `TONA_PROVISION_PROFILE_BASE64` (nytt) och,
  med samma namn och värden som i Misoki eftersom Apple-teamet är detsamma,
  `BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD`, `KEYCHAIN_PASSWORD`,
  `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_API_KEY_BASE64`,
  `APP_STORE_CONNECT_ISSUER_ID` och `APPLE_TEAM_ID`. Listan står också överst
  i `deploy-tona.yml`.
- **Egen App Store Connect-post.** `com.enovira.tona` får en egen post under
  Enovira, en egen prenumerationsgrupp och egna produkter
  (`com.enovira.tona.plus.monthly`, `com.enovira.tona.plus.yearly`). Posten
  måste finnas före första deployen. Byggnumren är Tonas egen serie och börjar
  på 1 (`initial_build_number: 0` i Fastfile, där Misoki har 310).
- **Fastlane-versionen följer inte Misoki.** Gemfile låser samma version som
  Misoki när Tona kopierades (2.225.0); den uppdateras i Tona för sig.
- **Kontrollskripten pekar på Tona.** `localization_audit.py`,
  `settings_keys.json` och `concurrency_escapes.json` med sina tester ligger i
  `Tona/Scripts/` och gäller bara Tonas filer, med nyckelprefixet `tona.`.
- **Det uteslutna stannar ute.** Det som inte kopieras (FMN10TF och all
  inferens, ONNX Runtime, `HearThroughEngine`, talmodellerna, Sentry,
  pilotinspelning och uppladdning, Learning, Parent, Admin, utvecklarläget)
  finns inte i repot, och `Tona/Scripts/test_excluded_subsystems.py` vaktar
  att det inte kommer in.
