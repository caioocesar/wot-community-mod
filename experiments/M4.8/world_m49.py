"""M4.9 preparation: the world as the player sees it (CoopTest=m49world) - from the courtyard's centre the sky overhead, the
horizon in four directions and the floor; then six views from the path nodes farthest apart in the level, looking up and
outwards - each as the current look and the original (F7). Pairs -> private/m4_8/world/ -> the wot-m4.8 gallery.

    python world_m49.py run | make
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.6.1'))
import m461lib as L  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_8/world')
VIEWS = ['sky-north', 'sky-south', 'horizon-east', 'horizon-north', 'horizon-west', 'horizon-south', 'floor'] + [f'far{i}' for i in range(6)] + [f'open-{i}' for i in range(4)] + ['open-up']


def run():
    print(L.run('m49-world', 'm49world', 'saidar', 110, '?FirstWave=300', timeout=200), flush=True)


def make():
    OUT.mkdir(parents=True, exist_ok=True)
    d = L.latest('m49-world')
    p = L.pairs(d)
    t = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
    where = dict(re.findall(r'm49 far view (\d) at (\S+)', t))
    made = []
    for v in VIEWS:
        a, b = p.get(f'world-{v}-now'), p.get(f'world-{v}-1999')
        if not a:
            continue
        ims = [Image.open(x).convert('RGB').resize((960, 540), Image.LANCZOS) for x in (a, b) if x]
        c = Image.new('RGB', (960 * len(ims), 540 + 22), (10, 10, 10))
        dr = ImageDraw.Draw(c)
        for i, (im, lab) in enumerate(zip(ims, ('now (M4.8 build)', 'original look (F7, 1999)'))):
            c.paste(im, (960 * i, 22))
            dr.text((960 * i + 6, 4), f'{v}: {lab}', fill=(235, 230, 220))
        c.save(OUT / f'{v}.jpg', quality=86)
        made.append(v)
    (OUT / 'world.json').write_text(json.dumps({'evidence': str(d), 'views': made, 'far_at': where}, indent=1), encoding='utf-8')
    print(made)
    import gallery_m48
    gallery_m48.main()


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'make'])
    run() if ap.parse_args().cmd == 'run' else make()
