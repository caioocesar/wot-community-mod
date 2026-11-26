"""M3.3 Track C: One Power visual identity - in-game captures of the proof-of-concept effects.

    python track_c33.py captures     # saidin/saidar auras, Air Shield with each source, time-lapse
    python track_c33.py colour       # measured colour of the effect pixels vs the specification
Two frozen channelers side by side (Sister = saidar, Forsaken = saidin) on identical cameras.
Run with PYTHONPATH=<repo>/tools. Outputs: private m3_3 (captures), scratch sheets.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import capture33 as k  # noqa: E402
import common33 as c  # noqa: E402

LEFT, RIGHT = (-8390, 7000, -1150), (-8265, 7000, -1150)
CAM = [c.step('fx-front', (-8328, 7230, -1205), -700, 49152),
       c.step('fx-close-left', (-8390, 7110, -1195), -500, 49152),
       c.step('fx-close-right', (-8265, 7110, -1195), -500, 49152),
       c.step('fx-wide', (-8328, 7600, -1180), -900, 49152)]
LAPSE = [c.step(f'lapse{i}', (-8328, 7230, -1205), -700, 49152) for i in range(6)]


def cast(left_fx, right_fx):
    return [k.model('WoTPawns.Sister', LEFT, 49152 - 32768, 0.4, left_fx),
            k.model('WoTPawns.Forsaken', RIGHT, 49152 - 32768, 0.2, right_fx)]


CONDITIONS = {
    'no-fx': ('', ''),
    'auras': ('aura-saidar', 'aura-saidin'),
    'air-shield': ('shield-saidar', 'shield-saidin'),
    'aura+shield': ('both-saidar', 'both-saidin'),
    'swapped-sources': ('aura-saidin', 'aura-saidar'),   # control: colour follows the source, not the model
}


def captures(args):
    path = c.OUT / 'c-vfx.json'
    res = json.loads(path.read_text()) if path.exists() else {}
    for name, (lf, rf) in CONDITIONS.items():
        if args.only and name not in args.only:
            continue
        e = k.run_retry(f'm33-c-{name}', CAM, cast(lf, rf))
        res[name] = e
        k.sheet(e, c.SCRATCH / f'c-{name}.png', cols=2, w=960, h=540)
        if name in ('auras', 'air-shield'):
            lap = k.run_retry(f'm33-c-{name}-lapse', LAPSE, cast(lf, rf), settle=0.1)
            res[name + ' time-lapse'] = lap
            k.sheet(lap, c.SCRATCH / f'c-{name}-lapse.png', cols=3, w=640, h=360)
        if name == 'auras':
            for w, h in ((2560, 1440),):
                hi = k.run_retry(f'm33-c-{name}-{w}', CAM[:1], cast(lf, rf), width=w, height=h)
                res[f'{name} {w}x{h}'] = hi
        print(name, 'ok', flush=True)
    c.save('c-vfx.json', res)


def colour(args):
    """Chromaticity of the pixels the effects add (effect frame minus the no-fx frame)."""
    res = json.loads((c.OUT / 'c-vfx.json').read_text())
    base = np.asarray(Image.open(res['no-fx']['shots']['fx-front']).convert('RGB'), np.float64)
    out = {}
    for name in ('auras', 'air-shield', 'swapped-sources'):
        img = np.asarray(Image.open(res[name]['shots']['fx-front']).convert('RGB'), np.float64)
        add = np.clip(img - base, 0, None)
        h, w = add.shape[:2]
        for side, sl in (('left', slice(0, w // 2)), ('right', slice(w // 2, w))):
            a = add[:, sl].reshape(-1, 3)
            m = a.max(1) > 60          # sprite pixels (the dynamic light alone adds far less)
            if not m.any():
                continue
            s = a[m].sum(0)
            rgb = s / s.max()
            out[f'{name} {side}'] = {'pixels': int(m.sum()), 'added_rgb_normalised': [round(float(v), 3) for v in rgb],
                                     'r_minus_b': round(float(rgb[0] - rgb[2]), 3),
                                     'max_added': round(float(a.max()), 1),
                                     'clipped_share': round(float((img[:, sl].reshape(-1, 3)[m] >= 254).any(1).mean()), 4)}
            print(name, side, out[f'{name} {side}'])
    c.save('c-colour.json', out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['captures', 'colour'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    {'captures': captures, 'colour': colour}[a.cmd](a)


if __name__ == '__main__':
    main()
