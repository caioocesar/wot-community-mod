"""M3.3 Track B: unified lighting (moonlight on BSP and meshes) with frozen characters.

    python track_b33.py consistency     # B4: original / BSP-only / BSP+meshes / M3.2 fill control
    python track_b33.py meshnm          # B3: mesh normal-map prototype, diagnostic dome map
Run with PYTHONPATH=<repo>/tools. Outputs: private m3_3.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import capture33 as k  # noqa: E402
import common33 as c  # noqa: E402

COURT = [c.step('court-wide', (-8328, 7600, -1200), -1200, 49152),
         c.step('court-close', (-8328, 7200, -1200), -1200, 49152),
         c.step('court-side', (-8600, 7000, -1200), -1200, 0),
         c.step('court-back', (-8328, 6400, -1200), -1200, 16384)]
INDOOR = [s for s in c.regression_poses() if s['name'] in ('gameplay', 'top', 'horizon1')]
CAST = [k.model('WoTPawns.Trolloc', (-8328, 7000, -1150), 16384, 0.3),
        k.model('WoTPawns.Myrddraal', (-8200, 6930, -1150), 20000, 0.5),
        k.model('WoTPawns.Forsaken', (-8460, 6960, -1150), 12000, 0.2),
        k.model('WoTPawns.Sister', (-8390, 7110, -1150), 15000, 0.4),
        k.model('WoTPawns.Warder', (-8250, 7090, -1150), 18000, 0.6)]
MOON = {'MoonLight': 'True'}
CONDITIONS = {
    'original': ({}, {}),
    'moon-bsp-only': (dict(MOON, MoonLightMeshes='False'), {}),
    'moon-bsp-meshes': (MOON, {}),
    'control-m32-fill-unshadowed': ({}, {'WOT_FILL_LIGHT': c.FILL_M32}),
}


def luma(path, box=None):
    a = np.asarray(Image.open(path).convert('RGB'), np.float64)
    if box:
        x0, y0, x1, y1 = box
        a = a[y0:y1, x0:x1]
    return round(float((a @ [0.299, 0.587, 0.114]).mean()), 2)


def consistency(args):
    import json
    steps = COURT + INDOOR
    path = c.OUT / 'b4-consistency.json'
    res = json.loads(path.read_text()) if path.exists() else {}
    for name, (ini, env) in CONDITIONS.items():
        if args.only and name not in args.only:
            continue
        e = k.run_retry(f'm33-b4-{name}', steps, CAST, ini=ini, env=env)
        e['luma'] = {s: luma(p) for s, p in e['shots'].items()}
        res[name] = e
        print(name, e['luma'], flush=True)
        k.sheet(e, c.SCRATCH / f'b4-{name}.png', cols=4)
    c.save('b4-consistency.json', res)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['consistency', 'meshnm'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    {'consistency': consistency, 'meshnm': meshnm}[a.cmd](a)


def meshnm(args):
    """B3 prototype: our diagnostic dome normal map on the Trolloc's skin(s), neutral light."""
    import re
    from wotlab import material_normals as mn
    d = c.SCRATCH / 'meshnm'
    d.mkdir(parents=True, exist_ok=True)
    f = d / 'domes_gl.png'
    if not f.exists():
        n = mn.height_to_normal(mn.dome_height(512, 8), strength=24)
        Image.fromarray(mn.encode(mn.to_file(n, 'gl'))).save(f)
    steps = [c.step('trolloc-front', (-8328, 7130, -1215), -300, 49152),
             c.step('trolloc-side', (-8430, 7000, -1215), -300, 0),
             c.step('trolloc-back', (-8328, 6870, -1215), -300, 16384)]
    cast = [k.model('WoTPawns.Trolloc', (-8328, 7000, -1150), 16384, 0.3)]
    survey = k.run_retry('m33-b3-skins', steps, cast, env={'WOT_LIST_TEXTURES': '1'})
    lines = []
    for log in Path(survey['evidence']).glob('*WoT.log'):
        lines += [l for l in log.read_text(encoding='latin-1').splitlines() if 'texture-used gouraud' in l]
    skins = sorted({re.search(r'gouraud (\S+)', l)[1] for l in lines if 'wotpawns.skins' in l.lower()})
    print('trolloc skins:', skins)
    files = {'domes_gl.png': f}
    for sk in skins:
        files[f'{sk}.material.ini'] = c.descriptor_text(Normal='domes_gl.png', NormalConvention='OpenGL', Relief='0')
    neutral = '1 0.3 0.8 0.25 1'
    res = {'skins': skins, 'survey': survey}
    res['off'] = k.run_retry('m33-b3-off', steps, cast, files=files, env={'WOT_NM_NEUTRAL': neutral})
    res['on'] = k.run_retry('m33-b3-on', steps, cast, files=files, env={'WOT_NM_NEUTRAL': neutral}, ini={'MeshNormalMapping': 'True'})
    res['on-worldnormal'] = k.run_retry('m33-b3-on-wn', steps, cast, files=files, env={'WOT_NM_NEUTRAL': neutral, 'WOT_NM_DEBUG': '1'},
                                        ini={'MeshNormalMapping': 'True'})
    res['on-real-light'] = k.run_retry('m33-b3-on-real', steps, cast, files={**files, **{f'{sk}.material.ini': c.descriptor_text(
        Normal='domes_gl.png', NormalConvention='OpenGL', Relief='1.0', ReliefAmbient='0.45') for sk in skins}}, ini={'MeshNormalMapping': 'True'})
    for name in ('off', 'on', 'on-worldnormal', 'on-real-light'):
        k.sheet(res[name], c.SCRATCH / f'b3-{name}.png', cols=3, w=640, h=360)
        print(name, [l for l in res[name]['renderer'] if 'mesh-nm-polys' in l][:2])
    c.save('b3-meshnm.json', res)


if __name__ == '__main__':
    main()
