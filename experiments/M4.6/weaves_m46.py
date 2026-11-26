"""M4.6 Track C: the upgraded weaves in real play (CoopTest=m46weaves, courtyard, the first wave coming).

    python weaves_m46.py run [--only saidin-new ...]   # sessions: saidin/saidar x new/classic (M4.5 look, F3)
    python weaves_m46.py sheets                        # tagged contact sheets + new-vs-M4.5 pairs
                                                       # -> private/m4_6/weaves/
The screenshots of a session are matched to the stages its log announces (cast <tag> shots a b c / shot <tag>).
Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
EV = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4_6/weaves')
RUNS = {'saidin-new': ('saidin', 'WOTPawns.Forsaken', 'm46weaves'),
        'saidar-new': ('saidar', 'WOTPawns.AesSedai', 'm46weaves'),
        'saidin-classic': ('saidin', 'WOTPawns.Forsaken', 'm46weaves-classic'),
        'saidar-classic': ('saidar', 'WOTPawns.AesSedai', 'm46weaves-classic')}
STAGE = {0: 'a', 1: 'b', 2: 'c'}


def run(only):
    env = dict(os.environ, PYTHONPATH=str(HERE.parents[1] / 'tools'))
    for name, (src, cls, plan) in RUNS.items():
        if only and name not in only:
            continue
        cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm46-weaves-{name}', '--mode', 'listen', '--clients', '0',
               '--game', 'WoTCoop.CoopGame', '--server-packages', 'WoTCoop', '--host-class', cls,
               '--extra', f'?CoopTest={plan}?TestPlayers=1?Source={src}?Waves=1?FirstWave=4?SpawnMin=700?SpawnMax=1400?Difficulty=0',
               '--exit-after', '46', '--timeout', '130', '--coop-profile']
        subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True, env=env)
        print(name, 'done', flush=True)


def tags_of(log: str) -> list[str]:
    tags = []
    for line in log.splitlines():
        m = re.search(r'm46weaves cast (\S+) shots ([\d.]+) ([\d.]+) ([\d.]+)', line)
        if m:
            for i, v in enumerate(m.groups()[1:]):
                if float(v) > 0:
                    tags.append(f'{m.group(1)}-{STAGE[i]}')
            continue
        m = re.search(r'm46weaves shot (\S+)', line)
        if m:
            tags.append(m.group(1))
    return tags


def session(name: str):
    runs = sorted(EV.glob(f'*-m46-weaves-{name}'))
    if not runs:
        return None
    d = runs[-1]
    log = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
    shots = sorted(d.glob('*.png'))
    tags = tags_of(log)
    if len(tags) != len(shots):
        print(name, f'{len(shots)} shots for {len(tags)} tags - pairing by order up to the shorter list')
    return d, dict(zip(tags, shots))


def sheet(name, pairs, path, cols=4, w=480):
    h = w * 9 // 16
    items = list(pairs.items())
    rows = (len(items) + cols - 1) // cols
    img = Image.new('RGB', (cols * w, rows * (h + 22)), (10, 10, 10))
    dr = ImageDraw.Draw(img)
    for i, (tag, f) in enumerate(items):
        x, y = (i % cols) * w, (i // cols) * (h + 22)
        img.paste(Image.open(f).convert('RGB').resize((w, h)), (x, y + 22))
        dr.text((x + 6, y + 5), f'{name}  {tag}', fill=(235, 228, 215))
    img.save(path, quality=88)


def sheets():
    OUT.mkdir(parents=True, exist_ok=True)
    index = {}
    for name in RUNS:
        s = session(name)
        if not s:
            continue
        d, pairs = s
        sheet(name, pairs, OUT / f'weaves-{name}.jpg')
        index[name] = {'evidence': str(d), 'shots': {k: str(v) for k, v in pairs.items()}}
    # new vs M4.5 for the same tag (same moment of the same script)
    for src in ('saidin', 'saidar'):
        a, b = index.get(f'{src}-classic'), index.get(f'{src}-new')
        if not (a and b):
            continue
        common = [t for t in b['shots'] if t in a['shots']]
        W, H = 640, 360
        img = Image.new('RGB', (2 * W, len(common) * (H + 22)), (10, 10, 10))
        dr = ImageDraw.Draw(img)
        for i, t in enumerate(common):
            for c, look in enumerate((a, b)):
                img.paste(Image.open(look['shots'][t]).convert('RGB').resize((W, H)), (c * W, i * (H + 22) + 22))
                dr.text((c * W + 6, i * (H + 22) + 5), f'{src} {t}  {"M4.5 (F3 previous)" if c == 0 else "M4.6 (new)"}', fill=(235, 228, 215))
        img.save(OUT / f'compare-{src}.jpg', quality=86)
    (OUT / 'weaves.json').write_text(json.dumps(index, indent=1), encoding='utf-8')
    print(json.dumps({k: len(v['shots']) for k, v in index.items()}))


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'sheets'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else sheets()
