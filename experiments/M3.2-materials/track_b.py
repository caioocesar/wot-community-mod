"""M3.2 Track B: scan-guided reconstruction of MordethT.SurfaceFloor.StonStre4801c1.

    python track_b.py scancheck --out <private m3_2>   # CC0 scan normal convention vs its height
    python track_b.py build     --out <private m3_2>   # C1/C2/C3 albedo + normal + height + metrics
Inputs (private, never in Git): <private m3_1>/source.png (original 256 texture extracted from
the working copy) and <private m3_1>/base.png (M3.1 seam-free periodic upscale). CC0 scans in
<cache>/materials. Outputs stay in <private m3_2>/candidates.
Derived images are reviewed through engine captures only (repository policy).
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

from wotlab import material_normals as mn
from wotlab import material_scan as msc
from wotlab import material_structure as mst
from wotlab.material_detail import seam_report

M31 = (CACHE_DIR / 'private/m3_1')
MATERIALS = (CACHE_DIR / 'materials')
SIZE = 2048

CANDIDATES = {
    'C1': msc.Params('C1 conservative scan restoration', keep_orig_high=1.0, keep_orig_mid=1.0,
                     scan_high=0.35, scan_mid=0.25, mortar_grain=0.15, strip_detail=0.2,
                     bevel_px=8, stone_rise=3, chip=0.0, scan_relief=0.8, mortar_depth=0.5,
                     strip_depth=3, scan_normal=0.35),
    'C2': msc.Params('C2 balanced reconstruction', keep_orig_high=0.5, keep_orig_mid=0.6,
                     scan_high=0.6, scan_mid=0.6, cavity=0.15, mortar_grain=0.3, strip_detail=0.45,
                     bevel_px=10, stone_rise=5, chip=0.6, scan_relief=2.0, stone_tilt=1.0,
                     mortar_depth=1.0, strip_depth=4, scan_normal=0.6),
    'C3': msc.Params('C3 high-fidelity interpretation', keep_orig_high=0.15, keep_orig_mid=0.3,
                     scan_high=0.9, scan_mid=0.9, scan_chroma=0.25, cavity=0.3, mortar_grain=0.45,
                     strip_detail=0.7, bevel_px=12, stone_rise=7, chip=1.0, scan_relief=3.0,
                     stone_tilt=1.5, mortar_depth=1.5, strip_depth=5, scan_normal=0.85,
                     second={'erosion': 0.7}),
}


def scans():
    rock = msc.load_polyhaven(MATERIALS / 'polyhaven_rock_surface', 'rock_surface')
    worn = msc.load_polyhaven(MATERIALS / 'polyhaven_worn_rock_natural_01', 'worn_rock_natural_01')
    return rock, worn


def scancheck(out):
    rep = {}
    for s in scans():
        derived = mn.height_to_normal(s.height * 60)
        rep[s.name] = {c: float(np.corrcoef(derived[..., i].ravel(), s.normal[..., i].ravel())[0, 1])
                       for i, c in enumerate('xy')}
    (out / 'scan-convention.json').write_text(json.dumps(rep, indent=1), encoding='utf-8')
    print(json.dumps(rep, indent=1))


def lab_shift(a, b, mask):
    def lab(rgb):
        c = np.asarray(rgb, np.float64) / 255
        c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
        m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
        xyz = c @ m.T / np.array([0.9505, 1.0, 1.089])
        f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
        return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)
    return float(np.linalg.norm(lab(a[mask].mean(0)) - lab(b[mask].mean(0))))


def build(out, names):
    t0 = time.time()
    src = Image.open(M31 / 'source.png').convert('RGB')
    base = np.asarray(Image.open(M31 / 'base.png').convert('RGB'), np.float32)
    st = mst.analyse(src, SIZE)
    rock, worn = scans()
    cand = out / 'candidates'
    cand.mkdir(parents=True, exist_ok=True)
    report = {'structure': {k: v for k, v in st.stats.items() if k != 'polarity_evidence'},
              'scans': {'primary': rock.name, 'secondary': worn.name}, 'candidates': {}}
    stone = st.interior > 0
    texel = SIZE // st.stats['source_size']
    src_up = st.source_up
    for name in names:
        p = CANDIDATES[name]
        r = msc.reconstruct(st, base, rock, p, second=worn if p.second else None, seed=20261015)
        alb = r['albedo']
        Image.fromarray(alb).save(cand / f'{name}.albedo.png')
        Image.fromarray(mn.encode(mn.to_file(r['normal'], 'gl'))).save(cand / f'{name}.normal.png')
        h = r['height']
        h16 = ((h - h.min()) / max(float(h.max() - h.min()), 1e-6) * 65535).astype(np.uint16)
        Image.fromarray(h16).save(cand / f'{name}.height.png')
        if r['roughness'] is not None:
            Image.fromarray((r['roughness'] * 255).astype(np.uint8)).save(cand / f'{name}.roughness.png')
        for k in (2, 4):
            tile = np.tile(alb, (k, 1, 1))
            tile = np.tile(tile, (1, k, 1))
            Image.fromarray(tile).resize((2048, 2048), Image.Resampling.LANCZOS).save(cand / f'{name}-{k}x{k}.png')
        a = alb.astype(np.float32)
        strip = st.strip > 0.5
        joint = ~stone & ~strip
        lum_a, lum_s = mst.luminance(a), mst.luminance(src_up)
        lo = lambda x: msc.periodic_blur(x, 1.5 * texel)  # noqa: E731
        edge = lambda x: np.hypot(*np.gradient(lo(x)))      # noqa: E731
        report['candidates'][name] = {
            'params': p.name,
            'lab_shift': {'stones': lab_shift(a, src_up, stone), 'mortar': lab_shift(a, src_up, joint),
                          'strip': lab_shift(a, src_up, strip), 'all': lab_shift(a, src_up, np.ones_like(stone))},
            'low_frequency_correlation': float(np.corrcoef(lo(lum_a).ravel(), lo(lum_s).ravel())[0, 1]),
            'edge_correlation': float(np.corrcoef(edge(lum_a).ravel(), edge(lum_s).ravel())[0, 1]),
            'detail_std_stones': {'candidate': float(msc.band(lum_a, 2, 48)[stone].std()),
                                  'source_upscale': float(msc.band(mst.luminance(base), 2, 48)[stone].std())},
            'albedo_height_alignment_stones': msc.alignment_score(alb, h, stone),
            'seam': seam_report(a, texel),
            'normal_tilt_deg_p50_p95': [float(np.percentile(np.degrees(np.arccos(np.clip(r['normal'][..., 2], -1, 1))), q))
                                        for q in (50, 95)],
            'report': {k: v for k, v in r['report'].items() if k != 'params'},
        }
        print(name, json.dumps(report['candidates'][name]['lab_shift']), 'edge', round(report['candidates'][name]['edge_correlation'], 3),
              'align', round(report['candidates'][name]['albedo_height_alignment_stones'], 3),
              'lowcorr', round(report['candidates'][name]['low_frequency_correlation'], 4),
              'detail', report['candidates'][name]['detail_std_stones'], flush=True)
    report['seconds'] = round(time.time() - t0, 1)
    (out / 'candidates.json').write_text(json.dumps(report, indent=1, default=float), encoding='utf-8')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['scancheck', 'build'])
    ap.add_argument('--out', type=Path, default=(CACHE_DIR / 'private/m3_2'))
    ap.add_argument('--candidate', nargs='*', default=list(CANDIDATES))
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    if a.cmd == 'scancheck':
        scancheck(a.out)
    else:
        build(a.out, a.candidate)


if __name__ == '__main__':
    sys.exit(main())
