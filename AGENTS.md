# AGENTS.md — Tona

Det här repot (Enovira AB) innehåller Tona, en iPhone-app med ljud som gör
tinnitus lättare att leva med. Läs den här filen innan du rör någonting, och
sedan `Tona/AGENTS.md` (kostnadsregeln: inga app- eller TestFlight-byggen och
inga deployer utan ägarens OK i samma chatt).

## Vad repot är

Produkten är iPhone-appen `Tona/` (Swift/SwiftUI, iOS 18, bundle id
`com.enovira.tona`). Användaren matchar sin ton och får ett ljud byggt kring
den, ett naturljud plus ett brusband vid sin ton, för stunder när det tjuter,
för sömn och för fokus. Runt appen finns:

- `TonaTests/`: enhetstesterna (Swift Testing).
- Releasekedjan: `fastlane/Fastfile` (`private_lane :upload_app` plus den
  publika lanen `tona`), `.github/workflows/deploy-tona.yml` (TestFlight),
  `.github/workflows/tona-tests.yml` (testgrinden), `scripts/gen_pbxproj.py`
  (kör XcodeGen), `Gemfile` och `.ruby-version` (låst fastlane och Ruby) och
  Apple-signeringen (certifikat, profil och API-nyckel i GitHub-secrets).
- `docs/`: beslut (ADR), listan över kopior från Misoki och ljudens licenser.

Det finns ingen server, inget konto och ingen webbplats. I version 1.0
lämnar ingenting telefonen.

Tona är ett eget repo, skilt från Misoki-monorepot (ägarens beslut
2026-11-15, `docs/decisions/0001-tona-eget-repo.md`). En stor del av koden är
kopior från Misoki commit `2c4107c7`, inte ett delat paket (se regel 9).

## Repo-struktur

```
.
├── .github/workflows/          deploy-tona.yml, tona-tests.yml; startas för hand
├── fastlane/                   Fastfile, Appfile
├── scripts/gen_pbxproj.py      kör XcodeGen på Tona/project.yml
├── Gemfile  .ruby-version      låser fastlane och Ruby
├── AGENTS.md  CLAUDE.md  README.md
│
├── Tona/                       appen
│   ├── project.yml             XcodeGen-spec; Tona.xcodeproj genereras och checkas inte in
│   ├── AGENTS.md  SPEC.md  ARCHITECTURE.md
│   ├── App/  Core/  Features/  DesignSystem/  Utilities/  Widgets/
│   ├── Resources/              Info.plist, xcstrings, ljuden (Soundscapes, SoundLab)
│   ├── Scripts/                de lokala kontrollerna (Python, bara standardbiblioteket)
│   └── AppStore/               butikstexter i sex språk och releasechecklistan (M4)
├── TonaTests/
│
└── docs/
    ├── decisions/              ADR, index i README.md
    ├── misoki-kopior.md        varje fil som är kopierad från Misoki
    ├── third-party/            ljudens källor och licenser
    └── testchecklista.md       genomgång på telefon före release (M4)
```

## Orubbliga regler

### 1. Kostnadsregeln

Inga app-byggen, inga TestFlight-byggen och inga deployer utan ägarens OK i
just den chatten. En vanlig begäran om att rätta eller bygga en funktion är
inget OK att bygga. Det gäller också `tona-tests.yml`, vars macOS-jobb bygger
appen. Lokala kontroller och läsning får alltid köras. Märk allt som inte är
byggt eller provat på telefon som obyggt, och påstå aldrig att något är
testat på en enhet utan att det är det. Detaljerna står i `Tona/AGENTS.md`.

### 2. pbxproj genereras, editeras aldrig för hand

`scripts/gen_pbxproj.py --app Tona` kör XcodeGen på `Tona/project.yml` och
skriver `Tona/Tona.xcodeproj`, som inte checkas in. Behöver appen en
inställning, ändra `Tona/project.yml`. Källmapparna skrivs i blockform
(`      - path: App`, indrag 6), eftersom kontrollskripten bara läser den
formen.

### 3. Byggnumret sätts av Fastfile

`$(CURRENT_PROJECT_VERSION)` sätts i CI av `fastlane/Fastfile`
(`private_lane :upload_app`): senaste bygget i TestFlight + 1 (det första är
1), eller `build_number` som ägaren anger i `deploy-tona.yml`. Lokalt får du
vad som råkar stå i projektet; rör det inte. TestFlight-byggen går via
fastlane, aldrig via Xcode Archive.

### 4. Signering är alltid manuell i Release

Release-konfigurationen i `Tona/project.yml` har `CODE_SIGN_STYLE: Manual`.
Varje mål har sin egen profil: appen `PROVISIONING_PROFILE_SPECIFIER =
$(TONA_APP_PROFILE)` och widgettillägget (`com.enovira.tona.widgets`)
`$(TONA_WIDGETS_PROFILE)`. Fastfile skriver båda variablerna vid
byggtillfället till en xcconfig-fil (`tona-signing.xcconfig`), och
`DEVELOPMENT_TEAM` kommer via `xcargs`. Båda målen har App Group
`group.com.enovira.tona`, så båda profilerna måste ha gruppen. Slå aldrig på
Automatic signing.

### 5. Secrets ligger aldrig på disk

`.p12`, `.p8` och `.mobileprovision` ligger base64-kodade i Tona-repots
GitHub-secrets (listan står överst i `deploy-tona.yml`). De packas upp i en
tillfällig nyckelring som raderas när jobbet slutar. Checka aldrig in någon
av dem, och inga `.env`-filer med riktiga värden.

### 6. Inga tredjepartsberoenden

Tona har inga paket alls: ingen `packages:` i `project.yml`, ingen Sentry,
ingen ONNX Runtime, inga SDK:er för analys eller reklam. Lägg inte till något
utan att fråga ägaren först.

### 7. Mikrofonen mäter bara nivå

Mikrofonens ljud går bara till `RoomLevelTap` (bandfilter och medelkvadrat
per block om 10 ms), och vidare går bara de talen. Ingen annan kod får läsa,
kopiera, spela upp, spara eller skicka mikrofonens ljud. Ingen
`AVAudioRecorder`, ingen `AVAudioFile(forWriting:)` och ingen `URLSession`.
`NSMicrophoneUsageDescription` säger just detta med en mening: mikrofonen
mäter ljudnivån i rummet, och ingenting spelas in, sparas eller skickas.
Ändras det som appen gör med mikrofonen ändras texten i samma commit.

### 8. Formuleringar: inga medicinska påståenden

Tona säljs som ljud och välbefinnande, inte som behandling. Det gäller varje
synlig text: appen, butikstexterna, granskningsanteckningarna och
dokumenten.

| Skriv | Skriv inte |
| --- | --- |
| Ljud som gör tinnitus lättare att leva med | Behandlar eller botar tinnitus |
| Hjälper dig somna när det tjuter | Minskar din tinnitus |
| Anpassat efter hur din tinnitus låter | Kliniskt bevisad terapi |
| Följ hur du mår över tid | Ställer diagnos eller mäter din hörsel |

Tre texter ska finnas i appen (Om appen och introduktionen): att Tona inte
ersätter vård; att ny, ensidig eller pulserande tinnitus och plötslig
hörselnedsättning ska undersökas av vården; och att ljudet ska ligga på en
bekväm nivå. Nivåer i appen är digitala (dBFS) och säger ingenting om
ljudtrycket vid örat: skriv aldrig att en nivå är dB SPL eller att appen mäter
hörseln.

### 9. Kopior från Misoki

Varje fil som är kopierad från Misoki har en källrad överst:
`Kopierad från Misoki: <sökväg> @ 2c4107c7`, `Kopierad (utdrag) från Misoki`
när bara en del är kvar, eller `Mönster från Misoki` när filen är omskriven
efter Misokis mönster. Ta aldrig bort raden. Filer utan kommentarer (JSON,
plist, ljud) står bara i `docs/misoki-kopior.md`, som listar varje kopia.
En ny kopia får en rad där i samma commit.

En bugg som rättas i en kopierad fil kan behöva samma rättning i Misoki, och
tvärtom. Skriv i PR:en vilken Misoki-fil som har samma kod. Rör aldrig
Misoki-repot från arbete i Tona.

Det här från Misoki får aldrig kompileras in: FMN10TF och all inferens,
Core ML, ONNX Runtime, `HearThroughEngine`, `ReverseHearThroughGate`,
talmodellerna, Sentry, pilotinspelning och uppladdning, Learning, Parent,
Admin och utvecklarläget. `Tona/Scripts/test_excluded_subsystems.py` vaktar
det.

## Konventioner i koden

Så ska koden i `Tona/` se ut:

- Swift 5.10 med `SWIFT_STRICT_CONCURRENCY: minimal`, iOS 18.0 minimum
  (`project.yml`). Ingen Swift 6-syntax och ingen standardisolering.
- SwiftUI; UIKit bara där det behövs.
- Nya observerbara typer är `@MainActor @Observable final class` och läses i
  vyer med `@Environment(Typ.self)`. Varje rot och varje `#Preview` som
  behöver en injicerar den med `.environment(...)`.
- En typ per fil, utom små hjälptyper som bara tjänar huvudtypen.
- Texter: svenskan är källspråket och nyckeln. `Text("Svensk text")` i vyer,
  `String(localized: "Svensk text")` annars, i
  `Resources/Localizable.xcstrings` med en, de, nl, es och fr. Interpolera
  bara `\(Int(x))` eller färdiga strängar, aldrig en `Double` direkt. Ingen
  textnyckel och ingen annan sträng börjar med `tona.`, utom nycklarna för
  sparade inställningar (kontrollen räknar allt annat som en okänd nyckel).
- Inställningar i UserDefaults, varje nyckel med prefixet `tona.` som en
  `static let key` på den typ som äger den. Profiler i JSON-filer, dagboken i
  SwiftData (M3). Ingen CloudKit och ingen synk.
- Notification-namn, kö-etiketter och loggsubsystem heter `com.enovira.tona…`.
- Swift Testing för nya tester (`import Testing`, `@testable import Tona`,
  `@Test`, `#expect`). Tester får inte kräva ljudhårdvara, och tester som rör
  UserDefaults använder `UserDefaults(suiteName:)` och städar efter sig.
- Inga tredjepartsberoenden (regel 6).

Ljudkedjan och trådreglerna står i `Tona/ARCHITECTURE.md`. Produkten och vad
som är byggt står i `Tona/SPEC.md`.

## Lokala kontroller (före varje commit och PR)

Kör från repots rot med Python 3.9 eller senare (bara standardbiblioteket;
skrivkommandona i `localization_audit.py` kräver 3.10). Kontrollerna läser
bara filer. Skriv i PR:en att de gick igenom.

```
python Tona/Scripts/localization_audit.py check
python -m unittest discover -s Tona/Scripts -p "test_*.py"
```

Den första är tyst och ger exit 0 när allt finns. Den andra kör alla
kontrolltester:

- **Texter.** Den som ändrar eller lägger till en synlig text lägger in en,
  de, nl, es och fr i `Localizable.xcstrings` (`test_localization_audit.py`).
  Utan Xcode fylls katalogen med `localization_audit.py todo` och `merge`.
- **Sparade nycklar.** Varje nyckel som sparas (`tona.`) står med ägare, typ
  och standardvärde i `Tona/Scripts/settings_keys.json`
  (`test_settings_keys.py`). En ny nyckel behöver en rad där; en nyckel som
  ersätter en annan behöver en migrering med reserv och ett test.
- **Trådsäkerhet.** Varje `nonisolated(unsafe)` och `@unchecked Sendable`
  står på samma rad som sin deklaration och har sin status och invariant i
  `Tona/Scripts/concurrency_escapes.json` (`test_concurrency_escapes.py`).
- **Uteslutna delar.** `test_excluded_subsystems.py` (regel 9, inga paket,
  bakgrundsläget bara `audio`).
- **Butikstexter.** `test_store_texts.py`: längderna, de tre filerna per
  språk, slutraderna, de tre texterna, orden ur Skriv inte (regel 8) och att
  ingen mening om provperioden nämner en längd.

## Texter, data och dokument

- **Synlig text och dokumenten.** En ändring av en text användaren ser
  uppdaterar `docs/testchecklista.md` och `Tona/AppStore/review_notes.txt`
  i samma commit, när de finns (M4).
- **Inga riktiga personer.** Inga riktiga namn eller hälsouppgifter om
  användare, testare eller andra privatpersoner i repot (kod, tester,
  dokument, kommentarer). Skriv en roll, t.ex. "en testare". Enovira AB:s
  kontaktuppgifter i butikstexterna och granskningsanteckningarna är
  undantagna.
- **ADR.** Nästa ADR-nummer = högsta numret i `docs/decisions/` + 1; lägg till
  raden i `docs/decisions/README.md` i samma commit.
- **Grenar.** `claude/<ämne>`, och grenen raderas när PR:en är mergad.

## Pull requests

- PR-titeln börjar med `[Tona]` och säger kort vad ändringen gör, t.ex.
  `[Tona] M1 Ljud: SoundSession och mixern`. En ändring i releasekedjan
  (`fastlane/`, `.github/workflows/`, `scripts/`, `Gemfile`) börjar med
  `[Release]`.
- Commits inom en PR behöver inget prefix; PR-titeln räcker.
- PR-beskrivningen säger vad som är obyggt och vilka lokala kontroller som
  gick igenom.
- En merge till `main` startar ingenting: inget workflow har push- eller
  pull_request-trigger. Håll det så.

## Det bara ägaren gör

Gör aldrig detta själv; det kräver ägarens Apple- och GitHub-konton:

1. Apple Developer: App Group `group.com.enovira.tona`, App ID
   `com.enovira.tona` och `com.enovira.tona.widgets` med gruppen påslagen,
   och en App Store-profil för vart och ett (före första arkiveringen).
2. App Store Connect: appens post under Enovira (namnet ur
   `Tona/AppStore/name_subtitle_keywords.md`), prenumerationsgruppen
   Tona Plus och produkterna `com.enovira.tona.plus.yearly` och
   `com.enovira.tona.plus.monthly` med priser, namn och beskrivningar
   (`Tona/AppStore/subscriptions.md`).
3. Provperiodens längd: välj en av de längder App Store Connect erbjuder,
   lägg den som gratis introduktionserbjudande på båda produkterna och skriv
   in valet i `docs/decisions/0002-provperiodens-langd.md` och
   `subscriptions.md`. Appen läser längden från StoreKit; ingen annan text
   nämner den.
4. Platshållarna: publicera en integritetspolicy och en supportadress och
   byt `[INTEGRITETSPOLICY-URL]` och `[SUPPORT-E-POST]` överallt
   (`Tona/AppStore/release_checklist.md`, avsnitt 0). Klistra in
   butikstexterna för hand (fastlane laddar inte upp metadata) och granska
   dem mot de medicintekniska reglerna före första inskicket.
5. GitHub-secrets i Tona-repot (listan står överst i `deploy-tona.yml`).
6. Starta `deploy-tona.yml` och `tona-tests.yml`.

## Saker som är bannlysta

- Manuella ändringar i `Tona.xcodeproj/project.pbxproj`
- Checka in `.p12`, `.p8`, `.mobileprovision` eller `.env`-filer med riktiga
  värden
- Automatic signing i Release
- Tredjepartsberoenden och Swift-paket
- Nätverk: `URLSession`, localhost-URL:er eller hårdkodade servrar
- Inspelning: `AVAudioRecorder`, `AVAudioFile(forWriting:)`
- Bakgrundsläget `processing` och `BGTaskScheduler`
- Medicinska påståenden (regel 8)
- Git LFS utan att fråga ägaren först

## När du ändrar releasekedjan

Om du ändrar `Fastfile`, ett workflow, `gen_pbxproj.py`, `Gemfile` eller
`.ruby-version`:

1. Flagga ändringen tydligt i PR-beskrivningen (`[Release]`).
2. Säg att ägaren behöver verifiera den med en körning av `deploy-tona.yml`;
   starta den inte själv.
3. Skriv en ADR i `docs/decisions/` om ändringen är ett beslut.
4. `private_lane :upload_app` och stegen i `deploy-tona.yml` är kopior från
   Misoki: kolla om samma rättning behövs där (regel 9).

## Om du hittar en logisk motsägelse

Den här filen, `Tona/SPEC.md`, `Tona/ARCHITECTURE.md`, `Fastfile` och
workflows kan glida isär. Hittar du en motsägelse, stanna, fråga ägaren vilken
källa som gäller och uppdatera den andra därefter. Gissa inte.
