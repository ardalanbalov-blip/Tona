# App Store name, subtitle and keywords

These three fields are typed into App Store Connect by hand, one set per localization (fastlane does not
upload metadata). The description, promotional text and support text are in the locale folders next to this
file. `Tona/Scripts/test_store_texts.py` checks every table below: the limits, the stated counts, the words and
the claims.

Limits: name at most 30 characters, subtitle at most 30, keywords at most 100. The keywords are also kept at
or under 100 UTF-8 bytes, because the keyword field may count bytes, and å, ä, ö, é, ñ and ’ take two or three.

Rules used in every language:

- The name starts with "Tona: ". The spec decided the Swedish name, "Tona: ljud vid tinnitus"; the other
  languages say the same thing in their own words, with the app's own word for the sound.
- The subtitle shares no word with the name, and says what Tona is for in the spirit of the spec's
  "Hjälper dig somna när det tjuter".
- Keywords: separated by commas with no spaces, single words (the App Store combines words from the name,
  subtitle and keywords), no word already in the name or subtitle, no app, competitor or trademark name, and
  only things Tona has.
- No medical claim anywhere (the spec's "Skriv inte" column): no treat, cure, relief, therapy, clinically
  proven, diagnosis, hearing test or masking words, and their translations.

## sv

App Store Connect language: Swedish.

| Field | Text | Characters |
| --- | --- | --- |
| Name | `Tona: ljud vid tinnitus` | 23 |
| Subtitle | `Sömn och fokus när det tjuter` | 29 |
| Keywords | `öronsus,susningar,pip,öronen,brus,regn,hav,naturljud,somna,sova,avslappning,koncentration,dagbok` | 96 (98 bytes) |

The name is the spec's decision. "Det tjuter" is the app's own phrase (Det tjuter nu). The keywords are the
everyday words for how tinnitus sounds (öronsus, susningar, pip i öronen), the sounds Tona plays and what
the modes and the diary are for.

## en-US

App Store Connect language: English (U.S.).

| Field | Text | Characters |
| --- | --- | --- |
| Name | `Tona: Sound for Tinnitus` | 24 |
| Subtitle | `Sleep and focus when it rings` | 29 |
| Keywords | `ringing,ears,hiss,buzzing,whooshing,noise,rain,ocean,nature,asleep,relax,tone,pitch,diary,hum,night` | 99 (99 bytes) |

"ringing" and "ears" together cover "ringing ears"; hiss, buzzing, whooshing and hum are how people describe
their tinnitus. No "white noise" (the noise band is shaped around the user's tone, not white noise) and no
"relief" or "masking".

## de-DE

App Store Connect language: German.

| Field | Text | Characters |
| --- | --- | --- |
| Name | `Tona: Klänge bei Tinnitus` | 25 |
| Subtitle | `Einschlafen, wenn es pfeift` | 27 |
| Keywords | `Ohrgeräusche,Ohrensausen,Piepen,Rauschen,Regen,Meer,Natur,Schlaf,Fokus,Entspannung,Ton,Tagebuch` | 95 (96 bytes) |

"Klang" is the app's word for the sound (Dein Klang); the subtitle uses the mode names Einschlafen and Es
pfeift gerade. Ohrgeräusche and Ohrensausen are the everyday German words for tinnitus.

## nl-NL

App Store Connect language: Dutch.

| Field | Text | Characters |
| --- | --- | --- |
| Name | `Tona: geluid bij tinnitus` | 25 |
| Subtitle | `Slaap en focus als het piept` | 28 |
| Keywords | `oorsuizen,piepen,suizen,ruis,regen,zee,natuur,inslapen,slapen,ontspanning,concentratie,toon,dagboek` | 99 (99 bytes) |

"geluid" as in the app (Jouw geluid); "piept" from the mode Het piept nu. Oorsuizen is the everyday Dutch
word.

## es-ES

App Store Connect language: Spanish (Spain).

| Field | Text | Characters |
| --- | --- | --- |
| Name | `Tona: sonidos para acúfenos` | 27 |
| Subtitle | `Dormir cuando pitan los oídos` | 29 |
| Keywords | `tinnitus,pitido,zumbido,ruido,lluvia,mar,naturaleza,sueño,relajación,concentración,tono,diario` | 94 (97 bytes) |

The app says "acúfenos", the usual word in Spain; "tinnitus" is a keyword because many people search for it.
The subtitle comes from the mode Me pitan los oídos and Dormir.

## fr-FR

App Store Connect language: French.

| Field | Text | Characters |
| --- | --- | --- |
| Name | `Tona: sons pour acouphènes` | 26 |
| Subtitle | `S’endormir quand ça siffle` | 26 |
| Keywords | `tinnitus,sifflement,bourdonnement,oreilles,bruit,pluie,nature,dormir,détente,concentration,journal` | 98 (99 bytes) |

"acouphènes" as in the app; "tinnitus" is a keyword for those who search with it. The name has no space
before the colon, since every name starts with "Tona: ". The subtitle uses the mode names S’endormir and Ça
siffle maintenant. "dormir" is for the sleep searches: people in France search "sons pour dormir" and
"bruit pour dormir", and with the name's "sons pour" it matches the whole query. It is not a word of the
subtitle, whose word is "endormir".

## Before entering them

- Check in App Store Connect that each name is free; App Store names must be unique, and the spec asks for
  the title to be reserved and the trademark checked before launch.
- Only these six localizations are written. Others (for example English (U.K.), Spanish (Mexico) or French
  (Canada)) can be added as copies of the closest one.
- The owner reviews every field against the medical-device rules together with the store texts.
