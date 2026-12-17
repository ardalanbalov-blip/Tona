# Kopierad från Misoki: Misoki/Scripts/test_concurrency_escapes.py @ 2c4107c7
"""Every concurrency escape in the app is listed with its invariant.

Run from the repository root, like the localization audit:
  python -m unittest discover -s Tona/Scripts -p test_concurrency_escapes.py -v

The app builds with SWIFT_STRICT_CONCURRENCY minimal, so the compiler checks no
`nonisolated(unsafe)` and no `@unchecked Sendable`. This test stops new ones from
slipping in unexplained: each must be in concurrency_escapes.json (file, kind,
symbol, invariant), and an entry whose escape is gone must be removed. The scan
reuses localization_audit's Swift lexer (comments and strings are blanked) and
its reading of Tona/project.yml. Read-only; standard library.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

import localization_audit as la

REGISTRY_PATH = Path(__file__).with_name('concurrency_escapes.json')
NONISOLATED = 'nonisolated(unsafe)'
UNCHECKED = '@unchecked Sendable'
STATUSES = {'locked', 'atomic', 'queue', 'immutable', 'timing'}
ESCAPE_RE = re.compile(r'nonisolated\(unsafe\)|@unchecked\s+Sendable')
PROPERTY_RE = re.compile(r'\b(?:var|let)\s+([A-Za-z_]\w*)')
TYPE_RE = re.compile(r'\b(?:class|struct|enum|actor|extension)\s+([A-Za-z_][\w.]*)')


def escapes_in(source: str, path: str) -> list[tuple[str, str, str]]:
    """(file, kind, symbol) of each escape in one Swift file's text."""
    mask = la.SwiftFile(source, path).mask
    out = []
    for m in ESCAPE_RE.finditer(mask):
        line_start = mask.rfind('\n', 0, m.start()) + 1
        line_end = mask.find('\n', m.end())
        line_end = len(mask) if line_end < 0 else line_end
        if m.group(0).startswith('nonisolated'):
            found = PROPERTY_RE.search(mask, m.end(), line_end)
            out.append((path, NONISOLATED, found.group(1) if found else '?'))
        else:
            found = list(TYPE_RE.finditer(mask, line_start, m.start()))
            out.append((path, UNCHECKED, found[-1].group(1) if found else '?'))
    return out


def scan_app() -> list[tuple[str, str, str]]:
    out = []
    for path in la.app_swift_files():
        out += escapes_in(path.read_text(encoding='utf-8'), la.rel_app(path))
    return out


class ScannerTests(unittest.TestCase):
    def test_properties_types_and_comments(self):
        src = '\n'.join([
            'final class Box: @unchecked Sendable {',
            '    nonisolated(unsafe) private var mirror: Int = 0',
            '    // nonisolated(unsafe) var inAComment = 0',
            '    let text = "@unchecked Sendable"',
            '}',
            'private final class Inner: NSObject, URLSessionTaskDelegate, @unchecked Sendable {}',
            'extension Outer.Thing: @unchecked Sendable {}',
        ])
        self.assertEqual(escapes_in(src, 'T.swift'), [
            ('T.swift', UNCHECKED, 'Box'),
            ('T.swift', NONISOLATED, 'mirror'),
            ('T.swift', UNCHECKED, 'Inner'),
            ('T.swift', UNCHECKED, 'Outer.Thing'),
        ])


class RegistryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.registry = json.loads(REGISTRY_PATH.read_text(encoding='utf-8'))['escapes']
        cls.found = scan_app()

    def test_entries_are_complete(self):
        seen = set()
        for entry in self.registry:
            key = (entry.get('file'), entry.get('kind'), entry.get('symbol'))
            with self.subTest(escape=key):
                self.assertNotIn(key, seen)
                seen.add(key)
                self.assertIn(entry.get('kind'), {NONISOLATED, UNCHECKED})
                self.assertIn(entry.get('status'), STATUSES)
                self.assertTrue(isinstance(entry.get('invariant'), str) and entry['invariant'].strip())

    def test_every_escape_is_listed(self):
        listed = {(e['file'], e['kind'], e['symbol']) for e in self.registry}
        unlisted = sorted(set(self.found) - listed)
        self.assertEqual(unlisted, [], 'new concurrency escape(s): prefer a lock, an Atomic or the main actor; '
                                       'otherwise add each to Tona/Scripts/concurrency_escapes.json with its invariant')
        self.assertEqual(len(self.found), len(set(self.found)), 'one symbol has two escapes of the same kind')

    def test_no_stale_entries(self):
        listed = {(e['file'], e['kind'], e['symbol']) for e in self.registry}
        self.assertEqual(sorted(listed - set(self.found)), [], 'escape(s) gone from the code: remove their entries')


if __name__ == '__main__':
    unittest.main()
