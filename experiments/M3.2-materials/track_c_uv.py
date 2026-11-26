"""M3.2 C3: non-destructive UV-discontinuity remaps of the Shadar Logoth floor patch.

Measured (uvphase.json, NM facet log): four camber facets with u phases 82.6 / 190.0 / 122.0 /
251.8 texels (outer-left, inner-left, inner-right, outer-right; outer scale 0.95). The curb strip
(source columns 1..67) appears only on the two outer facets; the 68-texel jump at the ridge
keeps it off the inner facets. Variants (renderer material coordinates, no map edit):
  global  - one planar world projection (u = -X + 190, v = -Y + 97.3) for every facet
  ridge   - only the inner-right facet remapped as the mirrored continuation of the inner-left
            facet across the ridge (u = X + 200): continuous, still strip-free
    python track_c_uv.py --out <private m3_2>
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import capture32 as cap  # noqa: E402

sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3.1-retexturing'))
import rig  # noqa: E402

VARIANTS = {
    'texture': {},
    'global': {'Projection': 'WorldXY', 'ProjectionScale': '-1 -1', 'ProjectionOffset': '190 97.3',
               'ProjectionMinNormalZ': '0.99'},
    'ridge': {'Projection': 'WorldXY', 'ProjectionScale': '1 -1', 'ProjectionOffset': '200 97.3',
              'ProjectionMinNormalZ': '0.999', 'ProjectionNormalX': '-0.04 -0.005'},
}
NEUTRAL = '1 0 0.8 0.25 1'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', type=Path, default=(CACHE_DIR / 'private/m3_2'))
    a = ap.parse_args()
    d = a.out / 'diag'
    steps = [s for s in rig.floor_steps() if s['name'] in ('top', 'oblique', 'wide', 'gameplay')]
    runs = {}
    for name, keys in VARIANTS.items():
        diag = {f'{cap.TEXTURE}.material.ini': cap.descriptor_text(Albedo='diag_albedo.png', Normal='flat_normal.png', Relief='0', **keys),
                'diag_albedo.png': d / 'diag_albedo.png', 'flat_normal.png': d / 'flat_normal.png'}
        orig = {f'{cap.TEXTURE}.material.ini': cap.descriptor_text(Normal='flat_normal.png', Relief='0', **keys),
                'flat_normal.png': d / 'flat_normal.png'}
        runs[f'diag-{name}'] = cap.run(f'm32-uv-diag-{name}', steps, files=diag, env={'WOT_NM_NEUTRAL': NEUTRAL})
        runs[f'orig-{name}'] = cap.run(f'm32-uv-orig-{name}', steps, files=orig, env={'WOT_NM_NEUTRAL': NEUTRAL})
    (a.out / 'uv-variants.json').write_text(json.dumps({'variants': VARIANTS, 'runs': runs}, indent=1), encoding='utf-8')


if __name__ == '__main__':
    main()
