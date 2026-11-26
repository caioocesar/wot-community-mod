"""M4 Track C1: moonlight intensity sweep and look comparison on the M3.3 courtyard cameras.

    python lighting_m4.py sweep [--only NAME ...]     # original / moon 0.065 / 0.10 / 0.12 / 0.15 / 0.20 ...
Frozen characters (M3.3 capture rig, WoTModM33), identical cameras. Game-derived outputs stay in
<cache>/private/m4. Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M3.3-renderer'))
import capture33 as k  # noqa: E402
import common33 as c  # noqa: E402
import track_b33 as b  # noqa: E402

OUT = (CACHE_DIR / 'private/m4')
SCRATCH = (CACHE_DIR / 'scratch/m4')


def moon(i, **extra):
    d = {'MoonLight': 'True', 'MoonLightIntensity': str(i)}
    d.update(extra)
    return d


CONDITIONS = {
    'original': {},
    'moon-0.065': moon(0.065),
    'moon-0.10': moon(0.10),
    'moon-0.12': moon(0.12),
    'moon-0.15': moon(0.15),
    'moon-0.20': moon(0.20),
    'moon-0.30': moon(0.30),
}


def sweep(args):
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / 'c1-sweep.json'
    res = json.loads(path.read_text()) if path.exists() else {}
    steps = b.COURT + b.INDOOR
    for name, ini in CONDITIONS.items():
        if args.only and name not in args.only:
            continue
        e = k.run_retry(f'm4-c1-{name}', steps, b.CAST, ini=ini)
        e['luma'] = {s: b.luma(p) for s, p in e['shots'].items()}
        res[name] = e
        print(name, e['luma'], flush=True)
        k.sheet(e, SCRATCH / f'c1-{name}.png', cols=4)
    path.write_text(json.dumps(res, indent=1), encoding='utf-8')


REMASTER_VIEWS = [b.COURT[0], b.COURT[1], b.COURT[2], b.COURT[3]]


def textures(args):
    """Which BSP textures the courtyard views draw, and how much of each frame each one covers:
    every listed texture gets a flat override of a distinct hue (HDTextures, temporary), groups of
    seven per run; pixels are classified by hue (lightmaps scale value, not hue)."""
    import colorsys
    import re
    import numpy as np
    from PIL import Image
    e = k.run_retry('m4-c3-list', REMASTER_VIEWS, [], env={'WOT_LIST_TEXTURES': '1'})
    names = sorted({m.group(1) for l in c.renderer_lines(e, r'texture-used surface')
                    for m in [re.search(r'texture-used surface (\S+)', l)] if m})
    print(len(names), 'surface textures', flush=True)
    hues = [i / 7.0 for i in range(7)]
    cover = {}
    for g in range(0, len(names), 7):
        group = names[g:g + 7]
        files = {}
        for n, h in zip(group, hues):
            r, gg, bb = colorsys.hsv_to_rgb(h, 1.0, 1.0)
            img = np.zeros((64, 64, 3), np.uint8)
            img[:] = (int(r * 255), int(gg * 255), int(bb * 255))
            p = SCRATCH / f'flat_{n}.png'
            Image.fromarray(img).save(p)
            files[f'{n}.png'] = p
        e = k.run_retry(f'm4-c3-cover{g // 7}', REMASTER_VIEWS, [], files=files)
        for view, shot in e['shots'].items():
            a = np.asarray(Image.open(shot).convert('RGB'), np.float64) / 255.0
            mx, mn = a.max(2), a.min(2)
            sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
            valid = (sat > 0.6) & (mx > 0.04)
            hsv_h = np.array([colorsys.rgb_to_hsv(*px)[0] for px in a[valid].reshape(-1, 3)[::7]]) if valid.any() else np.array([])
            for n, h in zip(group, hues):
                d = np.minimum(np.abs(hsv_h - h), 1 - np.abs(hsv_h - h))
                share = float((d < 0.05).mean() * valid.mean()) if hsv_h.size else 0.0
                cover.setdefault(n, {})[view] = round(share, 4)
        print('group', g // 7, 'done', flush=True)
    out = {'textures': names, 'cover': cover}
    (OUT / 'c3-textures.json').write_text(json.dumps(out, indent=1), encoding='utf-8')
    for n in sorted(cover, key=lambda n: -sum(cover[n].values()))[:15]:
        print(n, cover[n])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['sweep', 'textures'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    {'sweep': sweep, 'textures': textures}[a.cmd](a)


if __name__ == '__main__':
    main()
