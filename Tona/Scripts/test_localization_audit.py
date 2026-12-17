# Kopierad från Misoki: Misoki/Scripts/test_localization_audit.py @ 2c4107c7
"""Tests for localization_audit.py, and the gate that every text exists in every language.

Run from the repository root:
  python -m unittest discover -s Tona/Scripts -p test_localization_audit.py -v
"""

import json
import plistlib
import re
import tempfile
import unittest
from pathlib import Path

import localization_audit as la


def scan(src: str) -> la.SwiftFile:
    sf = la.SwiftFile(src, 'Test.swift')
    la.classify(sf)
    return sf


def keys(src: str) -> list[str]:
    return [la.literal_key(lit) for lit in scan(src).literals if lit.localized and la.has_letters(lit.text)]


def swedish(src: str) -> list[str]:
    sf = scan(src)
    return [lit.text for lit in sf.literals
            if not lit.localized and la.has_letters(lit.text) and la.looks_swedish(lit.text)
            and not la.is_ignored_plain(sf, lit)]


def catalog(strings: dict) -> dict:
    return {'sourceLanguage': 'sv', 'version': '1.0', 'strings': strings}


def unit(value: str) -> dict:
    return {'stringUnit': {'state': 'translated', 'value': value}}


class ParserTests(unittest.TestCase):
    def test_interpolation_infers_specifiers(self):
        src = 'Text(String(localized: "Senast: \\(Int(a)) dB · \\(b.formatted())"))'
        self.assertEqual(keys(src), ['Senast: %lld dB · %@'])

    def test_percent_doubled_only_with_interpolation(self):
        self.assertEqual(keys('String(localized: "Krav: \\(x) %")'), ['Krav: %? %%'])
        self.assertEqual(keys('Text("Nivå 100 %")'), ['Nivå 100 %'])
        # No letters, nothing to translate.
        self.assertEqual(keys('Text("100 %")'), [])

    def test_view_initialisers_and_modifiers(self):
        src = '''
        Label("Etikett", systemImage: "star")
        Section("Avsnitt") { }
        Picker("Välj", selection: $x) { }
        LabeledContent("Rad", value: v)
        view.navigationTitle("Titel")
        '''
        self.assertEqual(keys(src), ['Etikett', 'Avsnitt', 'Välj', 'Rad', 'Titel'])

    def test_ternary_branches(self):
        self.assertEqual(keys('Button(flag ? "A" : "B") { }'), ['A', 'B'])

    def test_localized_inside_text_interpolation(self):
        src = 'Text("VP: \\(on ? String(localized: "på") : String(localized: "av"))")'
        self.assertEqual(sorted(keys(src)), sorted(['på', 'av', 'VP: %@']))

    def test_verbatim_and_concatenation_are_not_localized(self):
        self.assertEqual(keys('Text(verbatim: "x")'), [])
        self.assertEqual(keys('Text("a" + b)'), [])

    def test_comments_and_multiline_literals(self):
        src = '// Text("x")\n/* Text("y") /* nested */ Text("z") */\nlet t = Text("""\n    Hej\n      där\n    """)\n'
        self.assertEqual(keys(src), ['Hej\n  där'])

    def test_accessibility_action_and_local_helper(self):
        src = '''
        view.accessibilityAction(named: "Öppna") { open() }
        func row(_ l: LocalizedStringKey) -> some View { Text(l) }
        var body: some View { row("Rad ett") }
        '''
        self.assertEqual(keys(src), ['Öppna', 'Rad ett'])

    def test_swedish_plain_literal_flagged_log_ignored(self):
        src = 'let s = "Hej och välkommen"\nlogger.info("och så vidare")\nprint("för att")\n'
        self.assertEqual(swedish(src), ['Hej och välkommen'])

    def test_default_value_is_not_a_plain_literal(self):
        src = 'String(localized: "reaction.remove", defaultValue: "Ta bort")'
        self.assertEqual(keys(src), ['reaction.remove'])
        self.assertEqual(swedish(src), [])


class CatalogTests(unittest.TestCase):
    config = {'languages': ['en']}

    def kinds(self, strings: dict) -> list[str]:
        return [p['kind'] for p in la.catalog_problems(catalog(strings), self.config, 'test')]

    def test_missing_english(self):
        self.assertIn('missing-language', self.kinds({'Hej': {'localizations': {'sv': unit('Hej')}}}))

    def test_wrong_specifier(self):
        strings = {'%lld ljud': {'localizations': {'en': unit('%@ sounds')}}}
        self.assertIn('bad-specifiers', self.kinds(strings))

    def test_positional_reordering_accepted(self):
        strings = {'%@ har %lld ljud': {'localizations': {'en': unit('%2$lld sounds for %1$@')}}}
        self.assertEqual(self.kinds(strings), [])

    def test_swedish_value_flagged(self):
        strings = {'Hämta': {'localizations': {'en': unit('Hämta')}}}
        self.assertIn('swedish-value', self.kinds(strings))

    def test_duplicate_json_key_rejected(self):
        text = '{"sourceLanguage": "sv", "version": "1.0", "strings": {"a": {}, "a": {}}}'
        with self.assertRaises(ValueError):
            la.parse_catalog(text)

    def test_canonical_write_round_trip(self):
        data = catalog({'b': {'localizations': {'en': unit('B')}}, 'a': {'shouldTranslate': False}})
        once = la.dump_catalog(data)
        self.assertEqual(la.dump_catalog(la.parse_catalog(once)), once)
        self.assertIn('"sourceLanguage" : "sv"', once)

    def test_merge_refuses_unknown_key_without_manual(self):
        data = catalog({})
        self.assertTrue(la.merge_updates(data, {'Ny': {'en': 'New'}}, lambda key: False))
        self.assertEqual(data['strings'], {})
        self.assertEqual(la.merge_updates(data, {'x.y': {'sv': 'Ny', 'en': 'New', 'manual': True}}, lambda key: False), [])
        self.assertEqual(data['strings']['x.y']['extractionState'], 'manual')

    def test_merge_checks_specifiers(self):
        data = catalog({'%lld ljud': {'localizations': {}}})
        self.assertTrue(la.merge_updates(data, {'%lld ljud': {'en': '%@ sounds'}}))

    def test_data_keys_need_an_entry_and_stay_manual(self):
        data = catalog({
            'Regn': {'localizations': {'en': unit('Rain')}},
            'Gong': {'extractionState': 'manual', 'localizations': {'en': unit('Gong')}},
            'Kalimba': {'localizations': {'en': unit('Kalimba')}},
        })
        keys = {'Regn': 'lab group regn', 'Gong': 'lab sound 735855', 'Kalimba': 'lab sound 263885',
                'Speldosa': 'lab sound 195355'}
        problems = la.data_key_problems(data, keys, {'Regn'}, 'test')
        # A key a literal uses needs no manual state; a data-only key must be manual; a missing key fails.
        self.assertEqual(sorted(p['key'] for p in problems), ['Kalimba', 'Speldosa'])
        self.assertTrue(all(p['kind'] == 'data-key' for p in problems))
        self.assertEqual(la.data_key_problems(data, {}, set(), 'test'), [])

    def test_data_keys_read_the_lab_manifest(self):
        lab = {'groups': [{'id': 'regn', 'title': 'Regn'}, {'id': 'klang', 'title': 'Klang och toner'}],
               'sounds': [{'id': '501243', 'name': 'Stilla regn'}, {'id': '735855', 'name': 'Gong'}]}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'lab.json'
            path.write_text(json.dumps(lab, ensure_ascii=False), encoding='utf-8')
            self.assertEqual(la.data_keys(path), {'Regn': 'lab group regn', 'Klang och toner': 'lab group klang',
                                                  'Stilla regn': 'lab sound 501243', 'Gong': 'lab sound 735855'})
            self.assertEqual(la.data_keys(Path(folder) / 'missing.json'), {})


class RepositoryTests(unittest.TestCase):
    """The gate: fails when a text lacks English or one of the configured languages."""

    @classmethod
    def setUpClass(cls):
        cls.config = la.load_config()
        cls.languages = la.required_languages(cls.config)

    def test_app_sources_are_found(self):
        # A wrong path or target name in project.yml would make every gate pass with zero files.
        self.assertTrue(la.app_swift_files(), 'no Swift files found through Tona/project.yml')
        for spec in self.config['catalogs']:
            if spec.get('targets'):
                self.assertTrue(la.swift_files(spec['targets']), f'no Swift files for {spec["path"]}')

    def test_every_localized_literal_has_every_language(self):
        problems = la.audit(self.config)
        message = '\n'.join(f'{p["where"]}: {p["kind"]}: {p["key"]!r} ({p["fix"]})' for p in problems[:80])
        self.assertEqual(problems, [], f'{len(problems)} problems; run localization_audit.py check\n{message}')

    def test_infoplist_catalog_complete(self):
        strings = la.load_catalog(la.APP / 'Resources/InfoPlist.xcstrings')['strings']
        for key, entry in strings.items():
            for lang in ['sv'] + self.languages:
                self.assertIn(lang, entry.get('localizations', {}), f'{key} lacks {lang}')
        project = (la.APP / 'project.yml').read_text(encoding='utf-8')
        for key in re.findall(r'^\s+(NS\w+UsageDescription):', project, re.M):
            self.assertIn(key, strings, f'{key} has no InfoPlist.xcstrings entry')
        # The Swedish source text is the one Info.plist carries.
        with open(la.APP / 'Resources/Info.plist', 'rb') as fh:
            plist = plistlib.load(fh)
        for key, entry in strings.items():
            sv = entry['localizations']['sv']['stringUnit']['value']
            self.assertEqual(sv, plist.get(key), f'{key}: sv differs from Info.plist')

    def test_bundle_localizations_declared(self):
        for source, declared in la.bundle_localizations().items():
            for lang in ['sv'] + self.languages:
                self.assertIn(lang, declared, f'{source} CFBundleLocalizations lacks {lang}')

    def test_lab_names_and_groups_have_every_language(self):
        """Every lab sound's name and group title (shown from data) is translated."""
        strings = la.load_catalog(la.APP / 'Resources/Localizable.xcstrings')['strings']
        lab = json.loads((la.APP / la.LAB_MANIFEST).read_text(encoding='utf-8'))
        keys = la.data_keys()
        # Every name and title is distinct, so none shares another's translation.
        self.assertTrue(lab['groups'] and lab['sounds'])
        self.assertEqual(len(keys), len(lab['groups']) + len(lab['sounds']))
        for key in keys:
            entry = strings.get(key)
            self.assertIsNotNone(entry, f'{key} missing')
            for lang in self.languages:
                self.assertIn(lang, entry.get('localizations', {}), f'{key} lacks {lang}')

    def test_app_store_texts(self):
        if not (la.APP / 'AppStore').is_dir():
            self.skipTest('Tona/AppStore does not exist yet: the store texts are written in M4')
        for locale in ['en-US', 'sv', 'de-DE', 'nl-NL', 'es-ES', 'fr-FR']:
            folder = la.APP / 'AppStore' / locale
            description = (folder / 'description.txt').read_text(encoding='utf-8').strip()
            promotional = (folder / 'promotional_text.txt').read_text(encoding='utf-8').strip()
            support = (folder / 'support.txt').read_text(encoding='utf-8').strip()
            self.assertTrue(description and promotional and support, locale)
            self.assertLessEqual(len(description), 4000, locale)
            self.assertLessEqual(len(promotional), 170, locale)

    def test_config_is_valid(self):
        self.assertEqual(self.config['languages'][0], 'en')
        json.dumps(self.config)


if __name__ == '__main__':
    unittest.main()
