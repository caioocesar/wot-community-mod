"""M4.7.1 motion evidence (CoopTest=m471seq): every weave cast once with a burst of screenshots through its whole life, first
then third person, both Sources. Output per burst: an animated WebP (timed by the real frame times - the dashboard plays it)
and a strip of the frames with their times; then the dashboard gallery is regenerated.

    python motion_m471.py run [--only saidin] | make
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'M4.6.1'))
import m461lib as L  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_7_1/motion')
WAVE = '?FirstWave=4?SpawnMin=700?SpawnMax=1400?Difficulty=0'


def run(only):
    for src in ('saidin', 'saidar'):
        if not only or src in only:
            print(src, L.run(f'm471-seq-{src}', 'm471seq', src, 92, WAVE, timeout=220), flush=True)


def bursts(d: Path) -> dict[str, list[tuple[int, Path]]]:
    log = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
    times = {m.group(1): int(m.group(2)) for m in re.finditer(r'm461 shot (\S+) dt=(\d+)ms', log)}
    out: dict[str, list[tuple[int, Path]]] = {}
    for tag, shot in L.pairs(d).items():
        m = re.match(r'(seq-\w+-[\w-]+?)-f(\d+)$', tag)
        if m:
            out.setdefault(m.group(1), []).append((times.get(tag, 0), shot))
    return {k: sorted(v) for k, v in out.items()}


def make():
    OUT.mkdir(parents=True, exist_ok=True)
    res = {}
    for src in ('saidin', 'saidar'):
        d = L.latest(f'm471-seq-{src}')
        if not d:
            continue
        res[src] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'bursts': {}}
        for tag, frames in bursts(d).items():
            w, h = 640, 360
            ims = [Image.open(p).convert('RGB').resize((w, h), Image.LANCZOS) for _, p in frames]
            durs = [max(40, (frames[i + 1][0] - frames[i][0]) if i + 1 < len(frames) else 400) for i in range(len(frames))]
            name = f'{src}-{tag}'
            ims[0].save(OUT / f'{name}.webp', save_all=True, append_images=ims[1:], duration=durs, loop=0, quality=80, method=4)
            cols = 6
            rows = (len(ims) + cols - 1) // cols
            sw, sh = 400, 225
            strip = Image.new('RGB', (cols * sw, rows * (sh + 18)), (10, 10, 10))
            dr = ImageDraw.Draw(strip)
            for i, (im, (t, _)) in enumerate(zip(ims, frames)):
                x, y = (i % cols) * sw, (i // cols) * (sh + 18)
                strip.paste(im.resize((sw, sh), Image.LANCZOS), (x, y + 18))
                dr.text((x + 4, y + 3), f'{tag} +{t} ms', fill=(230, 225, 210))
            strip.save(OUT / f'{name}-strip.jpg', quality=85)
            res[src]['bursts'][tag] = {'frames': len(frames), 'ms': [t for t, _ in frames]}
    (OUT / 'motion.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print({k: (len(v['bursts']), v['script_errors']) for k, v in res.items()})
    import gallery_m471
    gallery_m471.main()


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'make'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else make()
