"""M3.2 Track A: renderer validation runs (normal mapping, tangent frames, regression).

    python track_a.py assets     --out <private m3_2>   # our own diagnostic dome normal map + albedo
    python track_a.py regression --out <private m3_2>   # no descriptor: new DLL vs the M3.1 DLL
    python track_a.py tangent    --out <private m3_2>   # dome map on every BSP surface, neutral light
Run with PYTHONPATH=tools; the new DLL must be applied (wotlab profile apply ... d3d11.json).
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import capture32 as cap  # noqa: E402
from wotlab import material_normals as mn  # noqa: E402

sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3.1-retexturing'))
import rig  # noqa: E402

BASELINE_DLL = (CACHE_DIR / 'build/wotd3d11drv-m31-final/WoTD3D11Drv.dll')
LIGHT_FROM = (1.0, 0.0, 0.8)   # world direction TOWARDS the neutral diagnostic light (+X, above)


def poses():
    """Floor poses (M3.1 rig) plus four horizontal views for walls of every orientation."""
    out = rig.floor_steps()
    for i, yaw in enumerate((0, 16384, 32768, 49152)):
        out.append(cap.step(f'horizon{i}', (rig.X, rig.Y, rig.STAND + 40), -600, yaw))
    return out


def assets(out):
    d = out / 'diag'
    d.mkdir(parents=True, exist_ok=True)
    n = mn.height_to_normal(mn.dome_height(512, 8), strength=24)
    Image.fromarray(mn.encode(mn.to_file(n, 'gl'))).save(d / 'domes_gl.png')
    mn.diagnostic_albedo(512, 8).save(d / 'diag_albedo.png')
    flat = np.zeros((512, 512, 3), np.float32)
    flat[..., 2] = 1
    Image.fromarray(mn.encode(flat)).save(d / 'flat_normal.png')
    print('assets in', d)


def save(out, name, entries):
    p = out / f'{name}.json'
    p.write_text(json.dumps(entries, indent=1), encoding='utf-8')
    print('wrote', p)


def regression(out):
    steps = poses()
    b = cap.run('m32-regress-newdll', steps)
    a = cap.run_checked('m32-regress-m31dll', steps, b, dll=BASELINE_DLL)
    # Flat normal map through the NM path with relief on: must equal the original shading.
    flat = {'@all.material.ini': cap.descriptor_text(Normal='flat_normal.png', Relief='1.0'),
            'flat_normal.png': out / 'diag' / 'flat_normal.png'}
    c = cap.run_checked('m32-regress-flatnm', steps, b, files=flat)
    report = {'runs': [a, b, c], 'diff': {}}
    for name in a['shots']:
        x = np.asarray(Image.open(a['shots'][name]).convert('RGB'), np.int16)
        for other, tag in ((b, 'newdll'), (c, 'flatnm')):
            y = np.asarray(Image.open(other['shots'][name]).convert('RGB'), np.int16)
            d = np.abs(x - y)
            report['diff'].setdefault(name, {})[tag] = {
                'mean_abs': float(d.mean()), 'max_abs': int(d.max()),
                'pixels_over_8': float((d.max(2) > 8).mean())}
    save(out, 'regression', report)
    print(json.dumps(report['diff'], indent=1))


def tangent(out):
    steps = poses()
    d = out / 'diag'
    domes = {'@all.material.ini': cap.descriptor_text(Normal='domes_gl.png', NormalConvention='OpenGL', Relief='0'),
             'domes_gl.png': d / 'domes_gl.png'}
    neutral = ' '.join(str(v) for v in LIGHT_FROM) + ' 0.25 1.0'
    runs = [cap.run('m32-tangent-neutral', steps, files=domes, env={'WOT_NM_NEUTRAL': neutral}),
            cap.run('m32-tangent-worldnormal', steps, files=domes, env={'WOT_NM_NEUTRAL': neutral, 'WOT_NM_DEBUG': '1'}),
            cap.run('m32-tangent-mirror', steps, files=domes, env={'WOT_NM_NEUTRAL': neutral, 'WOT_NM_MIRROR_U': '1'})]
    # The floor material with the diagnostic albedo, to read its UV orientation per facet.
    floor = {f'{cap.TEXTURE}.material.ini': cap.descriptor_text(Albedo='diag_albedo.png', Normal='domes_gl.png', Relief='0'),
             'diag_albedo.png': d / 'diag_albedo.png', 'domes_gl.png': d / 'domes_gl.png'}
    runs.append(cap.run('m32-tangent-floor-diag', rig.floor_steps(), files=floor, env={'WOT_NM_NEUTRAL': neutral}))
    save(out, 'tangent', {'light_from_world': LIGHT_FROM, 'runs': runs})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['assets', 'regression', 'tangent'])
    ap.add_argument('--out', type=Path, default=(CACHE_DIR / 'private/m3_2'))
    a = ap.parse_args()
    {'assets': assets, 'regression': regression, 'tangent': tangent}[a.cmd](a.out)


if __name__ == '__main__':
    main()
