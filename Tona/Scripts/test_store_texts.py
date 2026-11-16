#!/usr/bin/env python3
"""Checks Tona's App Store texts in Tona/AppStore.

- every locale folder (en-US, sv, de-DE, nl-NL, es-ES, fr-FR) holds exactly description.txt,
  promotional_text.txt and support.txt, UTF-8 without a byte order mark and not empty, and no other
  locale folder exists;
- the description is at most 4000 characters and the promotional text at most 170, after strip();
- the description ends with the terms line (Apple's standard EULA) and the privacy-policy line
  ([INTEGRITETSPOLICY-URL] until the owner has a URL), support.txt with the support contact
  ([SUPPORT-E-POST] until the owner has an address), the same in every language;
- the description and support.txt carry the three required notes (Tona does not replace care; new,
  one-sided or pulsing tinnitus and sudden hearing loss should be examined; a comfortable level), worded as
  in the app's catalog;
- name_subtitle_keywords.md has a table for every locale and no other: the name starts with "Tona: " and is
  at most 30 characters, the subtitle at most 30 and shares no word with the name, the keywords at most
  100 characters and 100 UTF-8 bytes, separated by commas without spaces, no empty or repeated entry, no
  word of the name or subtitle, no app or competitor name; every count the table states is right;
- review_notes.txt (written by another part of M4) is at most 4000 characters when it exists;
- no store text, name, subtitle or keyword makes a medical claim from the spec's "Skriv inte" column
  (a short per-language list plus the English one, case-insensitive, whole words);
- a free trial is never given a length: no sentence that mentions the trial names days, weeks or months.

Run from the repository root:
  python -m unittest discover -s Tona/Scripts -p test_store_texts.py -v
Standard library only.
"""
from __future__ import annotations

import re
import unittest
from pathlib import Path

APP = Path(__file__).resolve().parents[1]
STORE = APP / "AppStore"
TABLE = STORE / "name_subtitle_keywords.md"
REVIEW_NOTES = STORE / "review_notes.txt"
LINKS = APP / "App" / "TonaLinks.swift"

LOCALES = ["en-US", "sv", "de-DE", "nl-NL", "es-ES", "fr-FR"]
FILES = {"description.txt", "promotional_text.txt", "support.txt"}
EULA_URL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
PRIVACY_PLACEHOLDER = "[INTEGRITETSPOLICY-URL]"
SUPPORT_PLACEHOLDER = "[SUPPORT-E-POST]"

DESCRIPTION_LIMIT = 4000
PROMOTIONAL_LIMIT = 170
REVIEW_NOTES_LIMIT = 4000
NAME_LIMIT = 30
SUBTITLE_LIMIT = 30
KEYWORDS_LIMIT = 100


def language(locale: str) -> str:
    return locale.split("-")[0]


# Claims from the spec's "Skriv inte" column (treats or cures tinnitus, reduces your tinnitus, clinically
# proven therapy, diagnoses or measures your hearing), plus relief and masking, which make the same claim.
# Whole words or phrases, case-insensitive. Kept short on purpose: "Tona ersätter inte vård" and "Tona är
# ingen behandling" must pass, so the nouns for care and treatment are not on the list.
FORBIDDEN: dict[str, list[str]] = {
    "sv": [
        "behandlar", "botar", "bota", "botemedel", "lindrar", "lindring", "ljudlindring",
        "minskar din tinnitus", "minskar tinnitus", "terapi", "ljudterapi", "klinisk", "kliniskt",
        "diagnos", "diagnoser", "diagnostiserar", "mäter din hörsel", "mäter hörseln", "hörseltest",
        "maskerar din tinnitus", "maskerar tinnitus",
    ],
    "en": [
        "treats", "treat tinnitus", "treating tinnitus", "tinnitus treatment", "cure", "cures", "cured",
        "relieve", "relieves", "tinnitus relief", "reduces your tinnitus", "reduces tinnitus",
        "reduce tinnitus", "therapy", "therapeutic", "clinically", "diagnose", "diagnoses", "diagnosis",
        "hearing test", "measures your hearing", "masks your tinnitus", "tinnitus masker", "tinnitus masking",
    ],
    "de": [
        "behandelt", "heilt", "heilen", "Heilung", "lindert", "Linderung", "reduziert",
        "verringert deinen Tinnitus", "Therapie", "therapeutisch", "klinisch", "Diagnose",
        "diagnostiziert", "Hörtest", "misst dein Gehör", "maskiert",
    ],
    "nl": [
        "behandelt", "geneest", "genezing", "verlicht je tinnitus", "verlichting", "vermindert",
        "therapie", "klinisch", "diagnose", "diagnosticeert", "gehoortest", "hoortest", "meet je gehoor",
        "maskeert",
    ],
    "es": [
        "trata los acúfenos", "trata el tinnitus", "cura", "curar", "alivia", "aliviar", "alivio",
        "reduce tus acúfenos", "reduce los acúfenos", "terapia", "clínicamente", "diagnóstico",
        "diagnostica", "prueba auditiva", "test auditivo", "mide tu audición", "enmascara",
    ],
    "fr": [
        "traite les acouphènes", "traite vos acouphènes", "guérit", "guérir", "guérison", "soulage",
        "soulager", "soulagement", "réduit vos acouphènes", "réduit les acouphènes", "thérapie",
        "cliniquement", "diagnostic", "diagnostique", "test auditif", "mesure votre audition",
        "masque vos acouphènes",
    ],
}

# The three required notes, as the app's catalog words them ("Tona ersätter inte vård.", "Ny, ensidig eller
# pulserande tinnitus ...", "Håll ljudet på en bekväm nivå."). Each phrase must appear in the text.
REQUIRED_NOTES: dict[str, list[str]] = {
    "sv": ["Tona ersätter inte vård", "ensidig eller pulserande tinnitus", "plötslig hörselnedsättning",
           "bekväm nivå"],
    "en": ["Tona does not replace healthcare", "one-sided or pulsing tinnitus", "sudden hearing loss",
           "comfortable level"],
    "de": ["Tona ersetzt keine medizinische Versorgung", "einseitiger oder pulsierender Tinnitus",
           "plötzlicher Hörverlust", "angenehmen Pegel"],
    "nl": ["Tona vervangt geen zorg", "eenzijdige of kloppende tinnitus", "plotseling gehoorverlies",
           "prettig niveau"],
    "es": ["Tona no sustituye la atención sanitaria", "de un solo lado o pulsátiles",
           "pérdida auditiva repentina", "nivel cómodo"],
    "fr": ["Tona ne remplace pas un suivi médical", "d’un seul côté ou pulsatiles", "perte auditive soudaine",
           "niveau confortable"],
}

# Words that start a sentence about the free trial, and the units a trial length would use.
TRIAL_WORDS = ["provperiod", "trial", "probeabo", "probezeitraum", "testzeitraum", "proefperiode", "prueba",
               "essai"]
LENGTH_UNITS = [
    "dag", "dagar", "dagars", "vecka", "veckor", "veckors", "månad", "månader", "månaders",
    "day", "days", "week", "weeks", "month", "months",
    "tag", "tage", "tagen", "woche", "wochen", "monat", "monate",
    "dagen", "weken", "maand", "maanden",
    "día", "días", "semana", "semanas", "mes", "meses",
    "jour", "jours", "semaine", "semaines", "mois",
]

# App, competitor and trademark names that never belong in the keywords (Apple guideline 2.3.7).
NAMES_NOT_IN_KEYWORDS = {
    "tona", "apple", "iphone", "siri", "spotify", "calm", "headspace", "oto", "resound", "tinnitracks",
    "kalmeda", "beltone", "oticon", "phonak", "widex", "signia", "starkey", "noisli", "mynoise", "whist",
}


def phrase_pattern(phrase: str) -> re.Pattern[str]:
    words = [re.escape(w) for w in phrase.split()]
    return re.compile(r"(?<!\w)" + r"\s+".join(words) + r"(?!\w)", re.IGNORECASE)


def claims_in(text: str, lang: str) -> list[str]:
    phrases = FORBIDDEN.get(lang, []) + ([] if lang == "en" else FORBIDDEN["en"])
    return [p for p in phrases if phrase_pattern(p).search(text)]


def words(text: str) -> set[str]:
    return {w.casefold() for w in re.findall(r"[^\W_]+", text)}


def sentences(text: str) -> list[str]:
    return [s for s in re.split(r"(?<=[.!?…:;])\s+|\n+", text) if s.strip()]


def trial_length_sentences(text: str) -> list[str]:
    trial = re.compile(r"(?<!\w)(" + "|".join(TRIAL_WORDS) + r")", re.IGNORECASE)
    unit = re.compile(r"(?<!\w)(" + "|".join(LENGTH_UNITS) + r")(?!\w)", re.IGNORECASE)
    return [s for s in sentences(text) if trial.search(s) and unit.search(s)]


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def last_lines(text: str, count: int) -> list[str]:
    lines = [line.strip() for line in text.strip().splitlines() if line.strip()]
    return lines[-count:]


def parse_table(text: str) -> dict[str, dict[str, tuple[str, int, int | None]]]:
    """{locale: {"Name"|"Subtitle"|"Keywords": (value, stated characters, stated bytes or None)}}."""
    sections: dict[str, dict[str, tuple[str, int, int | None]]] = {}
    current: str | None = None
    row = re.compile(r"^\|\s*(Name|Subtitle|Keywords)\s*\|\s*`([^`]*)`\s*\|\s*(\d+)(?:\s*\((\d+)\s*bytes\))?\s*\|")
    for line in text.splitlines():
        if line.startswith("## "):
            title = line[3:].strip()
            current = title if " " not in title else None
            if current is not None:
                sections.setdefault(current, {})
            continue
        match = row.match(line)
        if match and current is not None:
            stated_bytes = int(match.group(4)) if match.group(4) else None
            sections[current][match.group(1)] = (match.group(2), int(match.group(3)), stated_bytes)
    return sections


class StoreFolderTests(unittest.TestCase):
    def test_every_locale_has_exactly_the_three_files(self):
        self.assertTrue(STORE.is_dir(), STORE)
        for locale in LOCALES:
            folder = STORE / locale
            self.assertTrue(folder.is_dir(), locale)
            names = {p.name for p in folder.iterdir() if not p.name.startswith(".")}
            self.assertEqual(names, FILES, locale)
            for name in FILES:
                self.assertTrue((folder / name).is_file(), f"{locale}/{name}")

    def test_no_other_locale_folder(self):
        locale_like = re.compile(r"^[a-z]{2,3}(-[A-Za-z]{2,4})?$")
        extra = [p.name for p in STORE.iterdir()
                 if p.is_dir() and locale_like.match(p.name) and p.name not in LOCALES]
        self.assertEqual(extra, [])

    def test_texts_are_clean_utf8_and_not_empty(self):
        for locale in LOCALES:
            for name in sorted(FILES):
                raw = (STORE / locale / name).read_bytes()
                text = raw.decode("utf-8")
                self.assertFalse(text.startswith("﻿"), f"{locale}/{name}: byte order mark")
                self.assertTrue(text.strip(), f"{locale}/{name} is empty")

    def test_lengths(self):
        for locale in LOCALES:
            description = read(STORE / locale / "description.txt").strip()
            promotional = read(STORE / locale / "promotional_text.txt").strip()
            self.assertLessEqual(len(description), DESCRIPTION_LIMIT, locale)
            self.assertLessEqual(len(promotional), PROMOTIONAL_LIMIT, locale)
            self.assertNotIn("\n", promotional, f"{locale}: the promotional text is one paragraph")

    def test_review_notes_limit(self):
        if not REVIEW_NOTES.exists():
            self.skipTest("review_notes.txt is not written yet")
        self.assertLessEqual(len(read(REVIEW_NOTES).strip()), REVIEW_NOTES_LIMIT)


class StoreTextContentTests(unittest.TestCase):
    def test_description_ends_with_terms_and_privacy_lines(self):
        privacy_values = set()
        for locale in LOCALES:
            terms, privacy = last_lines(read(STORE / locale / "description.txt"), 2)
            self.assertTrue(terms.endswith(" " + EULA_URL), f"{locale}: terms line {terms!r}")
            self.assertRegex(privacy, r"^[^:]+\s?:\s(\[INTEGRITETSPOLICY-URL\]|https://\S+)$", locale)
            privacy_values.add(privacy.rsplit(" ", 1)[-1])
        self.assertEqual(len(privacy_values), 1, f"one privacy-policy address in every language: {privacy_values}")

    def test_support_ends_with_contact(self):
        contacts = set()
        for locale in LOCALES:
            (contact,) = last_lines(read(STORE / locale / "support.txt"), 1)
            self.assertRegex(contact, r"^[^:]+\s?:\s(\[SUPPORT-E-POST\]|[^\s@]+@[^\s@]+\.[^\s@]+)$", locale)
            contacts.add(contact.rsplit(" ", 1)[-1])
        self.assertEqual(len(contacts), 1, f"one support contact in every language: {contacts}")

    def test_terms_link_matches_the_app(self):
        if not LINKS.exists():
            self.skipTest("App/TonaLinks.swift is not written yet")
        urls = re.findall(r'"(https://[^"]*apple\.com/legal[^"]*)"', read(LINKS))
        if not urls:
            self.skipTest("TonaLinks.swift names no Apple terms URL")
        self.assertIn(EULA_URL, urls)

    def test_required_notes(self):
        for locale in LOCALES:
            for name in ("description.txt", "support.txt"):
                text = read(STORE / locale / name)
                for note in REQUIRED_NOTES[language(locale)]:
                    self.assertIn(note.casefold(), text.casefold(), f"{locale}/{name}: {note!r}")

    def test_no_medical_claims_in_store_texts(self):
        for locale in LOCALES:
            for name in sorted(FILES):
                text = read(STORE / locale / name)
                self.assertEqual(claims_in(text, language(locale)), [], f"{locale}/{name}")

    def test_no_trial_length(self):
        for locale in LOCALES:
            for name in sorted(FILES):
                text = read(STORE / locale / name)
                self.assertEqual(trial_length_sentences(text), [], f"{locale}/{name}")
        self.assertEqual(trial_length_sentences(read(TABLE)), [], TABLE.name)


class NameSubtitleKeywordsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.table = parse_table(read(TABLE))

    def test_every_locale_has_name_subtitle_and_keywords(self):
        self.assertEqual(sorted(self.table), sorted(LOCALES))
        for locale in LOCALES:
            self.assertEqual(sorted(self.table[locale]), ["Keywords", "Name", "Subtitle"], locale)

    def test_stated_counts_are_right(self):
        for locale, fields in self.table.items():
            for field, (value, stated, stated_bytes) in fields.items():
                self.assertEqual(len(value), stated, f"{locale} {field}: {value!r}")
                if stated_bytes is not None:
                    self.assertEqual(len(value.encode("utf-8")), stated_bytes, f"{locale} {field} bytes")

    def test_name(self):
        for locale, fields in self.table.items():
            name = fields["Name"][0]
            self.assertTrue(name.startswith("Tona: ") and len(name) > len("Tona: "), f"{locale}: {name!r}")
            self.assertEqual(name, name.strip(), locale)
            self.assertLessEqual(len(name), NAME_LIMIT, f"{locale}: {name!r}")
        self.assertEqual(self.table["sv"]["Name"][0], "Tona: ljud vid tinnitus")

    def test_subtitle(self):
        for locale, fields in self.table.items():
            name, subtitle = fields["Name"][0], fields["Subtitle"][0]
            self.assertTrue(subtitle.strip(), locale)
            self.assertEqual(subtitle, subtitle.strip(), locale)
            self.assertLessEqual(len(subtitle), SUBTITLE_LIMIT, f"{locale}: {subtitle!r}")
            self.assertEqual(words(name) & words(subtitle), set(), f"{locale}: the subtitle repeats the name")

    def test_keywords(self):
        for locale, fields in self.table.items():
            keywords = fields["Keywords"][0]
            self.assertLessEqual(len(keywords), KEYWORDS_LIMIT, locale)
            self.assertLessEqual(len(keywords.encode("utf-8")), KEYWORDS_LIMIT, f"{locale}: bytes")
            self.assertIsNone(re.search(r"\s", keywords), f"{locale}: keywords without spaces")
            entries = keywords.split(",")
            self.assertNotIn("", entries, f"{locale}: empty keyword")
            folded = [e.casefold() for e in entries]
            self.assertEqual(len(folded), len(set(folded)), f"{locale}: repeated keyword")
            taken = words(fields["Name"][0]) | words(fields["Subtitle"][0])
            self.assertEqual([e for e in entries if words(e) & taken], [], f"{locale}: word of name or subtitle")
            self.assertEqual([e for e in entries if words(e) & NAMES_NOT_IN_KEYWORDS], [], f"{locale}: a name")

    def test_no_medical_claims(self):
        for locale, fields in self.table.items():
            for field, (value, _, _) in fields.items():
                self.assertEqual(claims_in(value.replace(",", " "), language(locale)), [], f"{locale} {field}")


class CheckerSelfTests(unittest.TestCase):
    """The checks catch what they should and let the allowed wording through."""

    def test_claims_are_caught(self):
        self.assertEqual(claims_in("Tona behandlar tinnitus.", "sv"), ["behandlar"])
        self.assertIn("treats", claims_in("Tona treats tinnitus.", "en"))
        self.assertIn("clinically", claims_in("Clinically proven sound therapy.", "en"))
        self.assertIn("diagnos", claims_in("Appen ställer diagnos.", "sv"))
        self.assertIn("Hörtest", claims_in("Mit Hörtest.", "de"))
        self.assertIn("guérit", claims_in("Tona guérit les acouphènes.", "fr"))
        self.assertIn("alivia", claims_in("Tona alivia los acúfenos.", "es"))
        self.assertIn("vermindert", claims_in("Tona vermindert je tinnitus.", "nl"))
        self.assertIn("cure", claims_in("Una cure per gli acufeni", "it"))  # English list everywhere

    def test_allowed_wording_passes(self):
        allowed = {
            "sv": "Tona ersätter inte vård och är ingen behandling. Ljud som gör tinnitus lättare att leva med. "
                  "Hjälper dig somna när det tjuter. Följ hur du mår över tid. Mikrofonen mäter bara ljudnivån.",
            "en": "Tona does not replace healthcare and is not a treatment. Sound that makes tinnitus easier "
                  "to live with. The microphone only measures how loud the room is.",
            "de": "Tona ersetzt keine medizinische Versorgung und ist keine Behandlung.",
            "nl": "Tona vervangt geen zorg en is geen behandeling.",
            "es": "Tona no sustituye la atención sanitaria y no es un tratamiento.",
            "fr": "Tona ne remplace pas un suivi médical ; ce n’est pas un traitement.",
        }
        for lang, text in allowed.items():
            self.assertEqual(claims_in(text, lang), [], lang)

    def test_whole_words_only(self):
        self.assertEqual(claims_in("Diagnostikverktyg saknas; botaniska ljud.", "sv"), [])
        self.assertEqual(claims_in("Secure, curious and accurate.", "en"), [])

    def test_trial_length_is_caught(self):
        self.assertTrue(trial_length_sentences("Nya prenumeranter får fyra dagars gratis provperiod."))
        self.assertTrue(trial_length_sentences("Start with a 7-day free trial."))
        self.assertTrue(trial_length_sentences("Kostenloses Probeabo für 1 Woche."))
        self.assertEqual(trial_length_sentences("New subscribers get a free trial. Trends over 14 and 90 days."), [])

    def test_parse_table(self):
        text = "## sv\n\n| Field | Text | Characters |\n| --- | --- | --- |\n" \
               "| Name | `Tona: x` | 7 |\n| Keywords | `a,b` | 3 (3 bytes) |\n## Other notes\n| Name | `y` | 1 |\n"
        self.assertEqual(parse_table(text), {"sv": {"Name": ("Tona: x", 7, None), "Keywords": ("a,b", 3, 3)}})


if __name__ == "__main__":
    unittest.main()
