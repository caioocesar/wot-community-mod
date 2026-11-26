"""M4 Track C3: the representative remaster area - the moonlit courtyard of Arena_05 (Shadar Logoth).

    python remaster_m4.py extract      # original textures from the working copy -> private (never Git)
    python remaster_m4.py build        # scan-guided HD albedo + aligned normal maps + descriptors + DDS
    python remaster_m4.py captures     # identical cameras: original / moonlight only / remaster (+ neutral, close)

The courtyard set was chosen by measured screen coverage on the four courtyard cameras
(private/m4/c3-textures.json): the flagstone floor (~52 % of every view), the carved pillars
(~10 %), the stone walls (~10 %) and a border strip. Pipeline = M3.2 (wotlab.material_structure ->
material_scan.reconstruct with the CC0 Poly Haven rock scans -> material_normals), base = periodic
Lanczos upscale of the original (no AI model). Identity first: the original low and mid
frequencies stay (layout, joints, colour); the scan adds stone grain and relief.
Game-derived images stay in <cache>/private/m4 and are reviewed in game only.
Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M3.3-renderer'))
sys.path.insert(0, str(HERE.parent / 'M3.2-materials'))

from wotlab import material_normals as mn  # noqa: E402
from wotlab import material_scan as msc  # noqa: E402
from wotlab import material_structure as mst  # noqa: E402
from wotlab.texswap import read_texture  # noqa: E402
from wotlab.workcopy import WorkCopy  # noqa: E402

PRIVATE = (CACHE_DIR / 'private/m4/remaster')
MATERIALS = (CACHE_DIR / 'materials')
SIZE = 2048

C2 = dict(keep_orig_high=0.5, keep_orig_mid=0.6, scan_high=0.6, scan_mid=0.6, cavity=0.15, mortar_grain=0.3,
          strip_detail=0.45, bevel_px=10, stone_rise=5, chip=0.6, scan_relief=2.0, stone_tilt=1.0,
          mortar_depth=1.0, strip_depth=4, scan_normal=0.6)
SET = {
    # texture: (role, Params overrides, relief strength in the descriptor)
    'MordethT.SurfaceFloor.TileFlor4341': ('floor', C2, 1.3),
    'MordethT.SurfaceWall.StonWall4333v1': ('wall', dict(C2, stone_tilt=0.6, chip=0.5), 1.2),
    # carved relief: the carving is the identity - original detail kept whole, gentle grain and relief
    'MordethT.SurfaceWall.PlasWall4390v6': ('carved pillar', dict(keep_orig_high=1.0, keep_orig_mid=1.0, scan_high=0.3,
                                                                  scan_mid=0.2, mortar_grain=0.1, strip_detail=0.2,
                                                                  bevel_px=6, stone_rise=2, chip=0.0, scan_relief=0.8,
                                                                  mortar_depth=0.3, strip_depth=1.5, scan_normal=0.35), 1.2),
    'MordethT.DetailArchitect.StonBord4081': ('border', dict(C2, chip=0.3, stone_tilt=0.0), 1.3),
}


def tex_dir(t):
    return PRIVATE / t


def extract(args):
    wc = WorkCopy()
    for t in SET:
        pkg, rest = t.split('.', 1)
        d = tex_dir(t)
        d.mkdir(parents=True, exist_ok=True)
        img = read_texture(wc.path('Textures', f'{pkg}.utx'), rest)
        img.save(d / 'source.png')
        print(t, img.size, flush=True)


def build(args):
    rock = msc.load_polyhaven(MATERIALS / 'polyhaven_rock_surface', 'rock_surface')
    worn = msc.load_polyhaven(MATERIALS / 'polyhaven_worn_rock_natural_01', 'worn_rock_natural_01')
    hd = PRIVATE / 'HDTextures'
    hd.mkdir(parents=True, exist_ok=True)
    report = {}
    for t, (role, params, relief) in SET.items():
        if args.only and t not in args.only:
            continue
        d = tex_dir(t)
        src = Image.open(d / 'source.png').convert('RGB')
        # square power-of-two sources only (all four are); upscale to 2048
        st = mst.analyse(src, SIZE)
        base = st.source_up
        p = msc.Params(f'M4 {role}', **params)
        r = msc.reconstruct(st, base, rock, p, second=worn if p.chip > 0 else None, seed=20261016)
        name = t
        Image.fromarray(r['albedo']).save(hd / f'{name}.m4.albedo.png')
        Image.fromarray(mn.encode(mn.to_file(r['normal'], 'gl'))).save(hd / f'{name}.m4.normal.png')
        (hd / f'{name}.material.ini').write_text(
            '[Material]\n'
            f'Albedo={name}.m4.albedo.png\n'
            f'Normal={name}.m4.normal.png\n'
            'NormalConvention=OpenGL\n'
            f'Relief={relief}\n'
            'ReliefAmbient=0.55\n', encoding='utf-8')
        stone = st.interior > 0
        report[t] = {'role': role, 'source_size': src.size, 'structure': {k: v for k, v in st.stats.items() if k != 'polarity_evidence'},
                     'albedo_height_alignment': msc.alignment_score(r['albedo'], r['height'], stone) if stone.any() else None,
                     'normal_tilt_p50_p95_deg': [float(np.percentile(np.degrees(np.arccos(np.clip(r['normal'][..., 2], -1, 1))), q))
                                                 for q in (50, 95)],
                     'relief': relief}
        print(t, json.dumps(report[t]['structure'].get('stones')), report[t]['normal_tilt_p50_p95_deg'], flush=True)
    (PRIVATE / 'build.json').write_text(json.dumps(report, indent=1, default=float), encoding='utf-8')


def install(hd_target: Path):
    """Copy the remaster set (descriptors + maps) into an HDTextures folder."""
    src = PRIVATE / 'HDTextures'
    hd_target.mkdir(parents=True, exist_ok=True)
    for f in src.iterdir():
        shutil.copy2(f, hd_target / f.name)


def captures(args):
    import capture33 as k
    import common33 as c
    import track_b33 as b
    out = (CACHE_DIR / 'private/m4')
    files = {f.name: f for f in (PRIVATE / 'HDTextures').iterdir()}
    moon = {'MoonLight': 'True', 'MoonLightIntensity': '0.2'}
    close = [c.step('court-floor-close', (-8328, 7300, -1230), -2600, 49152),
             c.step('court-pillar-close', (-8480, 7420, -1170), -700, 40000)]
    conditions = {
        'original': ({}, {}, {}),
        'moonlight-only': (moon, {}, {}),
        'remaster': (moon, files, {}),
        'remaster-neutral': ({}, files, {'WOT_NM_NEUTRAL': '-0.3 0.2 0.93 0.35 1.0'}),
    }
    res = {}
    for name, (ini, hd, env) in conditions.items():
        if args.only and name not in args.only:
            continue
        e = k.run_retry(f'm4-c3-{name}', b.COURT + close, b.CAST, ini=ini, files=hd, env=env)
        e['luma'] = {s: b.luma(p) for s, p in e['shots'].items()}
        res[name] = e
        print(name, e['luma'], flush=True)
        k.sheet(e, (CACHE_DIR / 'scratch/m4') / f'c3-{name}.png', cols=3)
    path = out / 'c3-captures.json'
    old = json.loads(path.read_text()) if path.exists() else {}
    old.update(res)
    path.write_text(json.dumps(old, indent=1), encoding='utf-8')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['extract', 'build', 'captures'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    {'extract': extract, 'build': build, 'captures': captures}[a.cmd](a)


if __name__ == '__main__':
    main()
