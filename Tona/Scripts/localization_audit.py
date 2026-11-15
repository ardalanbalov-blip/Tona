#!/usr/bin/env python3
# Kopierad från Misoki: Misoki/Scripts/localization_audit.py @ 2c4107c7
"""Checks that every text Tona shows exists in every shipped language.

Swedish is the source language: the Swedish text is the key in
Resources/Localizable.xcstrings. The audit scans every Swift file of the app
target (and of the widget extension, once project.yml has one), finds each
literal that Swift localizes (String(localized:), Text, Button,
LocalizedStringResource, ...) and checks the string catalogs against the
languages in localization_audit.json.

Workflow for new or changed texts:
  1. Wrap the Swedish text in String(localized: "...") (or a SwiftUI view
     that takes a LocalizedStringKey).
  2. python localization_audit.py todo --languages en --out en.json
     Write `en` for every entry, resolve each '%?' to the value's specifier
     (String %@, Int %lld, Double %lf), then: localization_audit.py merge en.json
  3. Repeat step 2 with --languages de,nl,es,fr. Developer-only texts can be
     filled with English: localization_audit.py fill-developer
  4. python localization_audit.py check   (prints nothing and exits 0 when done)

Data keys: the sound lab's Swedish sound names and group titles
(Resources/Soundscapes/Lab/lab.json) are keys the app looks up from data. Each
needs an entry with every language, merged with manual:true unless a Swift
literal uses the same text (data_keys, data_key_problems).

Gate: python -m unittest discover -s Tona/Scripts -p test_localization_audit.py
Standard library only. Every read and write is UTF-8 with LF line endings.
"""

from __future__ import annotations

import argparse
import bisect
import fnmatch
import json
import os
import plistlib
import re
import sys
import unicodedata
from pathlib import Path

ROOT = Path(os.path.abspath(__file__)).parents[2]
APP = ROOT / 'Tona'
CONFIG_PATH = Path(__file__).with_name('localization_audit.json')
MAIN_CATALOG = 'Tona/Resources/Localizable.xcstrings'
# The sound lab's catalogue: its Swedish sound names and group titles are catalog keys (data_keys).
LAB_MANIFEST = 'Resources/Soundscapes/Lab/lab.json'

# Callees whose unlabelled first argument is a LocalizedStringKey or resource.
LOCALIZING_CALLEES = {
    'Text', 'Button', 'Toggle', 'Label', 'Section', 'Picker', 'Stepper', 'Link', 'Menu',
    'LabeledContent', 'TextField', 'SecureField', 'DisclosureGroup', 'ContentUnavailableView',
    'GroupBox', 'ProgressView', 'Tab', 'ShareLink', '.navigationTitle', '.accessibilityLabel',
    '.accessibilityHint', '.accessibilityValue', '.help', '.alert', '.confirmationDialog',
    '.badge', 'LocalizedStringResource', 'LocalizedStringKey', 'IntentDescription',
    '.configurationDisplayName', '.description',
}
LOCALIZED_PARAM_TYPES = ('LocalizedStringKey', 'LocalizedStringResource', 'String.LocalizationValue')
IGNORED_CALLEES = {
    'print', 'NSLog', 'os_log', 'record', 'fatalError', 'assert', 'assertionFailure',
    'precondition', 'preconditionFailure', '.accessibilityIdentifier', 'Logger',
}
IGNORED_LABELS = {'comment', 'systemImage', 'forKey', 'subsystem', 'category', 'systemName', 'defaultValue'}
SWEDISH_WORDS = re.compile(
    r'\b(?:och|inte|eller|kunde|saknas|finns|kvar|av|från|till|är|med|för|att|som|ingen|inget|vald|'
    r'välj|ljud|ljudet|lokalt|fel|stoppades|uppladdningen|mikrofon|sekunder|klar|igen)\b', re.IGNORECASE)
SWEDISH_CHARS = re.compile('[åäöÅÄÖ]')
SPEC = r'%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[@dDiuUxXoOfFeEgGcCsSpaA]'
SPEC_RE = re.compile(SPEC)
STRICT_SPEC_RE = re.compile(r'%(\d+\$)?(@|lld|ld|d|lf|f|llu|lu|u|\.\d+l?f)')
TOKEN_RE = re.compile(r'%%|' + SPEC)
KEY_STYLE_RE = re.compile(r'^[a-z][A-Za-z0-9_-]*(?:\.[A-Za-z0-9_-]+)+$')
UNKNOWN = '%?'
MARKER = '\\(…)'
STATES = {'translated', 'needs_review', 'new', 'stale'}
ENTRY_FIELDS = {'comment', 'extractionState', 'shouldTranslate', 'localizations'}


# ---------------------------------------------------------------- Swift lexer

class Interp:
    __slots__ = ('expr', 'start', 'end')

    def __init__(self, expr: str, start: int, end: int):
        self.expr, self.start, self.end = expr, start, end


class Literal:
    __slots__ = ('start', 'end', 'line', 'parts', 'localized', 'label', 'callee', 'ignored', 'path')

    def __init__(self, start: int, end: int, parts: list):
        self.start, self.end, self.parts = start, end, parts
        self.line = 0
        self.localized = False
        self.label = None
        self.callee = None
        self.ignored = False
        self.path = ''

    @property
    def interps(self) -> list:
        return [p for p in self.parts if isinstance(p, Interp)]

    @property
    def text(self) -> str:
        """Decoded text with each interpolation shown as \\(…)."""
        return ''.join(p if isinstance(p, str) else MARKER for p in self.parts)

    @property
    def plain(self) -> str:
        return ''.join(p for p in self.parts if isinstance(p, str))


RAW_START = re.compile(r'(#*)("""|")')
SIMPLE_ESCAPES = {'n': '\n', 't': '\t', 'r': '\r', '0': '\0', '"': '"', "'": "'", '\\': '\\'}


class SwiftFile:
    """Finds string literals, blanks comments and literal bodies in `mask`."""

    def __init__(self, src: str, path: str = '<swift>'):
        self.src = src
        self.path = path
        self.n = len(src)
        self.literals: list[Literal] = []
        self._mask = list(src)
        self._code(0, top=True)
        self.mask = ''.join(self._mask)
        self.literals.sort(key=lambda lit: lit.start)
        self.starts = {lit.start: lit for lit in self.literals}
        newlines = [i for i, ch in enumerate(src) if ch == '\n']
        for lit in self.literals:
            lit.line = bisect.bisect_left(newlines, lit.start) + 1
            lit.path = path

    def _blank(self, a: int, b: int) -> None:
        for i in range(a, b):
            if self._mask[i] != '\n':
                self._mask[i] = ' '

    def _code(self, i: int, top: bool = False) -> int:
        """Scans code; inside an interpolation returns the index of its closing ')'."""
        src, n, depth = self.src, self.n, 0
        while i < n:
            c = src[i]
            if c == '/' and src.startswith('//', i):
                j = src.find('\n', i)
                j = n if j < 0 else j
                self._blank(i, j)
                i = j
                continue
            if c == '/' and src.startswith('/*', i):
                j = self._block_comment(i)
                self._blank(i, j)
                i = j
                continue
            if c in '#"':
                m = RAW_START.match(src, i)
                if m and (c == '"' or m.group(1)):
                    i = self._string(i, m)
                    continue
            if c == '(':
                depth += 1
            elif c == ')':
                if depth == 0 and not top:
                    return i
                depth -= 1
            i += 1
        return n

    def _block_comment(self, i: int) -> int:
        src, n, depth = self.src, self.n, 0
        while i < n:
            if src.startswith('/*', i):
                depth += 1
                i += 2
            elif src.startswith('*/', i):
                depth -= 1
                i += 2
                if depth == 0:
                    return i
            else:
                i += 1
        return n

    def _string(self, start: int, m: re.Match) -> int:
        src, n = self.src, self.n
        hashes, quote = m.group(1), m.group(2)
        multiline = quote == '"""'
        close = quote + hashes
        esc = '\\' + hashes
        i = m.end()
        indent = 0
        if multiline:
            end_at = src.find(close, i)
            end_at = n if end_at < 0 else end_at
            line_start = src.rfind('\n', i, end_at)
            if line_start >= 0:
                tail = src[line_start + 1:end_at]
                indent = len(tail) if tail.strip() == '' else 0
            nl = src.find('\n', i)
            i = n if nl < 0 else nl + 1
        parts: list = []
        buf: list[str] = []
        seg = m.end()
        at_line_start = multiline

        def flush():
            if buf:
                parts.append(''.join(buf))
                buf.clear()

        end = body_end = n
        while i < n:
            if at_line_start:
                at_line_start = False
                k = 0
                while k < indent and i < n and src[i] in ' \t':
                    i += 1
                    k += 1
                continue
            if src.startswith(esc, i):
                j = i + len(esc)
                ch = src[j] if j < n else ''
                if ch == '(':
                    flush()
                    self._blank(seg, j)
                    e = self._code(j + 1)
                    parts.append(Interp(src[j + 1:e], j + 1, e))
                    seg = e + 1
                    i = e + 1
                    continue
                if ch in SIMPLE_ESCAPES:
                    buf.append(SIMPLE_ESCAPES[ch])
                    i = j + 1
                    continue
                if ch == 'u' and src.startswith('{', j + 1):
                    k = src.find('}', j)
                    buf.append(chr(int(src[j + 2:k], 16)))
                    i = k + 1
                    continue
                if multiline and ch in '\r\n':
                    i = j + 1 + (1 if src.startswith('\r\n', j) else 0)
                    at_line_start = True
                    continue
                buf.append(ch)
                i = j + 1
                continue
            if src.startswith(close, i):
                body_end, end = i, i + len(close)
                break
            ch = src[i]
            if ch == '\n':
                if not multiline:
                    body_end = end = i
                    break
                at_line_start = True
            buf.append(ch)
            i += 1
        self._blank(seg, max(seg, body_end))
        flush()
        if multiline and parts and isinstance(parts[-1], str) and parts[-1].endswith('\n'):
            parts[-1] = parts[-1][:-1]
            if not parts[-1]:
                parts.pop()
        self.literals.append(Literal(start, end, parts))
        return end

    # ------------------------------------------------------------ structure

    def collapse(self, a: int, b: int) -> str:
        """Masked text of [a, b) with each top-level literal replaced by 'L'."""
        out, i = [], a
        while i < b:
            lit = self.starts.get(i)
            if lit is not None:
                out.append('L')
                i = lit.end
                continue
            out.append(self.mask[i])
            i += 1
        return ''.join(out)

    def enclosing_open(self, pos: int) -> int | None:
        """Index of the unmatched '(' around pos, or None when a [ or { comes first."""
        mask, depth, i = self.mask, 0, pos - 1
        while i >= 0:
            ch = mask[i]
            if ch in ')]}':
                depth += 1
            elif ch in '([{':
                if depth == 0:
                    return i if ch == '(' else None
                depth -= 1
            i -= 1
        return None

    def callee(self, open_: int) -> str:
        before = self.mask[max(0, open_ - 160):open_]
        m = re.search(r'(\.?)\s*([A-Za-z_]\w*)\s*(?:<[^()]*>)?\s*$', before)
        if not m:
            return ''
        name = m.group(2)
        if name[0].isupper():
            return name
        return ('.' + name) if m.group(1) else name

    def receiver(self, open_: int) -> str:
        before = self.mask[max(0, open_ - 160):open_]
        m = re.search(r'([A-Za-z_][\w.]*)\s*$', before)
        return m.group(1) if m else ''

    def argument(self, open_: int, pos: int) -> tuple[int, int, int]:
        """(index, start, end) of the argument of the call at open_ containing pos."""
        mask, depth, i, index, arg_start = self.mask, 0, open_ + 1, 0, open_ + 1
        found = None
        while i < self.n:
            lit = self.starts.get(i)
            if lit is not None:
                if lit.start <= pos < lit.end and found is None:
                    found = index
                i = lit.end
                continue
            ch = mask[i]
            if ch in '([{':
                depth += 1
            elif ch in ')]}':
                if depth == 0:
                    return (found if found is not None else index), arg_start, i
                depth -= 1
            elif ch == ',' and depth == 0:
                if found is not None:
                    return found, arg_start, i
                index += 1
                arg_start = i + 1
            if i == pos and found is None:
                found = index
            i += 1
        return (found if found is not None else index), arg_start, self.n


def local_localized_funcs(sf: SwiftFile) -> set[tuple[str, str]]:
    """(func name, label) of file-local funcs whose parameter is a localized type."""
    out = set()
    for m in re.finditer(r'\bfunc\s+([A-Za-z_]\w*)\s*(?:<[^>]*>)?\s*\(', sf.mask):
        open_ = m.end() - 1
        depth, i = 0, open_ + 1
        while i < sf.n:
            ch = sf.mask[i]
            if ch in '([{':
                depth += 1
            elif ch in ')]}':
                if depth == 0:
                    break
                depth -= 1
            i += 1
        params = sf.mask[open_ + 1:i]
        for p in params.split(','):
            pm = re.match(r'\s*([A-Za-z_]\w*)(?:\s+([A-Za-z_]\w*))?\s*:\s*([\w.]+)', p)
            if pm and pm.group(3) in LOCALIZED_PARAM_TYPES:
                out.add((m.group(1), pm.group(1)))
    return out


def classify(sf: SwiftFile) -> list[Literal]:
    funcs = local_localized_funcs(sf)
    for lit in sf.literals:
        before = sf.mask[max(0, lit.start - 120):lit.start]
        if re.search(r':\s*LocalizedStringResource\??\s*=\s*$', before):
            lit.localized = True
            lit.callee = 'LocalizedStringResource'
            continue
        open_ = sf.enclosing_open(lit.start)
        if open_ is None:
            continue
        index, a, b = sf.argument(open_, lit.start)
        arg = sf.collapse(a, b).strip()
        label = None
        lm = re.match(r'^([A-Za-z_]\w*)\s*:(?!:)', arg)
        if lm:
            label = lm.group(1)
            arg = arg[lm.end():].strip()
        callee = sf.callee(open_)
        lit.label, lit.callee = label, callee
        shape_ok = arg == 'L' or re.fullmatch(r'.+\?\s*L\s*:\s*L', arg, re.S) is not None
        if not shape_ok:
            continue
        if callee == 'String' and label == 'localized' and index == 0:
            lit.localized = True
        elif callee in LOCALIZING_CALLEES and label is None and index == 0:
            lit.localized = True
        elif (callee, label or '_') in funcs:
            lit.localized = True
        elif callee == '.accessibilityAction' and label == 'named':
            lit.localized = True
    return sf.literals


def is_ignored_plain(sf: SwiftFile, lit: Literal) -> bool:
    if lit.label in IGNORED_LABELS:
        return True
    pos = lit.start
    while True:
        open_ = sf.enclosing_open(pos)
        if open_ is None:
            return False
        callee = sf.callee(open_)
        if callee in IGNORED_CALLEES:
            return True
        if re.search(r'(?:^|\.)(?:[Ll]ogger|log)\s*\.\s*\w+$', sf.receiver(open_)):
            return True
        if callee == 'Image':
            _, a, b = sf.argument(open_, pos)
            if re.match(r'\s*systemName\s*:', sf.collapse(a, b)):
                return True
        pos = open_


def looks_swedish(text: str) -> bool:
    text = text.replace(MARKER, ' ')
    return bool(SWEDISH_CHARS.search(text) or SWEDISH_WORDS.search(text))


def has_letters(text: str) -> bool:
    return any(ch.isalpha() for ch in text.replace(MARKER, ''))


# ------------------------------------------------------------- keys

def _split_top(expr: str, sep: str) -> list[str]:
    parts, depth, cur, i = [], 0, [], 0
    in_str = False
    while i < len(expr):
        ch = expr[i]
        if ch == '"':
            in_str = not in_str
        if not in_str:
            if ch in '([{':
                depth += 1
            elif ch in ')]}':
                depth -= 1
            elif depth == 0 and expr.startswith(sep, i):
                parts.append(''.join(cur))
                cur = []
                i += len(sep)
                continue
        cur.append(ch)
        i += 1
    parts.append(''.join(cur))
    return parts


def infer_specifier(expr: str) -> str | None:
    e = expr.strip()
    spec = re.search(r',\s*specifier\s*:\s*"([^"]*)"\s*$', e)
    if spec:
        return spec.group(1)
    if re.search(r',\s*format\s*:', e):
        return '%@'
    q = _split_top(e, ' ? ')
    if len(q) == 2:
        branches = _split_top(q[1], ' : ')
        if len(branches) == 2:
            a, b = infer_specifier(branches[0]), infer_specifier(branches[1])
            return a if a and a == b else None
    if re.match(r'^-?\d+$', e) or re.match(r'^Int\(', e) or re.search(r'\.count$', e):
        return '%lld'
    if re.match(r'^Double\(', e):
        return '%lf'
    if re.match(r'^Float\(', e):
        return '%f'
    if (re.match(r'^(?:String|Text|Image)\(', e) or re.search(r'\.formatted\(.*\)$', e, re.S)
            or re.search(r'\.(?:localizedDescription|description)$', e) or re.match(r'^".*"$', e, re.S)):
        return '%@'
    return None


def literal_key(lit: Literal) -> str:
    """The catalog key Swift derives; unknown specifier positions are '%?'."""
    if not lit.interps:
        return lit.plain
    out = []
    for p in lit.parts:
        if isinstance(p, str):
            out.append(p.replace('%', '%%'))
        else:
            out.append(infer_specifier(p.expr) or UNKNOWN)
    return ''.join(out)


def key_pattern(key: str) -> re.Pattern | None:
    if UNKNOWN not in key:
        return None
    return re.compile(''.join(SPEC if piece == UNKNOWN else re.escape(piece)
                              for piece in re.split(r'(%\?)', key) if piece != ''))


def specifiers(text: str) -> list[tuple[int | None, str]]:
    out = []
    for m in TOKEN_RE.finditer(text):
        tok = m.group(0)
        if tok == '%%':
            continue
        pm = re.match(r'%(\d+)\$(.*)', tok)
        out.append((int(pm.group(1)), '%' + pm.group(2)) if pm else (None, tok))
    return out


def specifiers_match(key: str, value: str) -> bool:
    if not STRICT_SPEC_RE.search(key.replace('%%', '')):
        return True
    want = [s for _, s in specifiers(key)]
    got = specifiers(value)
    if any(pos is not None for pos, _ in got):
        if not all(pos is not None for pos, _ in got):
            return False
        ordered = sorted(got)
        if [pos for pos, _ in ordered] != list(range(1, len(ordered) + 1)):
            return False
        return [s for _, s in ordered] == want
    return [s for _, s in got] == want


# ------------------------------------------------------------- catalogs

def _no_duplicates(pairs):
    out = {}
    for k, v in pairs:
        if k in out:
            raise ValueError(f'duplicate JSON key {k!r}')
        out[k] = v
    return out


def unit_values(unit) -> list[str]:
    values = []
    if 'stringUnit' in unit:
        values.append(unit['stringUnit']['value'])
    for cases in unit.get('variations', {}).values():
        for sub in cases.values():
            values.extend(unit_values(sub))
    return values


def _validate_unit(key, lang, unit):
    if not isinstance(unit, dict) or not ({'stringUnit', 'variations'} & set(unit)):
        raise ValueError(f'{key!r}/{lang}: localization needs stringUnit or variations')
    if 'stringUnit' in unit:
        su = unit['stringUnit']
        if su.get('state') not in STATES or not isinstance(su.get('value'), str):
            raise ValueError(f'{key!r}/{lang}: bad stringUnit {su!r}')
    for cases in unit.get('variations', {}).values():
        for sub in cases.values():
            _validate_unit(key, lang, sub)


def validate_catalog(data) -> None:
    if data.get('sourceLanguage') != 'sv' or data.get('version') != '1.0':
        raise ValueError('catalog must have sourceLanguage sv and version 1.0')
    if not isinstance(data.get('strings'), dict):
        raise ValueError('catalog strings must be an object')
    for key, entry in data['strings'].items():
        extra = set(entry) - ENTRY_FIELDS
        if extra:
            raise ValueError(f'{key!r}: unexpected fields {sorted(extra)}')
        for lang, unit in entry.get('localizations', {}).items():
            _validate_unit(key, lang, unit)


def parse_catalog(text: str) -> dict:
    data = json.loads(text, object_pairs_hook=_no_duplicates)
    validate_catalog(data)
    return data


def load_catalog(path: Path) -> dict:
    return parse_catalog(Path(path).read_text(encoding='utf-8'))


def dump_catalog(data: dict) -> str:
    return json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True, separators=(',', ' : ')) + '\n'


def write_catalog(path: Path, data: dict) -> None:
    validate_catalog(data)
    Path(path).write_text(dump_catalog(data), encoding='utf-8', newline='\n')


# ------------------------------------------------------------- project

def load_config() -> dict:
    return json.loads(CONFIG_PATH.read_text(encoding='utf-8'))


def _yaml_list(value: str) -> list[str]:
    return [v.strip().strip('"\'') for v in value.strip()[1:-1].split(',') if v.strip()]


def target_sources(yml: Path, target: str) -> list[tuple[str, list[str]]]:
    """(path, excludes) of a target's sources, read from XcodeGen YAML as text."""
    lines = yml.read_text(encoding='utf-8').splitlines()
    out: list[tuple[str, list[str]]] = []
    in_targets = in_target = in_sources = in_excludes = False
    for line in lines:
        stripped = line.strip()
        if not stripped or stripped.startswith('#'):
            continue
        indent = len(line) - len(line.lstrip(' '))
        if indent == 0:
            in_targets = stripped == 'targets:'
            in_target = in_sources = False
            continue
        if not in_targets:
            continue
        if indent == 2:
            in_target = stripped == f'{target}:'
            in_sources = False
            continue
        if not in_target:
            continue
        if indent == 4:
            in_sources = stripped == 'sources:'
            in_excludes = False
            continue
        if not in_sources:
            continue
        m = re.match(r'-\s+path:\s*(.+)$', stripped)
        if m and indent == 6:
            out.append((m.group(1).strip().strip('"\''), []))
            in_excludes = False
            continue
        m = re.match(r'excludes:\s*(.*)$', stripped)
        if m and out:
            if m.group(1).startswith('['):
                out[-1][1].extend(_yaml_list(m.group(1)))
                in_excludes = False
            else:
                in_excludes = True
            continue
        m = re.match(r'-\s+(.+)$', stripped)
        if m and in_excludes and out:
            out[-1][1].append(m.group(1).strip().strip('"\''))
            continue
        in_excludes = False
    return out


def _excluded(rel: str, excludes: list[str]) -> bool:
    for ex in excludes:
        pats = [ex, ex[3:]] if ex.startswith('**/') else [ex]
        for pat in pats:
            if rel == pat or rel.startswith(pat.rstrip('/') + '/') or fnmatch.fnmatch(rel, pat):
                return True
    return False


def swift_files(targets: list[list[str]]) -> list[Path]:
    files: dict[str, Path] = {}
    for yml_rel, target in targets:
        yml = ROOT / yml_rel
        if not yml.exists():
            continue
        base = yml.parent
        for path, excludes in target_sources(yml, target):
            src = Path(os.path.normpath(base / path))
            if src.is_file() and src.suffix == '.swift':
                files[str(src)] = src
            elif src.is_dir():
                for f in sorted(src.rglob('*.swift')):
                    if not _excluded(f.relative_to(src).as_posix(), excludes):
                        files[str(f)] = f
    return sorted(files.values())


def app_swift_files() -> list[Path]:
    """Every Swift file the app and its widget extension compile. TonaWidgets is
    the extension's target in project.yml; until it exists target_sources finds
    no sources for it, so it adds nothing."""
    return swift_files([['Tona/project.yml', 'Tona'], ['Tona/project.yml', 'TonaWidgets']])


def rel_app(path: Path) -> str:
    try:
        return Path(os.path.normpath(path)).relative_to(APP).as_posix()
    except ValueError:
        return Path(path).as_posix()


# ------------------------------------------------------------- scanning

class Scan:
    """Every literal of a set of Swift files, classified."""

    def __init__(self, files: list[Path]):
        self.localized: list[Literal] = []
        self.plain: list[tuple[SwiftFile, Literal]] = []
        for f in files:
            sf = SwiftFile(f.read_text(encoding='utf-8'), rel_app(f))
            for lit in classify(sf):
                if lit.localized:
                    if has_letters(lit.text):
                        self.localized.append(lit)
                elif has_letters(lit.text):
                    self.plain.append((sf, lit))

    def key_refs(self, catalog: dict) -> tuple[dict[str, list[Literal]], list[tuple[str, Literal]]]:
        """(catalog key -> literals using it, [(proposed key, literal)] without an entry)."""
        strings = catalog['strings']
        refs: dict[str, list[Literal]] = {}
        missing: list[tuple[str, Literal]] = []
        for lit in self.localized:
            key = literal_key(lit)
            hits = match_keys(key, strings)
            if hits:
                for k in hits:
                    refs.setdefault(k, []).append(lit)
            else:
                missing.append((key, lit))
        return refs, missing


_PATTERN_CACHE: dict[str, re.Pattern | None] = {}


def match_keys(key: str, strings: dict) -> list[str]:
    if key in strings:
        return [key]
    if key not in _PATTERN_CACHE:
        _PATTERN_CACHE[key] = key_pattern(key)
    pat = _PATTERN_CACHE[key]
    if pat is None:
        return []
    return [k for k in strings if pat.fullmatch(k)]


def required_languages(config: dict) -> list[str]:
    langs = ['en']
    for lang in config.get('languages', []):
        if lang not in langs:
            langs.append(lang)
    return langs


def is_developer(literals: list[Literal], config: dict) -> bool:
    paths = config.get('developer_paths', [])
    return bool(literals) and all(any(lit.path.startswith(p) for p in paths) for lit in literals)


def allowlisted(lit: Literal, config: dict) -> bool:
    entry = config.get('plain_literal_allowlist', {}).get(lit.path)
    if not entry:
        return False
    allowed = entry.get('literals')
    return allowed == '*' or lit.text in allowed


def manual_expectations() -> dict[str, dict[str, str]]:
    """Keys with a data source outside Swift: the mask sound names (masks.json)."""
    out: dict[str, dict[str, str]] = {}
    masks = APP / 'Resources/Soundscapes/Masks/masks.json'
    if masks.exists():
        m = json.loads(masks.read_text(encoding='utf-8'))
        for v in m.get('variants', []):
            out[f'mask.sound.{v["id"]}'] = {'sv': v['label_sv'], 'en': v['label_en']}
    return out


def data_keys(manifest: Path | None = None) -> dict[str, str]:
    """Swedish keys the app looks up from its data, not from a Swift literal:
    the lab sounds' names and group titles (LabMaskSound.localizedName,
    SoundGroup.localizedTitle, 2026-11). Key -> where it comes from."""
    path = manifest or APP / LAB_MANIFEST
    if not path.exists():
        return {}
    lab = json.loads(path.read_text(encoding='utf-8'))
    out: dict[str, str] = {}
    for group in lab.get('groups', []):
        out.setdefault(group['title'], f'lab group {group["id"]}')
    for sound in lab.get('sounds', []):
        out.setdefault(sound['name'], f'lab sound {sound["id"]}')
    return out


def _problem(kind, where, key, message, fix):
    return {'kind': kind, 'where': where, 'key': key, 'message': message, 'fix': fix}


def data_key_problems(catalog: dict, keys: dict[str, str], referenced: set, label: str) -> list[dict]:
    """A data key needs an entry; one no Swift literal uses must be manual, so
    Xcode and prune keep it. Its languages are checked with every entry."""
    out = []
    for key, source in keys.items():
        entry = catalog['strings'].get(key)
        if entry is None:
            out.append(_problem('data-key', label, key, f'no entry for {source}',
                                'merge with manual:true and every language'))
        elif key not in referenced and entry.get('extractionState') != 'manual':
            out.append(_problem('data-key', label, key, f'{source} is only used from data',
                                'merge with manual:true'))
    return out


def catalog_problems(catalog: dict, config: dict, label: str) -> list[dict]:
    langs = required_languages(config)
    out = []
    for key, entry in catalog['strings'].items():
        locs = entry.get('localizations', {})
        if not unicodedata.is_normalized('NFC', key):
            out.append(_problem('not-nfc', label, key, 'key is not NFC', 'normalize the source text'))
        if entry.get('shouldTranslate') is False:
            continue
        need = list(langs)
        if KEY_STYLE_RE.match(key) and 'sv' not in need:
            need.insert(0, 'sv')
        absent = [lang for lang in need if lang not in locs]
        if absent:
            out.append(_problem('missing-language', label, key, f'lacks {",".join(absent)}',
                                f'todo --languages {",".join(absent)} then merge'))
        sv_value = None
        if 'sv' in locs:
            vals = unit_values(locs['sv'])
            sv_value = vals[0] if vals else None
        for lang, unit in locs.items():
            for value in unit_values(unit):
                if not specifiers_match(key, value):
                    out.append(_problem('bad-specifiers', label, key, f'{lang} value {value!r} has other specifiers',
                                        'keep every %@/%lld/%lf of the key'))
                if lang != 'sv' and SWEDISH_CHARS.search(value) and value in (key, sv_value):
                    out.append(_problem('swedish-value', label, key, f'{lang} value is the Swedish text',
                                        f'translate {lang}'))
    return out


def audit(config: dict | None = None, warnings: list | None = None) -> list[dict]:
    """Every localization problem in the repository."""
    config = config or load_config()
    problems: list[dict] = []
    for spec in config['catalogs']:
        path = ROOT / spec['path']
        catalog = load_catalog(path)
        problems += catalog_problems(catalog, config, spec['path'])
        if not spec.get('targets'):
            continue
        scan = Scan(swift_files(spec['targets']))
        refs, missing = scan.key_refs(catalog)
        for key, lit in missing:
            where = f'{lit.path}:{lit.line}'
            if UNKNOWN in key:
                problems.append(_problem('untyped-interpolation', where, key,
                                         'new key with an interpolation of unknown type',
                                         'todo, set each %? from the value type, merge'))
            else:
                problems.append(_problem('missing-key', where, key, f'no entry in {spec["path"]}',
                                         'todo --languages en,... then merge'))
        for lit in scan.localized:
            if not unicodedata.is_normalized('NFC', lit.plain):
                problems.append(_problem('not-nfc', f'{lit.path}:{lit.line}', lit.text, 'literal is not NFC',
                                         'retype the text in NFC'))
        for sf, lit in scan.plain:
            if looks_swedish(lit.text) and not allowlisted(lit, config) and not is_ignored_plain(sf, lit):
                problems.append(_problem('swedish-literal', f'{lit.path}:{lit.line}', lit.text,
                                         'Swedish text outside String(localized:)',
                                         'wrap it in String(localized:) or allowlist it'))
        if spec.get('manual_sources'):
            expected = manual_expectations()
            for key, want in expected.items():
                entry = catalog['strings'].get(key)
                locs = (entry or {}).get('localizations', {})
                got = {lang: (unit_values(locs[lang]) or [None])[0] for lang in ('sv', 'en') if lang in locs}
                if entry is None or entry.get('extractionState') != 'manual' or got != want:
                    problems.append(_problem('manual-source', spec['path'], key,
                                             f'expected manual entry with {want}', 'merge with manual:true'))
            problems += data_key_problems(catalog, data_keys(), set(refs), spec['path'])
        if warnings is not None:
            for key, entry in catalog['strings'].items():
                if key not in refs and entry.get('extractionState') != 'manual':
                    warnings.append(f'unused key {key!r} in {spec["path"]}')
    return problems


# ------------------------------------------------------------- commands

def _catalog_spec(config: dict, path: str | None) -> dict:
    path = path or MAIN_CATALOG
    for spec in config['catalogs']:
        if spec['path'] == path:
            return spec
    raise SystemExit(f'unknown catalog {path}')


def cmd_check(args) -> int:
    config = load_config()
    warnings: list[str] = []
    problems = audit(config, warnings)
    if args.warnings:
        for w in warnings:
            print('warning:', w)
    by_where: dict[str, list[dict]] = {}
    for p in problems:
        by_where.setdefault(p['where'], []).append(p)
    for where in sorted(by_where):
        print(where)
        for p in by_where[where]:
            print(f'  {p["kind"]}: {p["key"]!r}: {p["message"]} (fix: {p["fix"]})')
    if problems:
        print(f'{len(problems)} problems')
        return 1
    return 0


def todo_entries(config: dict, catalog_path: str, langs: list[str]) -> list[dict]:
    spec = _catalog_spec(config, catalog_path)
    catalog = load_catalog(ROOT / spec['path'])
    strings = catalog['strings']
    refs, missing = ({}, [])
    if spec.get('targets'):
        refs, missing = Scan(swift_files(spec['targets'])).key_refs(catalog)
    entries: dict[str, dict] = {}
    for key, lit in missing:
        e = entries.setdefault(key, {'key': key, 'sv': lit.plain if not lit.interps else key, 'en': None,
                                     'need': list(langs), 'developer': False, 'refs': [], 'untyped': UNKNOWN in key,
                                     '_lits': []})
        e['refs'].append(f'{lit.path}:{lit.line}')
        e['_lits'].append(lit)
    for key, entry in strings.items():
        if entry.get('shouldTranslate') is False:
            continue
        locs = entry.get('localizations', {})
        need = [lang for lang in langs if lang not in locs]
        if KEY_STYLE_RE.match(key) and 'sv' not in locs and 'sv' not in need:
            need.insert(0, 'sv')
        if not need:
            continue
        lits = refs.get(key, [])
        en = (unit_values(locs['en']) or [None])[0] if 'en' in locs else None
        sv = (unit_values(locs['sv']) or [None])[0] if 'sv' in locs else key
        entries[key] = {'key': key, 'sv': sv, 'en': en, 'need': need, 'developer': False,
                        'refs': [f'{lit.path}:{lit.line}' for lit in lits], 'untyped': False, '_lits': lits}
    out = []
    for e in entries.values():
        e['developer'] = is_developer(e.pop('_lits'), config)
        out.append(e)
    out.sort(key=lambda e: (e['refs'][0] if e['refs'] else '~', e['key']))
    return out


def cmd_todo(args) -> int:
    config = load_config()
    langs = [lang.strip() for lang in args.languages.split(',') if lang.strip()]
    entries = todo_entries(config, args.catalog, langs)
    if args.limit:
        entries = entries[:args.limit]
    Path(args.out).write_text(json.dumps(entries, ensure_ascii=False, indent=1) + '\n', encoding='utf-8',
                              newline='\n')
    print(f'{len(entries)} entries -> {args.out}')
    return 0


def merge_updates(catalog: dict, updates: dict, known_source=None) -> list[str]:
    """Applies {key: {lang: value, manual?, shouldTranslate?}}; returns errors (nothing applied then)."""
    strings = catalog['strings']
    errors = []
    for key, change in updates.items():
        if UNKNOWN in key:
            errors.append(f'{key!r}: resolve %? first')
            continue
        manual = change.get('manual') is True
        if key not in strings and not manual and not (known_source and known_source(key)):
            errors.append(f'{key!r}: no source literal uses this key (manual:true for data keys)')
            continue
        for lang, value in change.items():
            if lang in ('manual', 'shouldTranslate'):
                continue
            if not isinstance(value, str):
                errors.append(f'{key!r}/{lang}: value must be a string')
            elif not specifiers_match(key, value):
                errors.append(f'{key!r}/{lang}: specifiers differ from the key: {value!r}')
            elif not unicodedata.is_normalized('NFC', value):
                errors.append(f'{key!r}/{lang}: value is not NFC')
    if errors:
        return errors
    for key, change in updates.items():
        entry = strings.setdefault(key, {})
        if change.get('manual') is True:
            entry['extractionState'] = 'manual'
        if change.get('shouldTranslate') is False:
            entry['shouldTranslate'] = False
        locs = entry.setdefault('localizations', {})
        for lang, value in change.items():
            if lang in ('manual', 'shouldTranslate'):
                continue
            locs[lang] = {'stringUnit': {'state': 'translated', 'value': value}}
        if not locs:
            del entry['localizations']
    return []


def _source_index(spec: dict):
    if not spec.get('targets'):
        return lambda key: False
    scan = Scan(swift_files(spec['targets']))
    keys = [literal_key(lit) for lit in scan.localized]
    exact = set(keys)
    patterns = [key_pattern(k) for k in keys if UNKNOWN in k]

    def known(key: str) -> bool:
        return key in exact or any(p.fullmatch(key) for p in patterns if p is not None)
    return known


def cmd_merge(args) -> int:
    config = load_config()
    spec = _catalog_spec(config, args.catalog)
    path = ROOT / spec['path']
    catalog = load_catalog(path)
    updates = json.loads(Path(args.file).read_text(encoding='utf-8'), object_pairs_hook=_no_duplicates)
    errors = merge_updates(catalog, updates, _source_index(spec))
    if errors:
        for e in errors:
            print('error:', e)
        return 1
    write_catalog(path, catalog)
    print(f'merged {len(updates)} keys into {spec["path"]}')
    return 0


def cmd_fill_developer(args) -> int:
    config = load_config()
    spec = _catalog_spec(config, args.catalog)
    path = ROOT / spec['path']
    catalog = load_catalog(path)
    refs, _ = Scan(swift_files(spec['targets'])).key_refs(catalog)
    others = [lang for lang in required_languages(config) if lang != 'en']
    count = 0
    for key, lits in refs.items():
        entry = catalog['strings'][key]
        locs = entry.get('localizations', {})
        if 'en' not in locs or not is_developer(lits, config):
            continue
        for lang in others:
            if lang not in locs:
                locs[lang] = json.loads(json.dumps(locs['en']))
                count += 1
    write_catalog(path, catalog)
    print(f'filled {count} developer localizations')
    return 0


def cmd_prune(args) -> int:
    config = load_config()
    spec = _catalog_spec(config, args.catalog)
    path = ROOT / spec['path']
    catalog = load_catalog(path)
    refs, _ = Scan(swift_files(spec['targets'])).key_refs(catalog)
    removed = [k for k, e in catalog['strings'].items() if k not in refs and e.get('extractionState') != 'manual']
    for k in removed:
        print('removed:', k)
        del catalog['strings'][k]
    write_catalog(path, catalog)
    print(f'{len(removed)} keys removed')
    return 0


def cmd_format(args) -> int:
    config = load_config()
    spec = _catalog_spec(config, args.catalog)
    path = ROOT / spec['path']
    old = path.read_text(encoding='utf-8')
    data = parse_catalog(old)
    write_catalog(path, data)
    if json.loads(path.read_text(encoding='utf-8')) != json.loads(old):
        raise SystemExit('format changed the content')
    print(f'formatted {spec["path"]}')
    return 0


def bundle_localizations() -> dict[str, list[str]]:
    """CFBundleLocalizations from project.yml and Resources/Info.plist."""
    out = {}
    text = (APP / 'project.yml').read_text(encoding='utf-8')
    m = re.search(r'^\s*CFBundleLocalizations:\s*(\[.*\])\s*$', text, re.M)
    out['project.yml'] = _yaml_list(m.group(1)) if m else []
    with open(APP / 'Resources/Info.plist', 'rb') as fh:
        out['Info.plist'] = list(plistlib.load(fh).get('CFBundleLocalizations', []))
    return out


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest='command')
    p = sub.add_parser('check')
    p.add_argument('--warnings', action='store_true', help='also list unused keys')
    p = sub.add_parser('todo')
    p.add_argument('--languages', required=True)
    p.add_argument('--out', required=True)
    p.add_argument('--limit', type=int, default=0)
    p.add_argument('--catalog')
    p = sub.add_parser('merge')
    p.add_argument('file')
    p.add_argument('--catalog')
    for name in ('fill-developer', 'prune', 'format'):
        p = sub.add_parser(name)
        p.add_argument('--catalog')
    args = parser.parse_args(argv)
    if args.command in (None, 'check'):
        if args.command is None:
            args.warnings = False
        return cmd_check(args)
    return {'todo': cmd_todo, 'merge': cmd_merge, 'fill-developer': cmd_fill_developer,
            'prune': cmd_prune, 'format': cmd_format}[args.command](args)


if __name__ == '__main__':
    sys.exit(main())
