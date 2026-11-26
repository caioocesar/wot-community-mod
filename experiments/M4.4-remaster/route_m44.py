"""M4.4: remaster of the route the waves use - from the M4 courtyard south through the carved passage
to the defenders' start area (Arena_05, Shadar Logoth).

    python route_m44.py scout          # the route cameras (frozen viewer), texture list
    python route_m44.py cover          # screen coverage per texture on the route cameras (flat-hue overrides)
    python route_m44.py extract        # the chosen originals -> private (never Git)
    python route_m44.py build          # scan-guided HD albedo + normal maps + descriptors (M3.2/M4 pipeline)
    python route_m44.py captures       # identical cameras: original look / D3D11 baseline (M4.1) / M4.4 remaster

Same identity-first pipeline as the M4 courtyard (experiments/M4-coop/remaster_m4.py): the original's
low and mid frequencies (layout, joints, colour) stay, the CC0 Poly Haven rock scans add grain and
relief. Game-derived images stay in <cache>/private/m4_4 and are reviewed in
game only. Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import re
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M3.3-renderer'))
sys.path.insert(0, str(HERE.parent / 'M3.2-materials'))
sys.path.insert(0, str(HERE.parent / 'M4-coop'))

import capture33 as k  # noqa: E402
import common33 as c  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_4')
PRIVATE = OUT / 'remaster'
SCRATCH = (CACHE_DIR / 'scratch/m44')
MATERIALS = (CACHE_DIR / 'materials')
COURT_SET = (CACHE_DIR / 'private/m4/remaster/HDTextures')
SIZE = 2048

# yaw: 16384 = +Y (north), 49152 = -Y (south), 0 = +X, 32768 = -X; z = eye height
ROUTE = [c.step('route-court-exit', (-8400, 6300, -1150), -900, 49152),
         c.step('route-passage', (-8420, 5700, -1100), -700, 49152),
         c.step('route-start-north', (-9000, 3600, -1050), -700, 16384),
         c.step('route-junction', (-8800, 4400, -1070), -800, 49152),
         c.step('route-start', (-9000, 3800, -1050), -800, 49152),
         c.step('route-start-side', (-9050, 3500, -1050), -600, 0)]


def scout(args):
    e = k.run_retry('m44-route-scout', ROUTE, [], env={'WOT_LIST_TEXTURES': '1'})
    names = sorted({m.group(1) for l in c.renderer_lines(e, r'texture-used surface')
                    for m in [re.search(r'texture-used surface (\S+)', l)] if m})
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'route-scout.json').write_text(json.dumps({'shots': e['shots'], 'textures': names}, indent=1), encoding='utf-8')
    SCRATCH.mkdir(parents=True, exist_ok=True)
    k.sheet(e, SCRATCH / 'route-scout.png', cols=3)
    print(len(names), 'surface textures; sheet', SCRATCH / 'route-scout.png')


def cover(args):
    """Every listed texture gets a flat override of a distinct hue, groups of seven per run; pixels are
    classified by hue (lightmaps scale the value, not the hue). Same method as M4 C3."""
    import colorsys
    names = json.loads((OUT / 'route-scout.json').read_text())['textures']
    hues = [i / 7.0 for i in range(7)]
    res = {}
    SCRATCH.mkdir(parents=True, exist_ok=True)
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
        # the courtyard set's descriptors would draw their own albedo: off for the measurement
        e = k.run_retry(f'm44-route-cover{g // 7}', ROUTE, [], files=files, ini={'NormalMapping': 'False', 'MoonLight': 'False'})
        for view, shot in e['shots'].items():
            a = np.asarray(Image.open(shot).convert('RGB'), np.float64) / 255.0
            mx, mn = a.max(2), a.min(2)
            sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
            valid = (sat > 0.6) & (mx > 0.04)
            px = a[valid].reshape(-1, 3)[::5]
            hsv_h = np.array([colorsys.rgb_to_hsv(*p)[0] for p in px]) if len(px) else np.array([])
            for n, h in zip(group, hues):
                d = np.minimum(np.abs(hsv_h - h), 1 - np.abs(hsv_h - h))
                share = float((d < 0.05).mean() * valid.mean()) if hsv_h.size else 0.0
                res.setdefault(n, {})[view] = round(share, 4)
        print('group', g // 7, 'done', flush=True)
    (OUT / 'route-cover.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    for n in sorted(res, key=lambda n: -sum(res[n].values()))[:16]:
        print(f'{sum(res[n].values()) / len(ROUTE):.3f}', n, res[n])


# The route set (route-cover.json, 2026-10-21): the six most visible textures not in the courtyard set,
# about half of every route view. Params as in the M4 courtyard (C2 = the M3.2 recommendation).
import remaster_m4 as rm  # noqa: E402

C2 = rm.C2
CARVED = dict(keep_orig_high=1.0, keep_orig_mid=1.0, scan_high=0.3, scan_mid=0.2, mortar_grain=0.1, strip_detail=0.2,
              bevel_px=6, stone_rise=2, chip=0.0, scan_relief=0.8, mortar_depth=0.3, strip_depth=1.5, scan_normal=0.35)
SET = {
    'MordethT.SurfaceWall.BlokWall4060': ('block wall', dict(C2, stone_tilt=0.6, chip=0.5), 1.25),
    'MordethT.DetailArchitect.StonDoor4846c': ('door and arch stone', CARVED, 1.15),
    'MordethT.DetailArchitect.StonBase4800': ('plinth', dict(C2, chip=0.35, stone_tilt=0.3), 1.2),
    'MordethT.SurfaceFloor.TileFlor4335': ('start-area floor', C2, 1.3),
    'MordethT.SurfaceFloor.TileFlor4001': ('passage floor', C2, 1.3),
    'MordethT.DetailArchitect.StonBord4082': ('border', dict(C2, chip=0.3, stone_tilt=0.0), 1.3),
}


def _use_route_set():
    rm.PRIVATE = PRIVATE
    rm.SET = SET


def extract(args):
    _use_route_set()
    rm.extract(args)


def build(args):
    _use_route_set()
    rm.build(args)


CLOSE = [c.step('route-passage-floor', (-8420, 5650, -1100), -2600, 49152)]
BASE = {'MoonLight': 'True', 'MoonLightIntensity': '0.2', 'MoonLightShadows': 'True', 'MoonLightMeshes': 'True',
        'HDTextures': 'True', 'NormalMapping': 'True', 'SpellLights': 'True'}
CONDITIONS = {
    # WoTD3D11Drv's original path (OneXBlending, no HD, no moon) - measured equal to D3DDrv in M2
    'original': {'HDTextures': 'False', 'NormalMapping': 'False', 'MoonLight': 'False', 'AmbientOcclusion': '0',
                 'CharacterShadows': 'False'},
    # the M4.1 state of the renderer: moonlight + the courtyard set, no AO, no character shadows
    'baseline-m41': dict(BASE, AmbientOcclusion='0', CharacterShadows='False'),
    # M4.4: + the route set, ambient occlusion high, character shadows
    'remaster-m44': dict(BASE, AmbientOcclusion='2', CharacterShadows='True'),
}


def captures(args):
    files = {f.name: f for f in (PRIVATE / 'HDTextures').iterdir()}
    res = {}
    path = OUT / 'route-captures.json'
    old = json.loads(path.read_text()) if path.exists() else {}
    for name, ini in CONDITIONS.items():
        if args.only and name not in args.only:
            continue
        e = k.run_retry(f'm44-route-{name}', ROUTE + CLOSE, [], ini=ini, files=files if name == 'remaster-m44' else {})
        e['luma'] = {s: c.mean_luma(p) for s, p in e['shots'].items()}
        res[name] = e
        print(name, e['luma'], flush=True)
        k.sheet(e, SCRATCH / f'route-{name}.png', cols=4)
    old.update(res)
    path.write_text(json.dumps(old, indent=1), encoding='utf-8')


def install(args):
    """The route set into the working copy's HDTextures (next to the M4 courtyard set)."""
    from wotlab.workcopy import WorkCopy
    rm.PRIVATE = PRIVATE
    rm.install(WorkCopy().path('HDTextures'))
    print('installed', len(list((PRIVATE / 'HDTextures').iterdir())), 'files')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['scout', 'cover', 'extract', 'build', 'captures', 'install'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    globals()[a.cmd](a)


if __name__ == '__main__':
    main()
