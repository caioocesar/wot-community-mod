"""M4.5 Track E: the next most visible stone materials of the waves' route (M4.4 coverage measurement,
private/m4_4/route-cover.json): a second block wall and the window stone (~2 % of the route views each),
built with the unchanged identity-first pipeline (original low/mid frequencies kept, CC0 Poly Haven rock
scans add grain and relief). The metal grille (1 %) is left out: rock scans do not suit metal.

    python remaster_m45.py extract     # originals -> private (never Git, never viewed by the agent)
    python remaster_m45.py build       # HD albedo + normal maps + descriptors
    python remaster_m45.py install     # into the working copy's HDTextures (next to the M4/M4.4 sets)
    python remaster_m45.py captures    # route cameras: original look / M4.4 sets / M4.5 (owner's co-op settings)
Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.4-remaster'))
sys.path.insert(0, str(HERE))
import route_m44 as r  # noqa: E402

rm = r.rm
PRIVATE = (CACHE_DIR / 'private/m4_5/remaster')
SET = {
    'MordethT.SurfaceWall.BlokWall4041v02': ('second block wall', dict(r.C2, stone_tilt=0.6, chip=0.5), 1.25),
    'MordethT.DetailArchitect.StonWind4334': ('window stone', r.CARVED, 1.15),
}


def _use():
    rm.PRIVATE = PRIVATE
    rm.SET = SET


def captures(a):
    """The six route cameras of M4.4 in three states. 'm44' moves this milestone's files out of the
    working copy's HDTextures for the run and moves them back afterwards (also when the run fails)."""
    import json
    import shutil
    import lighting_a45 as la
    from wotlab.workcopy import WorkCopy
    hd = WorkCopy().path('HDTextures')
    mine = [hd / f.name for f in (PRIVATE / 'HDTextures').iterdir()]
    out = {}
    conds = {'original': la.CONDITIONS['original'], 'm44': la.OWNER, 'm45': la.OWNER}
    for name, ini in conds.items():
        if a.only and name not in a.only:
            continue
        parked = PRIVATE / 'parked'
        moved = []
        try:
            if name == 'm44':
                parked.mkdir(parents=True, exist_ok=True)
                for f in mine:
                    if f.exists():
                        shutil.move(str(f), parked / f.name)
                        moved.append(f)
            e = la.run_valid(f'm45-route-{name}', r.ROUTE, [], ini=ini, settle=1.0)
        finally:
            for f in moved:
                shutil.move(str(parked / f.name), f)
        out[name] = e['shots']
        print(name, 'ok', flush=True)
    path = PRIVATE.parent / 'route-captures.json'
    old = json.loads(path.read_text()) if path.exists() else {}
    old.update(out)
    path.write_text(json.dumps(old, indent=1), encoding='utf-8')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['extract', 'build', 'install', 'captures'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    _use()
    if a.cmd == 'extract':
        rm.extract(a)
    elif a.cmd == 'build':
        rm.build(a)
    elif a.cmd == 'captures':
        captures(a)
    else:
        from wotlab.workcopy import WorkCopy
        rm.install(WorkCopy().path('HDTextures'))
        print('installed', len(list((PRIVATE / 'HDTextures').iterdir())), 'files')


if __name__ == '__main__':
    main()
