"""M4.6.1 Light Orb: the opaque globe (WoTD3D11Drv CoopGlobe) vs the M4.6 sprite globe, on three backgrounds.

    python orb_m461.py run [--only saidin]     # CoopTest=m461orb, one solo listen session per Source
    python orb_m461.py sheets                  # pairs + measurements -> private/m4_6_1/orb/

Per background (dark passage wall, moonlit courtyard, pale stone of the start area), first and third person: the
same orb a second apart with WOTGLOBES 1 (M4.6.1 solid globe) and WOTGLOBES 0 (M4.6 sprite globe). Measured: the
orb's apparent opacity - how much of the background's own texture shows through the globe's disc (the standard
deviation of luma inside the disc relative to the same pixels without the orb is not available in one session, so
the contrast of the disc against its ring of background and the luma spread inside the disc are reported).
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image

import m461lib as L

OUT = L.PRIVATE / 'orb'
BGS = ('dark', 'court', 'pale')


def run(only):
    for src in ('saidin', 'saidar'):
        if only and src not in only:
            continue
        d = L.run(f'm461-orb-{src}', 'm461orb', src, 50, '?FirstWave=300')
        print(src, d, flush=True)


def disc_stats(img: Path):
    """The brightest compact blob (the globe): centre, radius, mean/std luma inside, mean luma of a ring outside."""
    a = np.asarray(Image.open(img).convert('RGB'), dtype=np.float64)
    y = 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]
    h, w = y.shape
    y2 = y.copy()
    y2[: int(0.12 * h)] = 0
    y2[int(0.78 * h):] = 0          # HUD bands
    thr = max(170.0, np.percentile(y2, 99.7))
    ys, xs = np.nonzero(y2 >= thr)
    if len(xs) < 20:
        return None
    cy, cx = np.median(ys), np.median(xs)
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.sqrt((yy - cy) ** 2 + (xx - cx) ** 2)
    r = max(4.0, np.sqrt((y2 >= thr).sum() / np.pi))
    inner = d <= r * 0.8
    ring = (d >= r * 2.6) & (d <= r * 3.6)
    return {'centre': [float(cx), float(cy)], 'radius_px': round(float(r), 1),
            'inside_mean': round(float(y[inner].mean()), 1), 'inside_std': round(float(y[inner].std()), 1),
            'ring_mean': round(float(y[ring].mean()), 1),
            'contrast': round(float(y[inner].mean() - y[ring].mean()), 1)}


def sheets():
    OUT.mkdir(parents=True, exist_ok=True)
    res = {}
    for src in ('saidin', 'saidar'):
        d = L.latest(f'm461-orb-{src}')
        if not d:
            continue
        p = L.pairs(d)
        res[src] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'shots': {k: str(v) for k, v in p.items()}, 'disc': {}}
        for k, v in p.items():
            res[src]['disc'][k] = disc_stats(v)
        for bg in BGS:
            for view in ('fp', 'tp'):
                a, b = p.get(f'{bg}-{view}-sprite'), p.get(f'{bg}-{view}-solid')
                if a and b:
                    L.side_by_side(a, b, (f'{src.upper()} {bg} {view}: M4.6 sprite globe (WOTGLOBES 0)',
                                          f'{src.upper()} {bg} {view}: M4.6.1 opaque globe'), OUT / f'orb-{src}-{bg}-{view}.jpg')
        items = [(f'{src} {k}', v) for k, v in p.items() if k.startswith('orb-')]
        if items:
            L.sheet(items, OUT / f'orb-{src}-form-end.jpg')
    (OUT / 'orb.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    for src, r in res.items():
        print(src, 'errors', r['script_errors'])
        for k, v in r['disc'].items():
            print('  ', k, v)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'sheets'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else sheets()
