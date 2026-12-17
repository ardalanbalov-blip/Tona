"""pitch_fit.json ranks exactly the nature sounds Tona can play, per pitch range.

Run from the repository root, like the other checks:
  python -m unittest discover -s Tona/Scripts -p test_pitch_fit.py -v

Resources/Soundscapes/pitch_fit.json is written by make_pitch_fit.py (numpy,
scipy, ffmpeg). This test only reads it and the bundled catalogues, with the
standard library: the file parses, has a version and the ranges low, mid and
high; every range orders or excludes the same ids, each exactly once; those
ids are exactly the sounds Tona's catalogue has (NatureSound ids:
background.<BackgroundSound rawValue>, mask.<masks.json id>, lab.<lab.json id>),
each with its file in the app; the lab's events, which NatureSoundLibrary never
offers, are the excluded ones; best is the start of order; every number is
finite. Read-only.
"""

from __future__ import annotations

import json
import math
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'Tona'
RESOURCES = APP / 'Resources'
PITCH_FIT = RESOURCES / 'Soundscapes' / 'pitch_fit.json'
RECORDED_MASK_LOOP = APP / 'Core' / 'Audio' / 'RecordedMaskLoop.swift'
RANGES = {'low', 'mid', 'high'}


def _reject_constant(name: str):
    raise ValueError(f'{name} is not a JSON number')


def load_fit() -> dict:
    return json.loads(PITCH_FIT.read_text(encoding='utf-8'), parse_constant=_reject_constant)


def background_files() -> dict[str, Path]:
    """BackgroundSound: 'background.<rawValue>' -> Soundscapes/Background/<file>.m4a, as the Swift code maps it."""
    text = RECORDED_MASK_LOOP.read_text(encoding='utf-8')
    pairs = re.findall(r'case \.(\w+): return "([a-z_]+)"', text)
    return {f'background.{raw}': RESOURCES / 'Soundscapes' / 'Background' / f'{stem}.m4a' for raw, stem in pairs}


def mask_files() -> dict[str, Path]:
    """MaskSoundLibrary: 'mask.<id>' -> Soundscapes/Masks/<file> (masks.json)."""
    manifest = json.loads((RESOURCES / 'Soundscapes' / 'Masks' / 'masks.json').read_text(encoding='utf-8'))
    return {f'mask.{v["id"]}': RESOURCES / 'Soundscapes' / 'Masks' / v['file'] for v in manifest['variants']}


def lab_sounds() -> dict[str, dict]:
    """LabMaskSoundLibrary: 'lab.<id>' -> its lab.json entry; the file is SoundLab/<id>.mp3."""
    manifest = json.loads((RESOURCES / 'Soundscapes' / 'Lab' / 'lab.json').read_text(encoding='utf-8'))
    return {f'lab.{s["id"]}': s for s in manifest['sounds']}


def lab_file(sound: dict) -> Path:
    return RESOURCES / 'SoundLab' / f'{sound["id"]}.mp3'


def numbers(value, path='$'):
    """Every number in a JSON value, with where it is."""
    if isinstance(value, bool):
        return
    if isinstance(value, (int, float)):
        yield path, value
    elif isinstance(value, dict):
        for key, item in value.items():
            yield from numbers(item, f'{path}.{key}')
    elif isinstance(value, list):
        for index, item in enumerate(value):
            yield from numbers(item, f'{path}[{index}]')


class PitchFitFileTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fit = load_fit()
        cls.backgrounds = background_files()
        cls.masks = mask_files()
        cls.lab = lab_sounds()

    def test_version_and_ranges(self):
        self.assertIsInstance(self.fit.get('version'), int)
        self.assertGreaterEqual(self.fit['version'], 1)
        self.assertEqual(set(self.fit.get('ranges', {})), RANGES)
        for name, ranking in self.fit['ranges'].items():
            with self.subTest(range=name):
                self.assertIsInstance(ranking.get('order'), list)
                self.assertTrue(ranking['order'])
                self.assertTrue(all(isinstance(i, str) for i in ranking['order']))
                for entry in ranking.get('excluded', []):
                    self.assertIsInstance(entry.get('id'), str)

    def test_every_range_orders_or_excludes_the_same_ids_once(self):
        sets = {}
        for name, ranking in self.fit['ranges'].items():
            ids = ranking['order'] + [e['id'] for e in ranking.get('excluded', [])]
            with self.subTest(range=name):
                duplicates = sorted({i for i in ids if ids.count(i) > 1})
                self.assertEqual(duplicates, [], 'an id is ranked or excluded twice')
            sets[name] = set(ids)
        first = sets['low']
        for name, ids in sets.items():
            with self.subTest(range=name):
                self.assertEqual(ids, first, 'the ranges cover different ids')

    def test_ids_are_exactly_the_catalogue(self):
        self.assertEqual(len(self.backgrounds), 7, 'BackgroundSound file mapping not found in RecordedMaskLoop.swift')
        expected = set(self.backgrounds)
        expected |= {i for i, path in self.masks.items() if path.is_file()}
        expected |= {i for i, sound in self.lab.items() if lab_file(sound).is_file()}
        for name, ranking in self.fit['ranges'].items():
            ids = set(ranking['order']) | {e['id'] for e in ranking.get('excluded', [])}
            with self.subTest(range=name):
                self.assertEqual(sorted(ids - expected), [], 'ids Tona has no sound for')
                self.assertEqual(sorted(expected - ids), [], 'sounds the ranking leaves out')

    def test_every_id_has_a_playable_file(self):
        ids = set(self.fit['ranges']['low']['order']) | {e['id'] for e in self.fit['ranges']['low'].get('excluded', [])}
        for sound_id in sorted(ids):
            with self.subTest(id=sound_id):
                if sound_id.startswith('background.'):
                    path = self.backgrounds.get(sound_id)
                elif sound_id.startswith('mask.'):
                    path = self.masks.get(sound_id)
                elif sound_id.startswith('lab.'):
                    sound = self.lab.get(sound_id)
                    path = lab_file(sound) if sound else None
                    if sound and sound['kind'] == 'texture':
                        # loadLab needs the texture's loop window.
                        self.assertIsInstance(sound.get('loopStart'), int)
                        self.assertIsInstance(sound.get('loopEnd'), int)
                        self.assertGreater(sound['loopEnd'], sound['loopStart'])
                else:
                    path = None
                self.assertIsNotNone(path, 'unknown id prefix or id')
                self.assertTrue(path.is_file(), f'missing {path}')
                self.assertGreater(path.stat().st_size, 0)

    def test_only_lab_events_are_excluded_and_none_is_ranked(self):
        events = {i for i, s in self.lab.items() if s['kind'] == 'event' and lab_file(s).is_file()}
        for name, ranking in self.fit['ranges'].items():
            with self.subTest(range=name):
                self.assertEqual({e['id'] for e in ranking.get('excluded', [])}, events)
                self.assertFalse(events & set(ranking['order']))

    def test_best_is_the_start_of_order(self):
        for name, ranking in self.fit['ranges'].items():
            with self.subTest(range=name):
                best = ranking.get('best', [])
                self.assertTrue(best)
                self.assertEqual(best, ranking['order'][:len(best)])

    def test_every_number_is_finite(self):
        found = list(numbers(self.fit))
        self.assertTrue(found)
        for path, value in found:
            with self.subTest(path=path):
                self.assertTrue(math.isfinite(value))

    def test_measurements_agree_with_the_order(self):
        sounds = self.fit.get('sounds')
        if sounds is None:
            self.skipTest('no measurements in the file')
        for name, ranking in self.fit['ranges'].items():
            with self.subTest(range=name):
                keys = [(-sounds[i][name]['p10'], -sounds[i][name]['share'], i) for i in ranking['order']]
                self.assertEqual(keys, sorted(keys))


if __name__ == '__main__':
    unittest.main()
