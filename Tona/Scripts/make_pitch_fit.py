#!/usr/bin/env python3
"""Ranks Tona's nature sounds for each pitch range and writes
Tona/Resources/Soundscapes/pitch_fit.json.

Run from the repository root (offline; never shipped in the app):
  python Tona/Scripts/make_pitch_fit.py            writes the file
  python Tona/Scripts/make_pitch_fit.py --check    exits 1 if the file differs

Needs numpy, scipy and ffmpeg/ffprobe on PATH. Deterministic: the same
inputs give the same file (sorted keys, two-space indent, rounded numbers).

The ranking says how much steady energy each sound has in the band of the
listener's pitch range (PitchRange: low < 2 kHz, mid < 6 kHz, high from
6 kHz), at the level Tona actually plays it. So the script simulates Tona's
default playback exactly as the Swift code does it (NatureSound.load and
NatureSound.gain, RecordedMaskLoop.load / loadSeamless / loadLab), with
headphones, not the darker Somna variant, and the same nature level for every
sound (it cancels out of the ranking, so 0 dB is used):

- background.<BackgroundSound rawValue>: RecordedMaskLoop.load(url:,
  outputRate: 48000, softCutoff: 5000, maxDuration: 30, shuffle: true).
  A random excerpt of at most 30 s is converted to 48 kHz (mono stays mono
  and plays in both ears), softened (rumble 100 Hz, two one-pole low-passes at
  5 kHz), then scaled by min(10^(-32/20) / rms, 0.10 / peak), the peak
  including the loop's one-second crossfade. NatureSound.gain is
  10^(levelDB/20): it does not divide by loop.rms, so the peak bound stays in
  the played level. A file longer than 30 s is analysed as five evenly spaced
  30 s excerpts (each softened from rest and scaled on its own) whose frames
  are pooled.
- mask.<masks.json id>: RecordedMaskLoop.loadSeamless: the whole 48 kHz file
  as it is; NatureSound.gain is 10^((-32 + levelDB)/20) / rms.
- lab.<lab.json id> (textures): RecordedMaskLoop.loadLab(room: false): the
  exact loop window; rms = 10^((-26 - clamp(gainDBHeadphones, +-30))/20), and
  NatureSound.gain is 10^((-32 + levelDB)/20) / rms. The lab's events are
  never offered (NatureSoundLibrary drops them) and go to "excluded".

Measure: 100 ms Hann frames (hop 50 ms) of each channel; the power per bin is
scaled so that the sum over all bins is the frame's mean square (dBFS RMS,
Tona's own convention); the two channels' powers are averaged. Per band:
p10 = the 10th percentile of the frame levels (dB) and share = the band's
part of all power from 20 Hz. Each range orders the sounds by p10 (highest
first), then share, then id, using the rounded values written to the file.
best = the first three. Re-run whenever playback gain or filters change.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.signal import lfilter

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'Tona'
RESOURCES = APP / 'Resources'
OUT_PATH = RESOURCES / 'Soundscapes' / 'pitch_fit.json'
RECORDED_MASK_LOOP = APP / 'Core' / 'Audio' / 'RecordedMaskLoop.swift'
BACKGROUND_DIR = 'Soundscapes/Background'
MASKS_DIR = 'Soundscapes/Masks'
LAB_MANIFEST = 'Soundscapes/Lab/lab.json'
LAB_FILES_DIR = 'SoundLab'

RATE = 48_000
FRAME = 4_800
HOP = 2_400
PERCENTILE = 10
BANDS = {'low': (250, 2_000), 'mid': (2_000, 6_000), 'high': (6_000, 12_000)}
TOTAL_FROM_HZ = 20
BEST_COUNT = 3

# Tona's playback constants (Swift names in the comments).
PREPARED_DBFS = -32.0          # NatureSound.preparedLevelDBFS, and RecordedMaskLoop.load with a softCutoff
BACKGROUND_PEAK = 0.10         # RecordedMaskLoop.load's peak bound with a softCutoff
SOFT_CUTOFF_HZ = 5_000.0       # NatureSound.load, not darker (Somna's darker variant is 2 500 Hz)
RUMBLE_HZ = 100.0              # RecordedMaskLoop.soften
MAX_SECONDS = 30               # NatureSound.load maxDuration
CROSSFADE_FRAMES = RATE        # RecordedMaskLoop(fadeFrames: Int(outputRate)): one second
BACKGROUND_EXCERPTS = 5
LAB_TARGET_DB = -26.0          # LabMaskSoundLibrary.targetDB
LAB_GAIN_LIMIT = 30.0          # LabMaskSound.levelRMS clamp
NATURE_LEVEL_DB = 0.0          # the listener's level: the same for every sound

EVENT_REASON = 'one-shot gesture, not continuous: NatureSoundLibrary does not offer lab events'
DB_DIGITS = 2
SHARE_DIGITS = 4


def background_files() -> list[tuple[str, str]]:
    """(rawValue, file stem) in BackgroundSound's order, read from the Swift source."""
    text = RECORDED_MASK_LOOP.read_text(encoding='utf-8')
    pairs = re.findall(r'case \.(\w+): return "([a-z_]+)"', text)
    if not pairs:
        sys.exit(f'no BackgroundSound file mapping found in {RECORDED_MASK_LOOP}')
    return pairs


def catalogue() -> tuple[list[dict], list[dict]]:
    """(sounds to rank, lab events to exclude), each with id, kind and file."""
    ranked: list[dict] = []
    for raw, stem in background_files():
        rel = f'{BACKGROUND_DIR}/{stem}.m4a'
        if not (RESOURCES / rel).is_file():
            sys.exit(f'missing background file {rel}')
        ranked.append({'id': f'background.{raw}', 'kind': 'background', 'file': rel})
    masks = json.loads((RESOURCES / MASKS_DIR / 'masks.json').read_text(encoding='utf-8'))
    for variant in masks['variants']:
        rel = f'{MASKS_DIR}/{variant["file"]}'
        # MaskSoundLibrary offers only loops whose file is in the app.
        if (RESOURCES / rel).is_file():
            ranked.append({'id': f'mask.{variant["id"]}', 'kind': 'mask', 'file': rel})
    lab = json.loads((RESOURCES / LAB_MANIFEST).read_text(encoding='utf-8'))
    excluded: list[dict] = []
    for sound in lab['sounds']:
        rel = f'{LAB_FILES_DIR}/{sound["id"]}.mp3'
        if not (RESOURCES / rel).is_file():
            continue  # LabMaskSoundLibrary.available leaves it out
        entry = {'id': f'lab.{sound["id"]}', 'kind': 'lab', 'file': rel, 'lab': sound}
        (excluded if sound['kind'] == 'event' else ranked).append(entry)
    return ranked, excluded


def decode(rel: str) -> np.ndarray:
    """The file at 48 kHz as float64, shape (2, n); mono is copied to both ears at full level."""
    path = RESOURCES / rel
    probe = subprocess.run(
        ['ffprobe', '-v', 'error', '-select_streams', 'a:0', '-show_entries', 'stream=channels',
         '-of', 'csv=p=0', str(path)], check=True, capture_output=True, text=True)
    channels = int(probe.stdout.strip().splitlines()[0])
    if channels not in (1, 2):
        sys.exit(f'{rel}: {channels} channels; Tona plays only mono and stereo')
    out = subprocess.run(
        ['ffmpeg', '-nostdin', '-v', 'error', '-i', str(path), '-map', '0:a:0', '-ar', str(RATE),
         '-f', 'f32le', '-acodec', 'pcm_f32le', '-'], check=True, capture_output=True)
    samples = np.frombuffer(out.stdout, dtype='<f4').astype(np.float64)
    samples = samples[: len(samples) - len(samples) % channels].reshape(-1, channels).T
    if channels == 1:
        samples = np.vstack([samples[0], samples[0]])
    if not np.all(np.isfinite(samples)) or samples.shape[1] < FRAME:
        sys.exit(f'{rel}: unusable decode')
    return samples


def rms(x: np.ndarray) -> float:
    """RecordedMaskLoop's RMS: over both channels together."""
    return float(math.sqrt(np.sum(x * x) / x.size))


def soften(x: np.ndarray) -> np.ndarray:
    """RecordedMaskLoop.soften at 48 kHz, cutoff 5 kHz, each channel from rest."""
    high = 1 - math.exp(-2 * math.pi * RUMBLE_HZ / RATE)
    low = 1 - math.exp(-2 * math.pi * min(SOFT_CUTOFF_HZ, RATE * 0.4) / RATE)
    bass = lfilter([high], [1, high - 1], x, axis=1)
    stage1 = lfilter([low], [1, low - 1], x - bass, axis=1)
    return lfilter([low], [1, low - 1], stage1, axis=1)


def crossfade_peak(x: np.ndarray, fade_frames: int) -> float:
    """RecordedMaskLoop.crossfadePeak: the loop seam's equal-power overlap."""
    count = max(1, min(fade_frames, x.shape[1] // 4))
    start = x.shape[1] - count
    angle = np.arange(count) / max(1, count - 1) * math.pi / 2
    mixed = x[:, start:] * np.cos(angle) + x[:, :count] * np.sin(angle)
    return float(np.max(np.abs(mixed)))


def background_excerpts(x: np.ndarray) -> list[np.ndarray]:
    """Each excerpt Tona may decode, softened and scaled as RecordedMaskLoop.load does."""
    length = MAX_SECONDS * RATE
    n = x.shape[1]
    starts = [0] if n <= length else [int(round(s)) for s in np.linspace(0, n - length, BACKGROUND_EXCERPTS)]
    played = []
    for start in starts:
        y = soften(x[:, start:start + length])
        level = rms(y)
        if level <= 1e-6:
            sys.exit('a background excerpt is silent')
        peak = max(float(np.max(np.abs(y))), crossfade_peak(y, CROSSFADE_FRAMES))
        gain = min(10 ** (PREPARED_DBFS / 20) / level, BACKGROUND_PEAK / max(peak, 1e-6))
        played.append(y * gain * 10 ** (NATURE_LEVEL_DB / 20))
    return played


def played_signal(sound: dict) -> list[np.ndarray]:
    """The samples Tona plays for this sound at the nature level, as one or more excerpts."""
    x = decode(sound['file'])
    if sound['kind'] == 'background':
        return background_excerpts(x)
    if sound['kind'] == 'mask':
        level = rms(x)
        if level <= 1e-6:
            sys.exit(f'{sound["file"]}: silent')
        return [x * 10 ** ((PREPARED_DBFS + NATURE_LEVEL_DB) / 20) / level]
    lab = sound['lab']
    if x.shape[1] != lab['samples']:
        sys.exit(f'{sound["file"]}: decoded {x.shape[1]} samples, lab.json says {lab["samples"]}')
    window = x[:, lab['loopStart']:lab['loopEnd']]
    gain_db = min(LAB_GAIN_LIMIT, max(-LAB_GAIN_LIMIT, lab['gainDBHeadphones']))
    loop_rms_db = LAB_TARGET_DB - gain_db
    return [window * 10 ** ((PREPARED_DBFS + NATURE_LEVEL_DB - loop_rms_db) / 20)]


def frame_powers(x: np.ndarray) -> np.ndarray:
    """Power per rfft bin per frame, (frames, bins), channels averaged; sums to the frame's mean square."""
    n = np.arange(FRAME)
    window = 0.5 - 0.5 * np.cos(2 * math.pi * n / FRAME)  # periodic Hann
    scale = np.full(FRAME // 2 + 1, 2.0)
    scale[0] = scale[-1] = 1.0
    scale /= FRAME * np.sum(window * window)
    powers = []
    for channel in x:
        frames = np.lib.stride_tricks.sliding_window_view(channel, FRAME)[::HOP]
        spectrum = np.fft.rfft(frames * window, axis=1)
        powers.append((spectrum.real ** 2 + spectrum.imag ** 2) * scale)
    return (powers[0] + powers[1]) / 2


def measure(excerpts: list[np.ndarray]) -> dict:
    power = np.concatenate([frame_powers(x) for x in excerpts], axis=0)
    freqs = np.arange(power.shape[1]) * RATE / FRAME
    total = power[:, freqs >= TOTAL_FROM_HZ].sum(axis=1)
    whole = np.concatenate([x.ravel() for x in excerpts])
    result = {'levelDB': round(10 * math.log10(float(np.mean(whole * whole)) + 1e-20), DB_DIGITS)}
    for name, (lo, hi) in BANDS.items():
        band = power[:, (freqs >= lo) & (freqs < hi)].sum(axis=1)
        levels = 10 * np.log10(band + 1e-20)
        result[name] = {
            'p10': round(float(np.percentile(levels, PERCENTILE)), DB_DIGITS),
            'share': round(float(band.sum() / max(total.sum(), 1e-30)), SHARE_DIGITS),
        }
    if len(excerpts) > 1:
        result['excerpts'] = len(excerpts)
    return result


def build() -> dict:
    ranked, excluded = catalogue()
    sounds: dict[str, dict] = {}
    for sound in ranked:
        print(f'measuring {sound["id"]}', file=sys.stderr)
        sounds[sound['id']] = {'kind': sound['kind'], 'file': sound['file'], **measure(played_signal(sound))}
    for value in sounds.values():
        for number in [value['levelDB']] + [value[b][k] for b in BANDS for k in ('p10', 'share')]:
            if not math.isfinite(number):
                sys.exit('a measured value is not finite')
    exclusions = [{'id': e['id'], 'reason': EVENT_REASON} for e in sorted(excluded, key=lambda e: e['id'])]
    ranges = {}
    for name in BANDS:
        order = sorted(sounds, key=lambda i: (-sounds[i][name]['p10'], -sounds[i][name]['share'], i))
        ranges[name] = {'best': order[:BEST_COUNT], 'order': order, 'excluded': exclusions}
    return {
        'version': 1,
        'source': 'Tona/Scripts/make_pitch_fit.py',
        'method': 'stft-p10',
        'about': ('Tona\'s nature sounds ranked per pitch range (PitchRange low/mid/high) by the steady level '
                  'they keep in that band at the level Tona plays them. Read by PitchFit.swift (version, '
                  'ranges: best, order, excluded ids); the rest documents the measurement.'),
        'analysis': {
            'sampleRate': RATE,
            'frame': FRAME,
            'hop': HOP,
            'window': 'hann (periodic), power scaled so the bins sum to the mean square; channels averaged',
            'percentile': PERCENTILE,
            'bands': {name: list(edges) for name, edges in BANDS.items()},
            'shareFromHz': TOTAL_FROM_HZ,
            'playback': {
                'output': 'headphones (lab: gainDBHeadphones, room false)',
                'darker': False,
                'natureLevelDB': NATURE_LEVEL_DB,
                'note': 'the nature level is the same for every sound, so it does not change the ranking',
            },
            'level': {
                'background': ('RecordedMaskLoop.load: <= 30 s excerpt at 48 kHz, soften(rumble 100 Hz, cutoff '
                               '5000 Hz), gain min(10^(-32/20)/rms, 0.10/peak incl. the 1 s crossfade peak); '
                               'NatureSound.gain 10^(levelDB/20)'),
                'mask': 'RecordedMaskLoop.loadSeamless: whole file; NatureSound.gain 10^((-32+levelDB)/20)/rms',
                'lab': ('RecordedMaskLoop.loadLab(room: false): loop window; rms 10^((-26-gainDBHeadphones)/20); '
                        'NatureSound.gain 10^((-32+levelDB)/20)/rms'),
            },
            'excerpts': (f'a background longer than {MAX_SECONDS} s: {BACKGROUND_EXCERPTS} evenly spaced '
                         f'{MAX_SECONDS} s excerpts, each softened and scaled on its own, frames pooled'),
            'decode': 'ffmpeg to 48 kHz float, native channels; mono copied to both ears',
            'rank': ('per range: p10 descending, then share descending, then id (rounded values); '
                     f'best = the first {BEST_COUNT}; lab events excluded'),
            'notSimulated': ('Somna\'s darker decode (cutoff 2500 Hz), the phone speaker (lab gainDB), '
                             'the loop seam crossfade and shuffle (except in the peak bound)'),
        },
        'sounds': sounds,
        'ranges': ranges,
    }


def render(data: dict) -> str:
    return json.dumps(data, indent=2, sort_keys=True, ensure_ascii=False, allow_nan=False) + '\n'


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=' '.join(__doc__.split('\n\n')[0].split()))
    parser.add_argument('--check', action='store_true', help='exit 1 if pitch_fit.json is not what this run gives')
    args = parser.parse_args(argv)
    for tool in ('ffmpeg', 'ffprobe'):
        if shutil.which(tool) is None:
            sys.exit(f'{tool} is not on PATH')
    text = render(build())
    if args.check:
        current = OUT_PATH.read_text(encoding='utf-8') if OUT_PATH.is_file() else ''
        if current.replace('\r\n', '\n') != text:
            print(f'{OUT_PATH.relative_to(ROOT).as_posix()} is out of date: run make_pitch_fit.py', file=sys.stderr)
            return 1
        return 0
    with open(OUT_PATH, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write(text)
    print(f'wrote {OUT_PATH.relative_to(ROOT).as_posix()}', file=sys.stderr)
    return 0


if __name__ == '__main__':
    sys.exit(main())
