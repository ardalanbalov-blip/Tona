# Screenshot brief

Six screenshots per language, taken from the Tona release candidate (the
exact build that is submitted, or a sandbox build of the same code), in the
current UI: Hem with the large Ditt ljud button and the three modes, Ljud,
Dagbok and the Live Activity. Each shot below gives its state and its
caption in the six store languages. Captions follow the Skriv column of
AGENTS.md rule 8 and nothing from the Skriv inte column; the M4 language
review checks them with the store texts. Status 2026-11-16: no screenshot has
been taken (nothing is built).

## The six shots

1. **Ditt ljud.** Hem with a saved match (profile line "Din ton" with kind,
   pitch and ear), Ditt ljud playing: the large button in its playing state
   and the card saying "Spelar". Light mode.

   | sv | en | de | nl | es | fr |
   | --- | --- | --- | --- | --- | --- |
   | Ljud anpassat efter hur din tinnitus låter | Sound tailored to how your tinnitus sounds | Klang, angepasst daran, wie dein Tinnitus klingt | Geluid afgestemd op hoe je tinnitus klinkt | Sonido adaptado a cómo suenan tus acúfenos | Un son adapté à la façon dont sonnent vos acouphènes |

2. **Hitta din ton.** The matching flow on the Tonhöjd step: Ton chosen,
   the pitch slider in the middle of its range, the ear chosen. No numbers
   for the level (the screen shows none). Light mode.

   | sv | en | de | nl | es | fr |
   | --- | --- | --- | --- | --- | --- |
   | Hitta din ton på ett par minuter | Find your tone in a couple of minutes | Finde deinen Ton in wenigen Minuten | Vind je toon in een paar minuten | Encuentra tu tono en un par de minutos | Trouvez votre tonalité en quelques minutes |

3. **Somna.** Hem with Somna playing: the Timer chip at 30 minutes, the time
   left counting down and the line that the sound fades out over the last
   five minutes. Dark mode (the night shot; the same in every language).

   | sv | en | de | nl | es | fr |
   | --- | --- | --- | --- | --- | --- |
   | Hjälper dig somna när det tjuter | Helps you fall asleep when it rings | Hilft dir beim Einschlafen, wenn es pfeift | Helpt je in slaap te vallen als het piept | Te ayuda a dormir cuando te pitan los oídos | Vous aide à vous endormir quand ça siffle |

4. **Det tjuter nu.** The lock screen with the Live Activity for Det tjuter
   nu: the mode, the time left and Stoppa. A plain wallpaper, no
   notifications.

   | sv | en | de | nl | es | fr |
   | --- | --- | --- | --- | --- | --- |
   | Det tjuter nu: ett tryck, även från låsskärmen | It’s Ringing Now: one tap, even from the lock screen | Es pfeift gerade: ein Tippen, auch vom Sperrbildschirm | Het piept nu: één tik, ook vanaf het toegangsscherm | Me pitan los oídos: un toque, también con la pantalla bloqueada | Ça siffle maintenant : un geste, même depuis l’écran verrouillé |

5. **Ljud.** The Ljud tab with a high pitch range: the library with the
   three sounds marked "Passar ditt tonläge" at the top, and Följ rummet on
   further down if it fits. Light mode.

   | sv | en | de | nl | es | fr |
   | --- | --- | --- | --- | --- | --- |
   | Ljud som passar ditt tonläge och följer rummet | Sounds that suit your pitch and follow the room | Klänge, die zu deiner Tonlage passen und dem Raum folgen | Geluiden die bij je toonhoogte passen en de ruimte volgen | Sonidos que encajan con tu tono y siguen el ambiente | Des sons adaptés à votre tonalité, qui suivent la pièce |

6. **Dagbok.** Dagbok with today's rating chosen and the 14-day trend. The
   ratings are invented for the shot and go up and down (no steady rise: the
   picture must not suggest that Tona changes how anyone feels). No note
   text, or a neutral one such as "Lugn kväll". Light mode.

   | sv | en | de | nl | es | fr |
   | --- | --- | --- | --- | --- | --- |
   | Följ hur du mår över tid | Follow how you feel over time | Verfolge, wie es dir mit der Zeit geht | Volg hoe je je voelt in de loop van de tijd | Sigue cómo te sientes con el tiempo | Suivez comment vous vous sentez au fil du temps |

The paywall is not one of the six: its trial line would show a length, and
the store texts never name one. The paywall screenshot that App Review needs
goes on the products in App Store Connect (subscriptions.md), not on the
product page.

## Rules

- **Device sizes.** Tona is iPhone only (`TARGETED_DEVICE_FAMILY` 1,
  portrait only), so no iPad set. Apple's screenshot specifications
  (https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications,
  read 2026-11-16) require at least one screenshot for "iPhone with Dynamic
  Island (medium display)" (portrait 1206 x 2622 or 1179 x 2556 pixels) and,
  for the large size, either the Dynamic Island large set (1320 x 2868,
  1290 x 2796 or 1260 x 2736) or the Face ID large set (1284 x 2778 or
  1242 x 2688). Upload all six shots in both the large and the medium
  Dynamic Island sizes, so nothing is scaled. Apple changes this list: read
  the page again on the day of upload and follow what App Store Connect asks
  for. PNG or JPEG, no transparency, at most 10 per size.
- **Same build, same state, every language.** Set the language in Mer ›
  Språk (or the phone's language) and restart Tona; the same profile, sound,
  timer and diary data in every language. Use the app's own mode names:
  Ditt ljud / Your Sound / Dein Klang / Jouw geluid / Tu sonido / Votre son;
  Det tjuter nu / It’s Ringing Now / Es pfeift gerade / Het piept nu / Me
  pitan los oídos / Ça siffle maintenant; Somna / Fall Asleep / Einschlafen /
  Inslapen / Dormir / S’endormir; Fokus / Focus / Fokus / Focus /
  Concentración / Concentration; Dagbok / Diary / Tagebuch / Dagboek /
  Diario / Journal.
- **Getting past the paywall.** Subscribe with a sandbox tester, or launch a
  Debug or sandbox build with `-TonaPlusUnlocked` (subscriptions.md). Never
  show the argument or a developer screen.
- **No real persons.** No real name, face, voice, contact, message or
  notification on any shot; no real user's or tester's match, ratings or
  notes. All diary data and the match are made up for the shot on a test
  phone.
- **Status bar.** Clean and the same on every shot: 9:41, full battery, full
  signal, no carrier name, no notifications. In the Simulator:
  `xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3`.
  No orange microphone dot and no other recording indicator: take the shots
  with Följ rummet's microphone not running (Följ rummet off for the mode
  that plays, or no microphone permission), even on the Ljud shot, where the
  switch itself may show as on.
- **Wording.** Captions and any text in the artwork follow the Skriv column
  only. No trial length, no price, no "free", no percentages, no outcome or
  before-and-after, no medical symbols, no doctors or hearing tests, no
  certification marks. Nothing that reads as a measurement of hearing: the
  level is never shown as a number.
- **Frames and fonts.** If device frames are used, the same frame and caption
  layout in every language; captions short enough not to be cut in German.
