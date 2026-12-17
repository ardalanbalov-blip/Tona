#!/usr/bin/env python3
"""Checks Siri's phrases: Resources/AppShortcuts.xcstrings against App/Intents/TonaShortcuts.swift.

- the catalog parses, its source language is Swedish and it has no duplicate keys;
- every key is translated into every shipped language (state translated, a non-empty value);
- every phrase names the app (${applicationName}) and every translation keeps the key's
  placeholders exactly (${applicationName}, ${mode}), each as often as the key;
- every phrase literal in TonaShortcuts.swift is a key of the catalog, and every key is a phrase
  there (no phrase without translations, no translation without a phrase);
- every Swift phrase contains \\(.applicationName), and there are at most ten App Shortcuts.

Run from the repository root:
  python -m unittest discover -s Tona/Scripts -p test_app_shortcuts.py -v
Standard library only.
"""
from __future__ import annotations

import json
import re
import sys
import unittest
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import localization_audit as la  # noqa: E402  (same folder: its Swift lexer finds the literals)

APP = Path(__file__).resolve().parents[1]
CATALOG = APP / "Resources" / "AppShortcuts.xcstrings"
SHORTCUTS = APP / "App" / "Intents" / "TonaShortcuts.swift"
LANGUAGES = ["en", "de", "nl", "es", "fr"]
# Apple allows at most ten App Shortcuts per app.
MAX_SHORTCUTS = 10
PLACEHOLDER = re.compile(r"\$\{([A-Za-z_]\w*)\}")
PHRASES_OPEN = re.compile(r"\bphrases\s*:\s*\[")


def no_duplicates(pairs):
    keys = [key for key, _ in pairs]
    duplicates = sorted(key for key, count in Counter(keys).items() if count > 1)
    if duplicates:
        raise ValueError(f"duplicate keys: {duplicates}")
    return dict(pairs)


def load_catalog(path: Path = CATALOG) -> dict:
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=no_duplicates)


def placeholders(text: str) -> Counter:
    return Counter(PLACEHOLDER.findall(text))


def interpolation_key(expr: str) -> str | None:
    """The catalog placeholder for a phrase interpolation: `.applicationName` -> ${applicationName},
    `\\.$mode` -> ${mode}; None for anything else."""
    expr = expr.strip()
    if expr == ".applicationName":
        return "${applicationName}"
    match = re.fullmatch(r"\\\.\$([A-Za-z_]\w*)", expr)
    return "${" + match.group(1) + "}" if match else None


def phrase_literals(src: str, path: str = "<swift>") -> list:
    """Every string literal inside a `phrases: [...]` array (comments do not count)."""
    swift = la.SwiftFile(src, path)
    mask = swift.mask
    spans = []
    for match in PHRASES_OPEN.finditer(mask):
        depth, i = 0, match.end() - 1
        while i < len(mask):
            if mask[i] in "([{":
                depth += 1
            elif mask[i] in ")]}":
                depth -= 1
                if depth == 0:
                    break
            i += 1
        spans.append((match.end(), i))
    return [lit for lit in swift.literals if any(a <= lit.start < b for a, b in spans)]


def phrase_key(lit) -> str | None:
    """The catalog key of a phrase literal; None when an interpolation is not a known placeholder."""
    out = []
    for part in lit.parts:
        if isinstance(part, str):
            out.append(part)
        else:
            key = interpolation_key(part.expr)
            if key is None:
                return None
            out.append(key)
    return "".join(out)


def count_shortcuts(src: str) -> int:
    mask = la.SwiftFile(src).mask
    return len(re.findall(r"\bAppShortcut\s*\(", mask))


class AppShortcutsCatalogTests(unittest.TestCase):
    def setUp(self):
        self.catalog = load_catalog()
        self.strings = self.catalog["strings"]

    def test_catalog_parses_with_swedish_source(self):
        self.assertEqual(self.catalog.get("sourceLanguage"), "sv")
        self.assertIsInstance(self.strings, dict)
        self.assertTrue(self.strings, "the catalog has no phrases")

    def test_every_key_is_translated_into_every_language(self):
        problems = []
        for key, entry in sorted(self.strings.items()):
            locs = entry.get("localizations", {})
            for lang in LANGUAGES:
                unit = locs.get(lang, {}).get("stringUnit")
                if unit is None:
                    problems.append(f"{key!r}: no {lang}")
                elif unit.get("state") != "translated":
                    problems.append(f"{key!r}/{lang}: state {unit.get('state')!r}")
                elif not str(unit.get("value", "")).strip():
                    problems.append(f"{key!r}/{lang}: empty value")
        self.assertEqual(problems, [])

    def test_every_phrase_names_the_app(self):
        missing = [key for key in self.strings if placeholders(key)["applicationName"] != 1]
        self.assertEqual(missing, [])

    def test_translations_keep_the_placeholders(self):
        problems = []
        for key, entry in sorted(self.strings.items()):
            want = placeholders(key)
            for lang, loc in sorted(entry.get("localizations", {}).items()):
                value = loc.get("stringUnit", {}).get("value", "")
                if placeholders(value) != want:
                    problems.append(f"{key!r}/{lang}: {value!r}")
        self.assertEqual(problems, [])

    def test_translations_differ_within_a_language(self):
        """Two phrases that read the same in one language would make Siri choose between intents."""
        problems = []
        for lang in LANGUAGES:
            values = [entry["localizations"][lang]["stringUnit"]["value"].casefold()
                      for entry in self.strings.values() if lang in entry.get("localizations", {})]
            problems += [f"{lang}: {value!r}" for value, count in Counter(values).items() if count > 1]
        self.assertEqual(problems, [])

    def test_line_endings_are_lf(self):
        self.assertNotIn(b"\r", CATALOG.read_bytes())


class TonaShortcutsSourceTests(unittest.TestCase):
    def setUp(self):
        self.src = SHORTCUTS.read_text(encoding="utf-8")
        self.literals = phrase_literals(self.src, str(SHORTCUTS))
        self.strings = load_catalog()["strings"]

    def test_phrases_are_found(self):
        self.assertTrue(self.literals, "no phrase literal found in TonaShortcuts.swift")

    def test_every_swift_phrase_names_the_app(self):
        missing = [lit.text for lit in self.literals
                   if not any(not isinstance(p, str) and p.expr.strip() == ".applicationName" for p in lit.parts)]
        self.assertEqual(missing, [])

    def test_every_swift_phrase_is_a_catalog_key(self):
        problems = []
        for lit in self.literals:
            key = phrase_key(lit)
            if key is None:
                problems.append(f"line {lit.line}: unknown interpolation in {lit.text!r}")
            elif key not in self.strings:
                problems.append(f"line {lit.line}: {key!r} is not in AppShortcuts.xcstrings")
        self.assertEqual(problems, [])

    def test_every_catalog_key_is_a_swift_phrase(self):
        used = {phrase_key(lit) for lit in self.literals}
        self.assertEqual(sorted(set(self.strings) - used), [])

    def test_at_most_ten_app_shortcuts(self):
        count = count_shortcuts(self.src)
        self.assertGreaterEqual(count, 1)
        self.assertLessEqual(count, MAX_SHORTCUTS)


class HelperTests(unittest.TestCase):
    def test_phrase_keys_from_swift(self):
        src = ('let a = "Spela"  // phrases: ["not \\(.applicationName)"]\n'
               'AppShortcut(intent: X(), phrases: ["Starta \\(.applicationName)",\n'
               '    "Starta \\(\\.$mode) i \\(.applicationName)"], shortTitle: "Starta")\n')
        keys = [phrase_key(lit) for lit in phrase_literals(src)]
        self.assertEqual(keys, ["Starta ${applicationName}", "Starta ${mode} i ${applicationName}"])
        self.assertEqual(count_shortcuts(src), 1)

    def test_unknown_interpolation_has_no_key(self):
        lits = phrase_literals('AppShortcut(intent: X(), phrases: ["Starta \\(name)"])\n')
        self.assertEqual([phrase_key(lit) for lit in lits], [None])

    def test_placeholders_count_repeats(self):
        self.assertEqual(placeholders("${mode} ${mode} ${applicationName}"),
                         Counter({"mode": 2, "applicationName": 1}))


if __name__ == "__main__":
    unittest.main()
