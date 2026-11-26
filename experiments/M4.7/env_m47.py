"""M4.7 environment: the courtyard of Aridhol from three fixed cameras as 1999 / M4.6 / M4.7 (CoopTest=m47env).

    python env_m47.py run          # one solo session (saidar), no enemies for 300 s
    python env_m47.py sheets       # triptychs + measurements -> private/m4_7/env/
Measurements (supporting evidence, not art approval): mean luma, the luma spread (p95 - p5), local contrast (mean absolute
Laplacian), and the share of near-black pixels, on the 3D view only (HUD bands masked).
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'M4.6.1'))
import m461lib as L  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_7/env')
LOOKS = ('1999', 'm46', 'm47')


def run():
    print(L.run('m47-env', 'm47env', 'saidar', 30, '?FirstWave=300'))


def metrics(p: Path) -> dict:
    a = np.asarray(Image.open(p).convert('RGB'), dtype=np.float64)
    y = 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]
    h, w = y.shape
    v = y[int(0.12 * h):int(0.78 * h), int(0.04 * w):int(0.96 * w)]
    lap = np.abs(4 * v[1:-1, 1:-1] - v[:-2, 1:-1] - v[2:, 1:-1] - v[1:-1, :-2] - v[1:-1, 2:])
    return {'mean': round(float(v.mean()), 1), 'spread_p95_p5': round(float(np.percentile(v, 95) - np.percentile(v, 5)), 1),
            'local_contrast': round(float(lap.mean()), 2), 'near_black_pct': round(float((v < 12).mean() * 100), 1)}


def sheets():
    d = L.latest('m47-env')
    p = L.pairs(d)
    OUT.mkdir(parents=True, exist_ok=True)
    res = {'evidence': str(d), 'script_errors': L.script_errors(d), 'cams': {}}
    for cam in range(3):
        row = [(f'cam{cam} {look}', p.get(f'env{cam}-{look}')) for look in LOOKS]
        if not all(f for _, f in row):
            continue
        res['cams'][cam] = {look: metrics(p[f'env{cam}-{look}']) for look in LOOKS}
        W, H = 960, 540
        img = Image.new('RGB', (3 * W, H + 26), (10, 10, 10))
        dr = ImageDraw.Draw(img)
        names = {'1999': 'ORIGINAL 1999 (F7)', 'm46': 'M4.6 (remastered, no dressing)', 'm47': 'M4.7 (dressing, torch light, statue)'}
        for i, look in enumerate(LOOKS):
            img.paste(Image.open(p[f'env{cam}-{look}']).convert('RGB').resize((W, H), Image.LANCZOS), (i * W, 26))
            dr.text((i * W + 8, 7), f'camera {cam}: {names[look]}', fill=(235, 228, 215))
        img.save(OUT / f'env-cam{cam}.jpg', quality=88)
    (OUT / 'env.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print(json.dumps(res['cams'], indent=1), 'errors', res['script_errors'])


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'sheets'])
    a = ap.parse_args()
    run() if a.cmd == 'run' else sheets()
