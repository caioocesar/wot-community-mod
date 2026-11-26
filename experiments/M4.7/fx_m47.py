"""M4.7 glow and distortion in real play (CoopTest=m47fx): Fire Stream, Air Lance, Earth Shockwave with the local glow and
distortion on, then off (next cast), first and third person.

    python fx_m47.py run [--only saidin]
    python fx_m47.py sheets        # -> private/m4_7/fx/
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'M4.6.1'))
import m461lib as L  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_7/fx')


def run(only):
    for src in ('saidin', 'saidar'):
        if only and src not in only:
            continue
        print(src, L.run(f'm47-fx-{src}', 'm47fx', src, 42, '?FirstWave=4?SpawnMin=700?SpawnMax=1400?Difficulty=0'), flush=True)


def sheets():
    OUT.mkdir(parents=True, exist_ok=True)
    res = {}
    for src in ('saidin', 'saidar'):
        d = L.latest(f'm47-fx-{src}')
        if not d:
            continue
        p = L.pairs(d)
        res[src] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'shots': {k: str(v) for k, v in p.items()}}
        for view in ('fp', 'tp'):
            for w in ('fire', 'lance', 'shock'):
                for st in ('a', 'b'):
                    a, b = p.get(f'{view}-{w}-off-{st}'), p.get(f'{view}-{w}-on-{st}')
                    if a and b:
                        L.side_by_side(a, b, (f'{src} {view} {w}: glow + distortion OFF (M4.6.1)', f'{src} {view} {w}: glow + distortion ON (M4.7)'),
                                       OUT / f'fx-{src}-{view}-{w}-{st}.jpg')
    (OUT / 'fx.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print({k: (len(v['shots']), v['script_errors']) for k, v in res.items()})


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'sheets'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else sheets()
