"""M4.7.1 captures: organic threads, the new Fire Stream, the Fireball, hit reactions (CoopTest=m471fx), and a fixed rig
(CoopTest=m471rig: filaments on/off, flame volumes high/low/off).

    python fx_m471.py rig | fx [--only saidin] | sheets     # sheets -> private/m4_7_1/
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'M4.6.1'))
import m461lib as L  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_7_1')
WAVE = '?FirstWave=4?SpawnMin=700?SpawnMax=1400?Difficulty=0'


def rig(only):
    for src in ('saidar',):        # the rig shows both Sources side by side
        if not only or src in only:
            print(src, L.run(f'm471-rig-{src}', 'm471rig', src, 19), flush=True)


def fx(only):
    for src in ('saidin', 'saidar'):
        if not only or src in only:
            print(src, L.run(f'm471-fx-{src}', 'm471fx', src, 58, WAVE, timeout=200), flush=True)


def sheets():
    res = {}
    for src in ('saidin', 'saidar'):
        d = L.latest(f'm471-rig-{src}')
        if d:
            p = L.pairs(d)
            items = [(f'rig: {k} (left saidin, right saidar)' if k != 'rig-nofil' else 'rig: filaments off', p[k])
                     for k in ('rig-sources', 'rig-nofil') if k in p]
            if items:
                L.sheet(items, OUT / 'rig' / 'rig-sources.jpg', cols=2, w=960)
            items = [(f'motion {st} (+0.2 s each): left saidin, right saidar', p[f'rig-motion-{st}']) for st in 'abc' if f'rig-motion-{st}' in p]
            if items:
                L.sheet(items, OUT / 'rig' / 'rig-motion.jpg', cols=3, w=640)
            items = [(f'flames {k[-1]}', p[k]) for k in ('rig-flames2', 'rig-flames1', 'rig-flames0') if k in p]
            if items:
                L.sheet(items, OUT / 'rig' / 'rig-flames.jpg', cols=3, w=640)
            res[f'rig-{src}'] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'shots': {k: str(v) for k, v in p.items()}}
        d = L.latest(f'm471-fx-{src}')
        if not d:
            continue
        p = L.pairs(d)
        res[f'fx-{src}'] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'shots': {k: str(v) for k, v in p.items()}}
        for view in ('fp', 'tp'):
            for w in ('stream', 'stream-end', 'fireball', 'lance', 'shock', 'shield', 'bind', 'ward', 'lance-classic', 'stream-noflames'):
                items = [(f'{src} {view} {w} {st}', p[f'{view}-{w}-{st}']) for st in 'abc' if f'{view}-{w}-{st}' in p]
                if items:
                    L.sheet(items, OUT / 'fx' / f'{src}-{view}-{w}.jpg', cols=3, w=640)
        items = [(f'{src} embrace {st}', p[f'embrace-{st}']) for st in 'ab' if f'embrace-{st}' in p]
        if items:
            L.sheet(items, OUT / 'fx' / f'{src}-embrace.jpg', cols=2, w=960)
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'captures.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print({k: (len(v['shots']), v['script_errors']) for k, v in res.items()})
    import gallery_m471    # the dashboard gallery follows every capture set (it re-reads gallery.json on each request)
    gallery_m471.main()


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['rig', 'fx', 'sheets'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    {'rig': lambda: rig(a.only), 'fx': lambda: fx(a.only), 'sheets': sheets}[a.cmd]()
