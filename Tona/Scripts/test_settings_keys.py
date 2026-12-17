# Kopierad från Misoki: Misoki/Scripts/test_settings_keys.py @ 2c4107c7
"""Every persisted key the app spells out is listed in settings_keys.json.

Run from the repository root, like the localization audit:
  python -m unittest discover -s Tona/Scripts -p test_settings_keys.py -v

The scan reuses localization_audit's Swift lexer and its reading of
Tona/project.yml, so it sees exactly the Swift files the app compiles. A
string literal whose text (up to its first interpolation) looks like tona.x
is a key or key prefix: it must be in "keys" or "not_settings". An entry no
longer found in the sources fails too, unless it is kind "legacy" or marked
"optional". Every Tona key starts with tona.; the registry pattern also
matches misoki.x, miso.x and hearing.x, so a key left behind in code copied
from Misoki fails here instead of slipping past. Read-only; standard library.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

import localization_audit as la

REGISTRY_PATH = Path(__file__).with_name('settings_keys.json')
KINDS = {'setting', 'marker', 'legacy'}
MISOKI_PREFIXES = ('misoki.', 'miso.', 'hearing.')


def load_registry() -> dict:
    return json.loads(REGISTRY_PATH.read_text(encoding='utf-8'))


def scan_literals(source: str, path: str, pattern: re.Pattern) -> dict[str, dict]:
    """{literal: {'prefix': bool, 'where': [path:line]}} for one Swift file's text."""
    found: dict[str, dict] = {}
    sf = la.SwiftFile(source, path)
    for lit in sf.literals:
        head = lit.parts[0] if lit.parts and isinstance(lit.parts[0], str) else ''
        if not pattern.fullmatch(head):
            continue
        entry = found.setdefault(head, {'prefix': False, 'where': []})
        entry['prefix'] = entry['prefix'] or len(lit.parts) > 1 or head.endswith('.')
        entry['where'].append(f'{path}:{lit.line}')
    return found


def scan_app(pattern: re.Pattern) -> dict[str, dict]:
    found: dict[str, dict] = {}
    for path in la.app_swift_files():
        for key, entry in scan_literals(path.read_text(encoding='utf-8'), la.rel_app(path), pattern).items():
            merged = found.setdefault(key, {'prefix': False, 'where': []})
            merged['prefix'] = merged['prefix'] or entry['prefix']
            merged['where'] += entry['where']
    return found


class ScannerTests(unittest.TestCase):
    PATTERN = re.compile(r'^(?:tona|misoki|miso|hearing)\.[A-Za-z0-9_.-]*$')

    def test_keys_prefixes_and_other_text(self):
        src = '\n'.join([
            'static let key = "tona.sound.v1"',
            'let a = "tona.mode.level." + mode.rawValue',
            'let b = "tona.timer.\\(mode)"',
            'Text("Tona spelar ditt ljud")',
            '// "tona.in.a.comment"',
            'let c = "com.enovira.tona.audio"',
            'let d = "tona.v1 with spaces"',
            'static let left = "misoki.onboardingComplete"',
        ])
        found = scan_literals(src, 'T.swift', self.PATTERN)
        self.assertEqual(sorted(found), ['misoki.onboardingComplete', 'tona.mode.level.', 'tona.sound.v1',
                                         'tona.timer.'])
        self.assertFalse(found['tona.sound.v1']['prefix'])
        self.assertTrue(found['tona.mode.level.']['prefix'])
        self.assertTrue(found['tona.timer.']['prefix'])
        self.assertFalse(found['misoki.onboardingComplete']['prefix'])
        self.assertEqual(found['tona.sound.v1']['where'], ['T.swift:1'])


class RegistryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.registry = load_registry()
        cls.pattern = re.compile(cls.registry['pattern'])
        cls.found = scan_app(cls.pattern)

    def test_app_sources_are_found(self):
        # A wrong path or target name in project.yml would make every check pass with zero files.
        self.assertTrue(la.app_swift_files(), 'no Swift files found through Tona/project.yml')

    def test_pattern_also_catches_misoki_keys(self):
        for literal in ('tona.sound.v1', 'misoki.autoStopMinutes', 'miso.v5.level', 'hearing.pilot.code'):
            self.assertTrue(self.pattern.fullmatch(literal), literal)

    def test_every_registered_literal_is_a_tona_key(self):
        for name in list(self.registry['keys']) + list(self.registry['not_settings']):
            with self.subTest(literal=name):
                self.assertTrue(name.startswith('tona.'), 'Tona registers only tona. literals')

    def test_no_misoki_key_left_in_the_code(self):
        left = {k: v['where'][:3] for k, v in self.found.items() if k.startswith(MISOKI_PREFIXES)}
        self.assertEqual(left, {}, 'a key copied from Misoki: rename it to tona.<name> and register it in '
                                   'Tona/Scripts/settings_keys.json')

    def test_registry_entries_are_complete(self):
        keys, others = self.registry['keys'], self.registry['not_settings']
        self.assertFalse(set(keys) & set(others), 'a literal is both a key and not a setting')
        for name, entry in keys.items():
            with self.subTest(key=name):
                self.assertTrue(self.pattern.fullmatch(name))
                self.assertIn(entry.get('kind'), KINDS)
                for field in ('owner', 'type', 'default'):
                    self.assertIsInstance(entry.get(field), str)
                    self.assertTrue(entry[field].strip())
        for name, what in others.items():
            with self.subTest(not_setting=name):
                self.assertTrue(self.pattern.fullmatch(name))
                self.assertTrue(isinstance(what, str) and what.strip())

    def test_every_literal_is_registered(self):
        known = set(self.registry['keys']) | set(self.registry['not_settings'])
        missing = {k: v['where'][:3] for k, v in self.found.items() if k not in known}
        self.assertEqual(missing, {}, 'new persisted key(s): add them to Tona/Scripts/settings_keys.json '
                                      '(owner, type, default; a replaced key needs a migration with a fallback and a test)')

    def test_prefixes_are_marked(self):
        unmarked = sorted(k for k, v in self.found.items()
                          if v['prefix'] and k in self.registry['keys'] and not self.registry['keys'][k].get('prefix'))
        self.assertEqual(unmarked, [], 'keys built at run time need "prefix": true')

    def test_no_stale_entries(self):
        stale = sorted(k for k, entry in self.registry['keys'].items()
                       if k not in self.found and entry.get('kind') != 'legacy' and not entry.get('optional'))
        stale += sorted(k for k in self.registry['not_settings'] if k not in self.found)
        self.assertEqual(stale, [], 'entries no longer in the sources: remove them, or mark a key kind "legacy"')


if __name__ == '__main__':
    unittest.main()
