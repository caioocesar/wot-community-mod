"""M4.6 E1: lighting stability regression on the M4.6 renderer (woven strands, soft particles) - the M4.5 rig unchanged.
renderer condition (frozen-viewer rig WoTModM33.M33Game, owner's co-op renderer settings).

Fixed world surfaces are compared directly: with the eye fixed, a pure rotation maps every pixel
of one shot onto the other independent of depth (homography K R_b R_a^-1 K^-1), so the same
surface is measured in both shots - not the full-screen average (more dark floor in view would
change the average legitimately).

    python lighting_a45.py sweep [--only cond ...]     # captures -> private/m4_5/lighting-<cond>.json
    python lighting_a45.py analyse                      # stability table (+ difference maps in scratch)
Run with PYTHONPATH=<repo>/tools. Game-derived images stay in <cache>/private.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.5'))
sys.path.insert(0, str(HERE.parent / 'M3.3-renderer'))
sys.path.insert(0, str(HERE.parent / 'M3.2-materials'))

OUT = (CACHE_DIR / 'private/m4_6/lighting')
SCRATCH = (CACHE_DIR / 'scratch/m46/lighting')

# eye positions: the defenders' start area (where a session begins), the carved passage, the courtyard
POSES = {'court': ((-8400, 6300, -1150), 16384), 'passage': ((-8420, 5700, -1100), 49152),
         'start': ((-9000, 3800, -1050), 49152)}   # court first: the rig's first pose must be inside the world
PITCHES = [0, -3000, -6000, -10000, 3000]   # 65536 = 360 deg; negative looks down

# the owner's co-op profile (System/WoTCoop.ini, 2026-10-21) - the session in which the defect was seen
OWNER = {'HDTextures': 'True', 'NormalMapping': 'True', 'MoonLight': 'True', 'MoonLightIntensity': '0.2',
         'MoonLightColorR': '0.69', 'MoonLightColorG': '0.77', 'MoonLightColorB': '1.0', 'MoonLightSky': '0.35',
         'MoonLightShadows': 'True', 'MoonLightMeshes': 'True', 'SpellLights': 'True', 'SpellLightShadows': 'True',
         'SpellLightQuality': '3', 'SpellLightIntensity': '1.0', 'CharacterShadows': 'True',
         'AmbientOcclusion': '2', 'AOIntensity': '0.7', 'AORadius': '56', 'LightMode': 'OneXBlending'}
CONDITIONS = {
    'original': dict(OWNER, HDTextures='False', NormalMapping='False', MoonLight='False', AmbientOcclusion='0',
                     CharacterShadows='False', SpellLights='False'),
    'full': OWNER,
    # M4.6 isolation: a repeat (run-to-run noise) and the M4.6 additions off
    'full-repeat': dict(OWNER),
    'full-nosoft': dict(OWNER, SoftParticles='False', WeaveStrands='False'),
    'no-ao': dict(OWNER, AmbientOcclusion='0'),
    'no-shadows': dict(OWNER, MoonLightShadows='False', CharacterShadows='False', SpellLightShadows='False'),
    'no-nm': dict(OWNER, NormalMapping='False'),
    'no-moon': dict(OWNER, MoonLight='False'),
    'no-spell': dict(OWNER, SpellLights='False'),
    # isolation (2026-10-22): character/prop moon shadows only; both screen-space AO and those
    'no-char': dict(OWNER, CharacterShadows='False'),
    'no-char-no-ao': dict(OWNER, CharacterShadows='False', AmbientOcclusion='0'),
    # control: single-shot outliers with median ratio ~1 looked like HD textures still streaming in
    'no-ao-sync': dict(OWNER, AmbientOcclusion='0', AsyncTextureLoading='False'),
}


def steps():
    import capture33 as k  # noqa: F401  (path setup)
    import common33 as c
    out = []
    for name, (loc, yaw) in POSES.items():
        for p in PITCHES:
            out.append(c.step(f'{name}_p{p}', loc, p, yaw))
    return out


def models():
    import capture33 as k
    out = []
    for name, ((x, y, z), yaw) in POSES.items():
        a = yaw / 65536.0 * 2 * math.pi
        # an orb-lit frozen channeler 160 units behind each eye (not in view, lights the scene)
        out.append(k.model('WOTPawns.AesSedai', (x - 160 * math.cos(a), y - 160 * math.sin(a), z), yaw, fx='orb'))
    return out


def run_valid(label, st, mods, **kw):
    """A rig run whose viewer never died: an intermittent 'fell out of the world' at the start leaves the
    camera on a dead pawn elsewhere (scoreboard in view) while the rig still logs the requested pose."""
    import capture33 as k
    import common33 as c
    c.cap.DIAGNOSTIC_ENV = tuple(dict.fromkeys(tuple(c.cap.DIAGNOSTIC_ENV) + ('WOT_AO_VIEW',)))
    for attempt in range(4):
        e = k.run_retry(label, st, mods, **kw)
        log = ''.join(p.read_text(encoding='latin-1') for p in Path(e['evidence']).glob('*.log'))
        if 'fell out of the world' not in log:
            return e
        print(label, 'invalid run (viewer fell out of the world), again', flush=True)
    raise RuntimeError(f'{label}: no valid run')


def sweep(args):
    import capture33 as k
    OUT.mkdir(parents=True, exist_ok=True)
    for cond, ini in CONDITIONS.items():
        if args.only and cond not in args.only:
            continue
        mods = models() if cond != 'original' else []
        e = run_valid(f'm46-light-{cond}', steps(), mods, ini=ini, settle=1.0)
        (OUT / f'lighting-{cond}.json').write_text(json.dumps(e, indent=1), encoding='utf-8')
        print(cond, 'ok', e['evidence'], flush=True)


# --- rotation reprojection --------------------------------------------------------------------

def axes(pitch, yaw):
    p, y = pitch / 65536 * 2 * math.pi, yaw / 65536 * 2 * math.pi
    fwd = np.array([math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), math.sin(p)])
    right = np.array([-math.sin(y), math.cos(y), 0.0])
    up = np.array([-math.sin(p) * math.cos(y), -math.sin(p) * math.sin(y), math.cos(p)])
    return right, -up, fwd     # camera X right, Y down, Z forward (UE1 screen space)


def luma(path):
    a = np.asarray(Image.open(path).convert('RGB'), np.float64) / 255.0
    return a @ np.array([0.2126, 0.7152, 0.0722])


def reproject(la, lb, pa, pb, yaw, fov=90.0, step=2):
    """Pairs (luma in A, luma in B) of the same view rays; B pixels mapped into A."""
    h, w = lb.shape
    f = (w / 2) / math.tan(math.radians(fov) / 2)
    ys, xs = np.mgrid[0:h:step, 0:w:step]
    ys, xs = ys + 0.5, xs + 0.5
    rb, db, fb = axes(pb, yaw)
    ra, da, fa = axes(pa, yaw)
    u, v = (xs - w / 2) / f, (ys - h / 2) / f
    d = u[..., None] * rb + v[..., None] * db + fb
    za = d @ fa
    xa = w / 2 + (d @ ra) / np.maximum(za, 1e-6) * f
    ya = h / 2 + (d @ da) / np.maximum(za, 1e-6) * f
    # HUD/console margins and the screen edges are excluded in both frames
    m = (za > 0.05) & (xa > 8) & (xa < w - 8) & (ya > 40) & (ya < h - 120)
    m &= (xs > 8) & (xs < w - 8) & (ys > 40) & (ys < h - 120)
    xi, yi = np.clip(xa.astype(int), 0, w - 1), np.clip(ya.astype(int), 0, h - 1)
    return la[yi, xi][m], lb[ys.astype(int), xs.astype(int)][m], m, (ys.astype(int), xs.astype(int))


def stability(la, lb, pa, pb, yaw, fov=90.0):
    a, b, m, _ = reproject(la, lb, pa, pb, yaw, fov)
    lit = (a > 0.03) & (b > 0.03)      # ignore black pixels (sky, deep shadow): ratios meaningless
    if lit.sum() < 500:
        return None
    r = b[lit] / a[lit]
    return {'overlap_px': int(lit.sum()), 'median_ratio': round(float(np.median(r)), 4),
            'mean_abs_diff': round(float(np.mean(np.abs(b - a))), 4),
            'share_off_10pct': round(float(np.mean(np.abs(r - 1) > 0.10)), 4),
            'share_off_25pct': round(float(np.mean(np.abs(r - 1) > 0.25)), 4)}


def diff_map(la, lb, pa, pb, yaw, path, fov=90.0):
    a, b, m, (yy, xx) = reproject(la, lb, pa, pb, yaw, fov, step=1)
    img = np.zeros(m.shape + (3,), np.uint8)
    r = np.where(a > 0.02, b / np.maximum(a, 1e-3), 1.0)     # a, b: the masked pixels, in mask order
    k = np.clip((r - 1) * 2, -1, 1)
    img[..., 0][m] = (np.clip(k, 0, 1) * 255).astype(np.uint8)       # red: brighter in B
    img[..., 2][m] = (np.clip(-k, 0, 1) * 255).astype(np.uint8)      # blue: darker in B
    img[..., 1][m] = (np.minimum(a, 1) * 90).astype(np.uint8)         # green: scene structure
    Image.fromarray(img).resize((960, 540)).save(path)


def calibrate_fov(e):
    """FOV that best aligns the original-look shots (the original lighting is world-space by construction)."""
    best = None
    for fov in np.arange(84.0, 96.5, 1.0):
        errs = []
        for name, (loc, yaw) in POSES.items():
            la = luma(e['shots'][f'{name}_p0'])
            lb = luma(e['shots'][f'{name}_p-3000'])
            s = stability(la, lb, 0, -3000, yaw, fov)
            if s:
                errs.append(s['mean_abs_diff'])
        err = float(np.mean(errs))
        if best is None or err < best[1]:
            best = (float(fov), err)
    return best


def analyse(args):
    SCRATCH.mkdir(parents=True, exist_ok=True)
    runs = {p.stem.split('lighting-', 1)[1]: json.loads(p.read_text()) for p in sorted(OUT.glob('lighting-*.json')) if 'stability' not in p.name}
    fov, err = calibrate_fov(runs['original']) if 'original' in runs else (90.0, None)
    print(f'calibrated FOV {fov} (mean abs diff {err})')
    table = {'fov': fov, 'conditions': {}}
    for cond, e in runs.items():
        rows = {}
        for name, (loc, yaw) in POSES.items():
            base = luma(e['shots'][f'{name}_p0'])
            for p in PITCHES[1:]:
                lb = luma(e['shots'][f'{name}_p{p}'])
                s = stability(base, lb, 0, p, yaw, fov)
                rows[f'{name} 0->{p}'] = s
                if s and args.maps:
                    diff_map(base, lb, 0, p, yaw, SCRATCH / f'diff-{cond}-{name}-{p}.png', fov)
        table['conditions'][cond] = rows
        med = [r['median_ratio'] for r in rows.values() if r]
        off = [r['share_off_10pct'] for r in rows.values() if r]
        print(f'{cond:12s} median ratio min {min(med):.3f} max {max(med):.3f}  share >10% off: mean {np.mean(off):.3f} max {max(off):.3f}')
        for k_, r in rows.items():
            if r:
                print(f'    {k_:22s} ratio {r["median_ratio"]:.3f}  >10% {r["share_off_10pct"]:.3f}  >25% {r["share_off_25pct"]:.3f}  mad {r["mean_abs_diff"]:.4f}')
    (OUT / 'lighting-stability.json').write_text(json.dumps(table, indent=1), encoding='utf-8')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['sweep', 'analyse'])
    ap.add_argument('--only', nargs='*')
    ap.add_argument('--maps', action='store_true')
    a = ap.parse_args()
    globals()[a.cmd](a)


if __name__ == '__main__':
    main()
