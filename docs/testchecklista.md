# Tona – testchecklista på telefon

Bocka av på en riktig iPhone med exakt det TestFlight-bygge som ska skickas
in, som en vanlig användare: utan `-TonaPlusUnlocked` och med köp i
sandlådan. Skriv ned allt som inte fungerar med skärmdump, iPhone-modell,
iOS-version, läge och vilka hörlurar.

Skriven 2026-11-16 för M4 från `Tona/SPEC.md`. Ingenting i Tona är byggt
eller provat på en telefon ännu: varje punkt som kräver en telefon är märkt
"(Ej byggt och ej testat på enhet)" tills den är gjord. Ta bort märket när
punkten är provad med ett bygge, och skriv byggnumret i
`Tona/AppStore/release_checklist.md` avsnitt 9.

## 1. Bygget

- [ ] De lokala kontrollerna går igenom från repots rot:
      `python Tona/Scripts/localization_audit.py check` (tyst, exit 0) och
      `python -m unittest discover -s Tona/Scripts -p "test_*.py"`.
- [ ] `deploy-tona.yml` med `run_tests: true` går igenom: jobbet
      `verify-tona` är grönt och bygget finns i TestFlight. (Ej byggt)
- [ ] Enhetstesterna i `TonaTests/` går igenom i `tona-tests.yml`, bland
      annat `ToneGeneratorTests`, `ShapedNoiseLayerTests`,
      `SoundRendererTests`, `SleepTimerTests`, `FollowRoomRuleTests`,
      `ProfileStoreTests`, `MatchingFlowModelTests`, `DiaryStoreTests`,
      `TonaWidgetStateTests`, `TonaCommandsTests`,
      `TonaLiveActivityControllerTests` och `TonaPlusRulesTests`. (Ej byggt)
- [ ] Appen installeras från TestFlight och startar, och widgettillägget
      finns (Tona syns bland kontrollerna i Kontrollcenter). (Ej byggt och ej
      testat på enhet)

## 2. Första start, under tre minuter

Gör det här på en nyinstallerad app (radera Tona först).

- [ ] Ta tid från första trycket på appikonen till betalväggen, med en
      riktig matchning (inte Hoppa över): under tre minuter, och du har hört
      ditt eget ljud innan betalväggen kommer. (Ej byggt och ej testat på
      enhet)
- [ ] Välkomstsida 1 säger vad Tona gör och har de tre texterna: Tona
      ersätter inte vård; ny, ensidig eller pulserande tinnitus och plötslig
      hörselnedsättning ska undersökas av vården; håll ljudet på en bekväm
      nivå. (Ej byggt och ej testat på enhet)
- [ ] Sida 2: hörlurar ger bäst matchning. Chipet växlar mellan "Hörlurar
      anslutna" och "Inga hörlurar anslutna" när du ansluter eller kopplar
      från hörlurar. (Ej byggt och ej testat på enhet)
- [ ] Sida 3 (bara när iOS aldrig har frågat): mikrofonen mäter bara
      ljudnivån i rummet. Huvudknappen, "Fortsätt" (förutom Tillbaka), visar
      iOS egen fråga, och både Tillåt och Tillåt inte går vidare. Ingen egen
      "Tillåt"-knapp före iOS fråga. (Ej byggt och ej testat på enhet)
- [ ] iOS mikrofonfråga har Tonas text (bara nivån i rummet, inget spelas
      in, sparas eller skickas), på svenska och engelska. (Ej byggt och ej
      testat på enhet)
- [ ] Stäng appen helt mitt i välkomstsidorna eller matchningen och öppna
      den igen: första starten börjar om från välkomstsidan. (Ej byggt och ej
      testat på enhet)
- [ ] "Hoppa över" i matchningen: inget sparas, standardljudet spelar i
      20 sekunder, sedan "Fortsätt" och betalväggen. (Ej byggt och ej testat
      på enhet)
- [ ] Ditt ljud efter matchningen spelar 20 sekunder och tonar ut de sista
      3 sekunderna; "Fortsätt" syns när det har slutat (eller direkt om
      ljudet inte kunde spela). (Ej byggt och ej testat på enhet)
- [ ] Betalväggen kommer direkt efter Ditt ljud och täcker flikraden;
      ingenting under den går att trycka på. (Ej byggt och ej testat på
      enhet)

## 3. Matchning och oktavkontroll

Med hörlurar. Lyssna själv: här vinner eller förlorar appen.

- [ ] Typ: Ton är en ren ton, Brus ett smalt brus runt tonen, Sus ett brett
      brus från 4 kHz och uppåt. Sus har inget frekvensreglage. (Ej byggt och
      ej testat på enhet)
- [ ] Ljudet börjar tyst och blir hörbart först när du höjer nivån. Nivån
      börjar tyst igen när du byter typ, och vid Matcha om även efter en
      starkare profil. (Ej byggt och ej testat på enhet)
- [ ] Inget blir obehagligt högt, inte ens med nivån, Styrka, Volym och
      telefonens volym i topp (taket och begränsaren). (Ej byggt och ej testat
      på enhet)
- [ ] Tonhöjd: reglaget går från 250 Hz till strax under 14 kHz, och − och
      + flyttar en tjugofjärdedels oktav. Tonen glider utan klick. (Ej byggt
      och ej testat på enhet)
- [ ] Över 12 kHz står "Över 12 kHz varierar både hörlurar och hörsel." och
      knappen "Prova Sus". (Ej byggt och ej testat på enhet)
- [ ] Öra: Vänster, Höger och Båda hörs i rätt öra. (Ej byggt och ej testat
      på enhet)
- [ ] Oktavkontrollen: A, B och C spelar en oktav under, valet och en oktav
      över; ett tryck spelar och den som spelar behålls. Ingen oktavkontroll
      för Sus, eller när bara ett val ryms inom 250 Hz–14 kHz. (Ej byggt och
      ej testat på enhet)
- [ ] "Tillbaka" flyttar mellan stegen utan att ljudet stoppar. (Ej byggt
      och ej testat på enhet)
- [ ] "Nästan klart" visar nivån en gång till, och "Det här liknar mitt"
      sparar exakt en profil. (Ej byggt och ej testat på enhet)
- [ ] Gå till hemskärmen mitt i matchningen och tillbaka: ljudet har
      stoppat, skärmen säger varför och visar "Starta ljudet igen", och "Det
      här liknar mitt" fungerar först när ljudet har spelat igen. (Ej byggt
      och ej testat på enhet)
- [ ] Mer › Matcha om: "Avbryt" i stället för "Hoppa över", och den börjar
      från förra profilens typ, tonhöjd och öra. "Avbryt" startar läget som
      spelade när Matcha om öppnades, med den tid som var kvar. "Stäng" efter
      en sparad matchning. (Ej byggt och ej testat på enhet)
- [ ] Mer › Tidigare matchningar visar alla profiler, nyaste först, med
      "Används nu" på den nyaste. Nivån visas aldrig. (Ej byggt och ej testat
      på enhet)
- [ ] Profilen finns kvar efter att appen tvångsstängts och telefonen
      startats om. (Ej byggt och ej testat på enhet)

## 4. Hem och lägena

- [ ] Överst "Tona" och profilraden: "Din ton" (eller "Standardljud" utan
      matchning) med typ, tonhöjd och öra; Sus som "från 4 kHz". (Ej byggt
      och ej testat på enhet)
- [ ] Den stora knappen spelar och stoppar Ditt ljud. Från tryck till ljud
      under en halv sekund. (Ej byggt och ej testat på enhet)
- [ ] Kortet visar läget med "Spelar" eller "Pausad", tid kvar en gång i
      sekunden och "Följer rummet" medan mätaren går. (Ej byggt och ej testat
      på enhet)
- [ ] Det tjuter nu: brusbandet lite starkare, ett jämnt naturljud, tio
      minuter. "+5 min" förlänger. Ljudet tonar ut de sista 30 sekunderna och
      stoppar sedan. (Ej byggt och ej testat på enhet)
- [ ] Somna: Timer-chipet väljer 15, 30, 45 eller 60 minuter eller Hela
      natten, och valet finns kvar nästa gång. Ett nytt val medan Somna spelar
      räknas från nu. Ljudet är mörkare och brusbandet svagare, och raden
      under tiden säger att ljudet tonar ned de sista fem minuterna. (Ej
      byggt och ej testat på enhet)
- [ ] Fokus: bara jämna ljud, inga fåglar och inga plötsliga inslag; spelar
      tills du stoppar. Apple Music kan spela samtidigt. (Ej byggt och ej
      testat på enhet)
- [ ] Byte av läge medan ljudet spelar tonar över utan klick. Samma
      läges kort igen stoppar. (Ej byggt och ej testat på enhet)
- [ ] Volym (−30…0 dB) ändras direkt, med raden om att telefonens volym
      också gäller och att ljudet ska ligga på en bekväm nivå. (Ej byggt och
      ej testat på enhet)
- [ ] En start som inte går (till exempel utan hörlurar med högtalaren
      avstängd) visar felet i en ruta. (Ej byggt och ej testat på enhet)

## 5. Ljud

- [ ] Biblioteket står i ordning efter ditt tonläge, de tre bästa märkta
      "Passar ditt tonläge", "Lägets standard" överst, tio rader och "Visa
      alla … ljud". (Ej byggt och ej testat på enhet)
- [ ] Utan matchning: ingen markering, och en rad pekar på Matcha om under
      Mer. (Ej byggt och ej testat på enhet)
- [ ] Ett tryck på ett ljud när inget spelar provlyssnar det i 8 sekunder.
      Valet gäller de lägen som erbjuder ljudet, och raden säger vilka. (Ej
      byggt och ej testat på enhet)
- [ ] Styrka (−18…0 dB, normalt −6) och naturljudets nivå hörs direkt medan
      ljudet spelar. (Ej byggt och ej testat på enhet)
- [ ] Naturlig rymd, bara med hörlurar och ett ljud i båda öronen: iOS
      frågar om Rörelse och kondition, och ljudbilden står still när du
      vrider på huvudet. (Ej byggt och ej testat på enhet)

## 6. Följ rummet

**Med mikrofonen tillåten, med hörlurar**

- [ ] Ditt ljud i ett tyst rum: ljudet höjs långsamt (högst 1 dB i
      sekunden). Sätt på en fläkt eller prata: ljudet sänks. En dörr som slår
      flyttar inte ljudet. (Ej byggt och ej testat på enhet)
- [ ] Ljud visar ändringen just nu, aldrig rummets nivå. Intervallet ±2…10 dB
      sparas när du släpper reglaget, och ett mindre intervall gäller
      direkt. (Ej byggt och ej testat på enhet)
- [ ] Den orange pricken syns medan mätaren går och försvinner när ljudet
      stoppar. (Ej byggt och ej testat på enhet)
- [ ] Brytaren per läge: av för ett läge startar det utan mikrofon (ingen
      orange prick). Under Somnas brytare står raden om mikrofonen hela
      natten och batteriet. (Ej byggt och ej testat på enhet)
- [ ] Taket gäller: med Styrka 0 och ett mycket tyst rum blir ljudet aldrig
      starkare än begränsaren tillåter. (Ej byggt och ej testat på enhet)
- [ ] En start från Siri eller en kontroll (appen i bakgrunden) spelar utan
      mikrofon och utan orange prick; nästa start med appen framme mäter
      igen. (Ej byggt och ej testat på enhet)
- [ ] Extern trådbunden eller USB-mikrofon: den används för mätningen.
      AirPods mikrofon används aldrig, och ljudet behåller full kvalitet i
      AirPods. (Ej byggt och ej testat på enhet)

**Utan mikrofonen**

- [ ] Neka mikrofonen: allt spelar utom Följ rummet, och Ljud visar varför
      med en knapp till Inställningar (eller "Visa frågan" om iOS aldrig har
      frågat). (Ej byggt och ej testat på enhet)
- [ ] Tillåt mikrofonen i Inställningar medan ett läge spelar och gå
      tillbaka till Tona: Följ rummet börjar efter en kort omstart. (Ej byggt
      och ej testat på enhet)

## 7. Somna en hel natt

- [ ] Somna, Hela natten, med hörlurar och låst skärm: åtta timmar utan
      avbrott. (Ej byggt och ej testat på enhet)
- [ ] Samma natt i telefonens högtalare utan hörlurar, telefonen på
      nattduksbordet. (Ej byggt och ej testat på enhet)
- [ ] Somna 30 minuter: tonar ned de sista fem minuterna och slutar helt,
      utan klick. Live Activity, kontrollen och widgeten visar stoppat. (Ej
      byggt och ej testat på enhet)
- [ ] Svep bort Tona i appväxlaren medan Somna spelar: ljudet stoppar,
      natten räknas i Dagbok (efter minst tio minuter) och kontrollen visar
      av. (Ej byggt och ej testat på enhet)

## 8. Samtal och hörlurar

- [ ] Ett samtal mitt i Somna med låst skärm: ljudet pausas, Live Activity
      säger "Pausad", och ljudet kommer tillbaka efter samtalet. (Ej byggt
      och ej testat på enhet)
- [ ] Ett alarm (Klocka) mitt i ett läge: samma sak. (Ej byggt och ej testat
      på enhet)
- [ ] När iOS inte låter ljudet komma tillbaka: Hem visar spela för läget,
      ett tryck startar det med sin tid igen, och "Stoppa" avslutar pausen.
      (Ej byggt och ej testat på enhet)
- [ ] Med Följ rummet på: ta ur AirPods medan ljudet spelar. Ljudet pausas;
      sätt i dem inom två minuter och ljudet kommer tillbaka (med appen
      framme mäter Följ rummet igen; med låst skärm spelar ljudet på senaste
      nivån utan mikrofon). Vänta längre än två minuter: ljudet förblir av,
      med meddelande. (Ej byggt och ej testat på enhet)
- [ ] Samma sak med Följ rummet av. (Ej byggt och ej testat på enhet)
- [ ] Byt från AirPods till trådbundna hörlurar medan ljudet spelar: ljudet
      startar om i de nya. (Ej byggt och ej testat på enhet)
- [ ] Ta ur hörlurarna när högtalaren är tillåten: ljudet hoppar inte över
      till högtalaren utan väntar på hörlurar. (Ej byggt och ej testat på
      enhet)
- [ ] Inställningar › Utvecklare › Återställ mediatjänster medan ljudet
      spelar: Tona bygger om ljudmotorn och kan starta igen. (Ej byggt och ej
      testat på enhet)

## 9. Telefonens högtalare

- [ ] Ljud › Telefonens högtalare på (förvalt): utan hörlurar spelar Tona i
      telefonens egen högtalare, Följ rummet är av där (raden säger det) och
      ingen orange prick syns. (Ej byggt och ej testat på enhet)
- [ ] Av: en start utan hörlurar visar "Anslut hörlurar, eller tillåt
      telefonens högtalare under Ljud.", och ljud som spelar i högtalaren
      stoppar. (Ej byggt och ej testat på enhet)
- [ ] Tona spelar aldrig i luren vid örat och aldrig via AirPlay. (Ej byggt
      och ej testat på enhet)

## 10. Dagbok

- [ ] "Hur är det i dag?": fem knappar 1–5 sparar direkt; VoiceOver läser
      ändarna som "Mycket svårt" och "Bra". (Ej byggt och ej testat på enhet)
- [ ] Anteckningen sparas med Spara, när fältet lämnas och när appen går
      till bakgrunden. "Klar" ovanför tangentbordet stänger det. En
      anteckning skriven före en siffra väntar, och raden säger det. (Ej
      byggt och ej testat på enhet)
- [ ] Trend för 14 och 90 dagar: en punkt per skattad dag, raka linjer,
      inget medelvärde, och antalet skattade dagar i ord. (Ej byggt och ej
      testat på enhet)
- [ ] Nätter med ljud räknar en natt när Somna har varit igång minst tio
      minuter. (Ej byggt och ej testat på enhet)
- [ ] Efter omstart: tvångsstäng appen och starta om telefonen. Skattningar,
      anteckningar och nätter finns kvar. (Ej byggt och ej testat på enhet)
- [ ] Över midnatt: skriv en anteckning strax före midnatt och vänta till
      efter. Den sparas på gårdagens datum och dagens kort är tomt. Somna
      23.30 och igen 03.00 räknas som en natt. (Ej byggt och ej testat på
      enhet)

## 11. Kontroller, låsskärmswidget, Live Activity och Siri

- [ ] Lägg till kontrollerna Ditt ljud och Det tjuter nu i Kontrollcenter
      och på låsskärmen. Ett tryck startar eller stoppar utan att öppna
      appen; Det tjuter nu spelar sina tio minuter. Kontrollen visar på medan
      läget spelar och av när det har stoppat. (Ej byggt och ej testat på
      enhet)
- [ ] Action-knappen (iPhone 15 Pro och senare) med "Starta eller stoppa
      Tona": stoppar det som spelar, annars startar den. (Ej byggt och ej
      testat på enhet)
- [ ] Låsskärmswidgeten, rund och rektangulär: om Tona spelar, läget och tid
      kvar. Ett tryck öppnar appen. Efter timerns slut visar den stoppat.
      (Ej byggt och ej testat på enhet)
- [ ] Live Activity på låsskärmen och i Dynamiska ön (kompakt och utfälld):
      läget, tid kvar och Stoppa, som stoppar utan att öppna appen. Den
      försvinner vid stopp. (Ej byggt och ej testat på enhet)
- [ ] Svep bort Tona i appväxlaren medan ett läge spelar: Tona stoppar
      först och Live Activity försvinner. Står den ändå kvar (appen hann inte
      stoppa) säger den "Stoppad" efter två minuter, och nästa start av appen
      tar bort den. (Ej byggt och ej testat på enhet)
- [ ] Siri: "Starta Tona", "Spela Tona", "Starta Somna i Tona", "Stoppa
      Tona" och "Pausa Tona" fungerar utan att appen öppnas. (Ej byggt och ej
      testat på enhet)
- [ ] Före den första starten är klar säger Siri och kontrollerna "Öppna
      Tona först och hitta din ton." och spelar inget. (Ej byggt och ej
      testat på enhet)
- [ ] Utan Tona Plus (efter att sandlådeprenumerationen har gått ut): Siri,
      genvägar och kontrollerna startar inget och säger "Ljudet ingår i Tona
      Plus. Öppna Tona för att fortsätta.", och kontrollen slår tillbaka till
      av. Stopp fungerar alltid. (Ej byggt och ej testat på enhet)
- [ ] Öppna Tona utan Tona Plus (betalväggen syns, sandlådeprenumerationen
      har gått ut) och gå till hemskärmen. Förnya abonnemanget utanför appen
      på sandlådans abonnemangssida (Inställningar › Utvecklare ›
      sandlådekontot › Hantera › Prenumerationer; på engelska Settings ›
      Developer › Sandbox Apple Account › Manage › Subscriptions; sidan under
      Inställningar › Apple-konto visar inga sandlådeprenumerationer) och
      starta sedan Tona med Siri eller kontrollen utan att öppna appen:
      ljudet spelar. (Ej byggt och ej testat på enhet)

## 12. Betalväggen, köp, återställning och kod i sandlådan

TestFlight-bygget köper alltid i sandlådan, men frågar inte efter en
sandlådetestare: så länge telefonens vanliga Apple-konto är inloggat i Media
och köp hamnar köpen på det, och då gäller varken testarens land och valuta,
testarens förnyelsetakt eller rensningen av köphistoriken. Logga därför in
testaren före första köpet: slå på Utvecklarläge (Inställningar › Integritet
och säkerhet › Utvecklarläge), logga ut ur Inställningar › ditt namn › Media
och köp och logga sedan in testaren under Inställningar › Utvecklare ›
sandlådekontot (Sandbox Apple Account). Bara ett bygge från Xcode frågar
efter kontot vid första köpet. Hur provperioden nollställs:
`Tona/AppStore/subscriptions.md`, Sandbox testing.

- [ ] Betalväggen täcker hela skärmen med flikraden, går inte att stänga,
      och VoiceOver läser den som skärmens innehåll; inget under den nås.
      (Ej byggt och ej testat på enhet)
- [ ] Årsplanen är förvald och står först. Priserna är App Store:s, i
      testarens valuta (kronor för en svensk testare, dollar för en
      amerikansk). (Ej byggt och ej testat på enhet)
- [ ] I varje plan är beloppet som dras ("… per år", "… per månad") den
      största pristexten på skärmen, större än provperiodsraden och
      knappen. "Motsvarar … i månaden" och besparingen står under det och
      är mindre. (Ej byggt och ej testat på enhet)
- [ ] Provperiodsraden och knappens provperiodstext syns bara för ett konto
      som kan få provperioden, och längden är den som App Store Connect har,
      i appens språk. (Ej byggt och ej testat på enhet)
- [ ] Ett konto som redan har haft provperioden (också på månadsplanen):
      ingen provperiodsrad, ingen provperiodstext på knappen. (Ej byggt och
      ej testat på enhet)
- [ ] Provperiodsraden ovanför knappen visar priset efter provperioden.
      Villkorstexten under knappen står i vanlig textfärg och inte mindre än
      fotnot, och säger att abonnemanget förnyas om det inte sägs upp minst
      24 timmar före periodens slut. (Ej byggt och ej testat på enhet)
- [ ] Användarvillkor öppnar Apples standardvillkor (EULA), och Integritet
      öppnar appens integritetssida i ett ark. (Ej byggt och ej testat på
      enhet)
- [ ] Köp årsplanen: Apples köpark, sedan försvinner betalväggen och ljudet
      går att spela. (Ej byggt och ej testat på enhet)
- [ ] Köp med Fråga först (ett barnkonto i en familj): betalväggen säger "Om
      köpet godkänns låses Tona upp automatiskt.", och ett nytt köp går
      fortfarande att göra. Att godkänna eller avböja förfrågan går inte i
      sandlådan, bara med StoreKit Testing i Xcode (en `.storekit`-fil med
      Ask to Buy på, avgjord i Xcodes Transaction Manager), och någon sådan
      fil finns inte i repot än: den delen provas inte här. (Ej byggt och ej
      testat på enhet)
- [ ] Återställ köp på en ny installation med samma sandlådekonto hittar
      abonnemanget. Utan köp: "Vi hittade inget aktivt abonnemang på det här
      Apple-kontot." (Ej byggt och ej testat på enhet)
- [ ] Lös in kod: först rutan om att koden förnyas till ordinarie pris, sedan
      Apples kodark. En sandlådekod låser upp Tona. (Ej byggt och ej testat
      på enhet)
- [ ] Första start i flygplansläge: betalväggen säger att priserna inte
      kunde hämtas och visar "Försök igen", som fungerar när nätet är
      tillbaka. (Ej byggt och ej testat på enhet)
- [ ] Låt sandlådeprenumerationen gå ut (förnyelserna går på minuter): när
      appen kommer fram nästa gång visas betalväggen och ljudet stoppar. Ljud
      som startar medan betalväggen syns stoppas direkt. (Ej byggt och ej
      testat på enhet)
- [ ] Öppna Mer › Matcha om så att tonen spelar och låt
      sandlådeprenumerationen gå ut. Dra ner Notiscenter och släpp upp det
      igen: Matcha om stängs, tonen tystnar och betalväggen syns. (Ej byggt
      och ej testat på enhet)
- [ ] Mer › Abonnemang: Tona Plus Aktivt eller Inte aktivt, Hantera
      abonnemang (Apples ark), Återställ köp och Lös in kod. Avsnittet står
      mellan Matchning och Inställningar. (Ej byggt och ej testat på enhet)
- [ ] Köp avstängda i Skärmtid: betalväggen säger det i stället för att
      skylla på nätet. (Ej byggt och ej testat på enhet)

## 13. Batteri

- [ ] En natt med Somna och Följ rummet på, med hörlurar: notera batteriet
      före och efter, och om telefonen blev varm. (Ej byggt och ej testat på
      enhet)
- [ ] En natt med Följ rummet av för Somna, och en natt i högtalaren:
      samma notering. Målet för batteri sätts efter mätningarna. (Ej byggt
      och ej testat på enhet)
- [ ] Minnet (Instruments) när den längsta slingan spelar; taket sätts efter
      mätningen. (Ej byggt och ej testat på enhet)

## 14. Språk

- [ ] Mer › Språk: välj var och en av svenska, engelska, tyska,
      nederländska, spanska och franska och starta om Tona. Alla flikar,
      matchningen, betalväggen (priser, villkorstext och provperiodens längd)
      och Mer är på det språket. (Ej byggt och ej testat på enhet)
- [ ] Inga svenska rester på de andra språken, och inget avklippt (långa
      tyska ord på knapparna och betalväggen). (Ej byggt och ej testat på
      enhet)
- [ ] Kontrollerna, widgeten, Live Activity och Siris fraser följer
      telefonens språk, på alla sex språk. (Ej byggt och ej testat på enhet)
- [ ] "Samma som telefonen" och omstart: appen följer telefonens språk igen.
      (Ej byggt och ej testat på enhet)

## 15. VoiceOver och textstorlek

- [ ] VoiceOver: välkomstsidorna, matchningen (typ, tonhöjd med − och +,
      öra, nivå, A, B och C), Hem, Ljud, Dagbok, Mer och betalväggen. Varje
      knapp och reglage läses och går att använda; reglagen ändras med svep
      uppåt och nedåt. (Ej byggt och ej testat på enhet)
- [ ] Största textstorleken för tillgänglighet: alla skärmar och
      betalväggen går att scrolla, ingen text är avklippt, och knapparna går
      att nå. Hems stora knapp växer upp till 200 punkter. (Ej byggt och ej
      testat på enhet)
- [ ] Alla knappar är minst 44 punkter. (Ej byggt och ej testat på enhet)

## 16. Mörkt läge

- [ ] Mer › Utseende: Automatiskt, Ljust och Mörkt byter färger direkt på
      alla skärmar och betalväggen; Automatiskt följer iPhonen. (Ej byggt och
      ej testat på enhet)
- [ ] Startskärmen, widgeten, kontrollerna och Live Activity går att läsa i
      både ljust och mörkt, även med Öka kontrast. (Ej byggt och ej testat på
      enhet)

## 17. Integritet och texter

- [ ] Efter köpet: slå på flygplansläge och använd appen en hel dag. Allt
      fungerar, eftersom Tona inte hämtar eller skickar något. (Ej byggt och
      ej testat på enhet)
- [ ] Mer › Integritet säger att det inte finns något konto eller någon
      server, att mikrofonen bara mäter nivån i rummet, att matchningar,
      inställningar och dagboken sparas på telefonen och att kraschrapporter
      bara kommer via Apple. (Ej byggt och ej testat på enhet)
- [ ] Om appen har de tre texterna, ljudens källor, versionen och "Tona görs
      av Enovira AB." (Ej byggt och ej testat på enhet)
- [ ] Ingen text i appen innehåller något ur Skriv inte-kolumnen i
      `AGENTS.md` regel 8, och ingen nivå visas som ljudtryck. (Ej byggt och
      ej testat på enhet)
