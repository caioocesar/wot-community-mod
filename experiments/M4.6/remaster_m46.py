"""M4.6 Track E: one more representative area of Shadar Logoth - the east quarter of Arena_05 (x ~ -5200, the
cluster of 29 path nodes, player starts and item spots 3 km east of the M4.4 route), the same identity-first
pipeline as M4.4/M4.5 (original low and mid frequencies kept; CC0 Poly Haven rock scans add grain and relief).

    python remaster_m46.py scout      # east cameras (frozen viewer), texture list -> private/m4_6/remaster
    python remaster_m46.py cover      # screen share per texture on those cameras (flat-hue overrides)
    python remaster_m46.py extract    # the chosen originals -> private (never Git, never viewed by the agent)
    python remaster_m46.py build      # HD albedo + normal maps + descriptors
    python remaster_m46.py install    # into the working copy's HDTextures (next to the earlier sets)
    python remaster_m46.py captures   # the east cameras: original look / before this set / with it
Camera positions come from the map's navigation points (CoopTest=m46nav, positions only).
Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.4-remaster'))
sys.path.insert(0, str(HERE.parent / 'M4.5'))
import route_m44 as r  # noqa: E402

c, k, rm = r.c, r.k, r.rm
OUT = (CACHE_DIR / 'private/m4_6/remaster')
PRIVATE = OUT / 'set'
SCRATCH = (CACHE_DIR / 'scratch/m46/remaster')

# yaw: 16384 = +Y (north), 49152 = -Y (south), 0 = +X (east), 32768 = -X (west); z = eye height
# cameras along the streets around the quarter's central block (a, b, e towards its centre, c, d, f along the street)
EAST = [c.step('east-a', (-5347, 3125, -1101), -600, 16989),
        c.step('east-b', (-4963, 4324, -1101), -600, 23705),
        c.step('east-c', (-5904, 5813, -1101), -600, 37581),
        c.step('east-d', (-5975, 4291, -1101), -600, 25347),
        c.step('east-e', (-4964, 5750, -1101), -600, 43734),
        c.step('east-f', (-5535, 7273, -1229), -600, 0)]

# east-cover.json (2026-10-22): the quarter already shows the M4/M4.4/M4.5 sets on most walls and floors (those
# measure 0: their HD overrides replace the flat test colour); these are the originals still visible there.
C2, CARVED = r.C2, r.CARVED
SET = {
    'NatureT.Floor.RockSand514': ('sand and rubble of the sunken planters', dict(C2, stone_tilt=0.0, chip=0.2), 1.3),
    'MordethT.SurfaceWall.StonWall4811': ('street wall', dict(C2, stone_tilt=0.5, chip=0.45), 1.25),
    'MordethT.SurfaceFloor.StonFlor4801c': ('street paving', C2, 1.3),
    'MordethT.SurfaceFloor.StonStre4801c1': ('sunken street (the M3.2 surface)', C2, 1.3),
    'MordethT.DetailArchitect.StonWind4350v3': ('window stone', CARVED, 1.15),
    'MordethT.SurfaceWall.StonWall4031v02': ('second street wall', dict(C2, stone_tilt=0.5, chip=0.4), 1.25),
    'MordethT.DetailArchitect.StonArch4359v2': ('arch stone', CARVED, 1.15),
}


def _use():
    r.ROUTE = EAST
    r.OUT = OUT
    r.SCRATCH = SCRATCH
    rm.PRIVATE = PRIVATE
    rm.SET = SET
    OUT.mkdir(parents=True, exist_ok=True)


def scout(a):
    _use()
    r.scout(a)
    shutil.move(str(OUT / 'route-scout.json'), OUT / 'east-scout.json')


def cover(a):
    _use()
    shutil.copy(OUT / 'east-scout.json', OUT / 'route-scout.json')
    try:
        r.cover(a)
        shutil.move(str(OUT / 'route-cover.json'), OUT / 'east-cover.json')
    finally:
        (OUT / 'route-scout.json').unlink(missing_ok=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['scout', 'cover', 'extract', 'build', 'install', 'captures'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    if a.cmd == 'scout':
        scout(a)
    elif a.cmd == 'cover':
        cover(a)
    elif a.cmd in ('extract', 'build'):
        _use()
        getattr(rm, a.cmd)(a)
    elif a.cmd == 'install':
        _use()
        from wotlab.workcopy import WorkCopy
        rm.install(WorkCopy().path('HDTextures'))
        print('installed', len(list((PRIVATE / 'HDTextures').iterdir())), 'files')
    else:
        captures(a)


def captures(a):
    """Original look, the build before this set (the M4.5 sets only) and with this set, at the east cameras."""
    import lighting_a45 as la
    from wotlab.workcopy import WorkCopy
    _use()
    hd = WorkCopy().path('HDTextures')
    mine = [hd / f.name for f in (PRIVATE / 'HDTextures').iterdir()] if (PRIVATE / 'HDTextures').is_dir() else []
    out = {}
    for name, ini in {'original': la.CONDITIONS['original'], 'before': la.OWNER, 'm46': la.OWNER}.items():
        if a.only and name not in a.only:
            continue
        parked, moved = OUT / 'parked', []
        try:
            if name == 'before':
                parked.mkdir(parents=True, exist_ok=True)
                for f in mine:
                    if f.exists():
                        shutil.move(str(f), parked / f.name)
                        moved.append(f)
            e = la.run_valid(f'm46-east-{name}', EAST, [], ini=ini, settle=1.0)
        finally:
            for f in moved:
                shutil.move(str(parked / f.name), f)
        out[name] = e['shots']
        print(name, 'ok', flush=True)
    path = OUT / 'east-captures.json'
    old = json.loads(path.read_text()) if path.exists() else {}
    old.update(out)
    path.write_text(json.dumps(old, indent=1), encoding='utf-8')


if __name__ == '__main__':
    main()
