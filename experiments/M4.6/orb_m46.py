"""M4.6 Track B: Light Orb before/after (CoopTest=m46orb: fixed pose in the carved passage, no enemies).

    python orb_m46.py run [--only saidin]   # one listen session per Source (owner's co-op profile)
    python orb_m46.py analyse               # light on the same surfaces + comparison sheets
                                            # -> private/m4_6/orb/orb.json, sheets in private/m4_6/orb/
    python orb_m46.py run-spellview         # the same sessions with the spell lights alone on the surfaces
    python orb_m46.py analyse-spellview     # -> private/m4_6/orb/orb-spellview.json

Same eye, same view, same renderer settings in every shot of a session, so the same pixels are the same
surfaces: the light the orb adds is measured as the luma gain over the no-orb shot on the stone (the orb's
own sprite, the HUD frame and the HUD panels are masked out). Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
EV = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4_6/orb')
TAGS = ['none', 'm45-form1', 'm45-form2', 'm45-fp', 'm45-tp', 'm45-end1', 'm45-end2',
        'm46-form1', 'm46-form2', 'm46-fp', 'm46-tp', 'm46-end1', 'm46-end2', 'after']
SOURCES = {'saidin': 'WOTPawns.Forsaken', 'saidar': 'WOTPawns.AesSedai'}


def run(only, spellview=False):
    import os
    env = dict(os.environ, PYTHONPATH=str(HERE.parents[1] / 'tools'))
    tag = 'orb'
    if spellview:
        env['WOT_NM_DEBUG'] = '7'      # WoTD3D11Drv: surfaces show the spell lights only (x0.5), process-wide
        tag = 'orbsv'
    for src, cls in SOURCES.items():
        if only and src not in only:
            continue
        cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm46-{tag}-{src}', '--mode', 'listen', '--clients', '0',
               '--game', 'WoTCoop.CoopGame', '--server-packages', 'WoTCoop', '--host-class', cls,
               '--extra', f'?CoopTest=m46orb?TestPlayers=1?Source={src}?Waves=1?FirstWave=300',
               '--exit-after', '46', '--timeout', '120', '--coop-profile']
        subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True, env=env)
        print(src, 'done', flush=True)


def luma(img):
    a = np.asarray(img.convert('RGB'), dtype=np.float64)
    return 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]


def surface_mask(shots):
    """Stone only: no HUD (top band, bottom panel, side frame), no orb sprite or its halo in any shot."""
    h, w = luma(shots['none']).shape
    m = np.ones((h, w), bool)
    m[: int(0.12 * h)] = False
    m[int(0.78 * h):] = False
    m[:, : int(0.03 * w)] = False
    m[:, int(0.97 * w):] = False
    m[int(0.16 * h): int(0.27 * h), : int(0.10 * w)] = False      # party panel
    for k in ('m45-fp', 'm46-fp'):
        hot = luma(shots[k]) > 200
        ys, xs = np.nonzero(hot & m)
        if len(xs):
            cy, cx = np.median(ys), np.median(xs)
            yy, xx = np.mgrid[0:h, 0:w]
            m &= (yy - cy) ** 2 + (xx - cx) ** 2 > (0.30 * h) ** 2    # the M4.5 halo and arcs reach ~250 px at 1080p
    return m


def analyse():
    OUT.mkdir(parents=True, exist_ok=True)
    res = {}
    for src in SOURCES:
        runs = sorted(EV.glob(f'*-m46-orb-{src}'))
        if not runs:
            continue
        d = runs[-1]
        files = sorted(d.glob('*.png'))
        if len(files) != len(TAGS):
            print(src, 'unexpected shot count', len(files))
            continue
        shots = {t: Image.open(f) for t, f in zip(TAGS, files)}
        m = surface_mask(shots)
        base = luma(shots['none'])
        h, w = base.shape
        bands = {'all': m, 'floor': m & (np.arange(h)[:, None] > 0.52 * h),
                 'walls': m & (np.arange(h)[:, None] <= 0.52 * h)}
        row = {'evidence': str(d), 'mask_share': round(float(m.mean()), 3)}
        for look in ('m45', 'm46'):
            L = luma(shots[f'{look}-fp'])
            row[look] = {}
            for b, bm in bands.items():
                gain = float((L[bm] - base[bm]).mean())
                row[look][b] = {'mean': round(float(L[bm].mean()), 2), 'gain': round(gain, 2),
                                'lit_pixels_+5': round(float(((L - base)[bm] > 5).mean()), 3)}
        row['none'] = {b: round(float(base[bm].mean()), 2) for b, bm in bands.items()}
        row['gain_ratio_m46_over_m45'] = {b: round(row['m46'][b]['gain'] / max(row['m45'][b]['gain'], 1e-6), 3) for b in bands}
        res[src] = row
        print(src, json.dumps(row['gain_ratio_m46_over_m45']), 'gain m45', row['m45']['all']['gain'], 'm46', row['m46']['all']['gain'])
        sheet(src, shots)
    (OUT / 'orb.json').write_text(json.dumps(res, indent=1), encoding='utf-8')


def analyse_spellview():
    """The orb's light alone (WOT_NM_DEBUG=7: each lit surface shows its spell light x0.5): M4.5 vs M4.6 on
    the same surfaces, plus the share of the stone the light reaches."""
    res = {}
    for src in SOURCES:
        runs = sorted(EV.glob(f'*-m46-orbsv-{src}'))
        if not runs:
            continue
        files = sorted(runs[-1].glob('*.png'))
        if len(files) != len(TAGS):
            print(src, 'unexpected shot count', len(files))
            continue
        shots = {t: Image.open(f) for t, f in zip(TAGS, files)}
        m = surface_mask(shots)
        h = m.shape[0]
        row = {'evidence': str(runs[-1])}
        for look in ('m45', 'm46'):
            L = luma(shots[f'{look}-fp'])
            row[look] = {'mean': round(float(L[m].mean()), 2),
                         'floor': round(float(L[m & (np.arange(h)[:, None] > 0.52 * h)].mean()), 2),
                         'walls': round(float(L[m & (np.arange(h)[:, None] <= 0.52 * h)].mean()), 2),
                         'reached_+3': round(float((L[m] > 3).mean()), 3),
                         'p90': round(float(np.percentile(L[m], 90)), 1)}
        row['ratio'] = {k: round(row['m46'][k] / max(row['m45'][k], 1e-6), 3) for k in ('mean', 'floor', 'walls', 'reached_+3')}
        res[src] = row
        print(src, row['m45'], row['m46'], row['ratio'])
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'orb-spellview.json').write_text(json.dumps(res, indent=1), encoding='utf-8')


def sheet(src, shots):
    """Rows: formation, first person, third person, dissipation; columns M4.5 | M4.6."""
    W, H = 960, 540
    rows = [('formation', 'form2'), ('first person', 'fp'), ('third person', 'tp'), ('dissipation', 'end1')]
    img = Image.new('RGB', (2 * W, len(rows) * (H + 28)), (12, 12, 12))
    dr = ImageDraw.Draw(img)
    for r, (label, k) in enumerate(rows):
        for c, look in enumerate(('m45', 'm46')):
            img.paste(shots[f'{look}-{k}'].convert('RGB').resize((W, H)), (c * W, r * (H + 28) + 28))
            dr.text((c * W + 8, r * (H + 28) + 6), f'{src}  {label}  {"M4.5 orb" if look == "m45" else "M4.6 globe"}', fill=(235, 230, 220))
    img.save(OUT / f'orb-sheet-{src}.jpg', quality=90)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'analyse', 'run-spellview', 'analyse-spellview'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    {'run': lambda: run(a.only), 'analyse': analyse, 'run-spellview': lambda: run(a.only, True),
     'analyse-spellview': analyse_spellview}[a.cmd]()
