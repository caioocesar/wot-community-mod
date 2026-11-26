"""M4.8 silk threads (AssetPipeline ADR-161) against the M4.7.1 organic ones, in play: every weave cast once with a burst of
screenshots through its whole life (CoopTest=m471seq: first then third person), both Sources, once per look - the look picked
the way the player picks it (F4; CoopHUD.bOrganicStrandsV1 in WoTCoopUser.ini). Bursts -> animated WebP (real frame times,
normal game speed) + strips; then the wot-m4.8 gallery.

    python silk_m48.py run [--only silk organic] | make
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
sys.path.insert(0, str(HERE.parent / 'M4.6'))
import m461lib as L  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_8/silk')
WAVE = '?FirstWave=4?SpawnMin=700?SpawnMax=1400?Difficulty=0'
LOOKS = {'silk': 'False', 'organic': 'True'}      # bOrganicStrandsV1


def run(only):
    from mouse_m46 import ini_keys
    from wotlab.workcopy import WorkCopy
    wc = WorkCopy()
    for look, v1 in LOOKS.items():
        if only and look not in only:
            continue
        with ini_keys(wc, {('WoTCoopUser.ini', 'WoTCoop.CoopHUD', 'bOrganicStrandsV1'): v1,
                           ('WoTCoopUser.ini', 'WoTCoop.CoopHUD', 'bClassicStrands'): 'False'}):
            for src in ('saidin', 'saidar'):
                print(look, src, L.run(f'm48-{look}-{src}', 'm471seq', src, 92, WAVE, timeout=220), flush=True)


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
    for look in LOOKS:
        for src in ('saidin', 'saidar'):
            d = L.latest(f'm48-{look}-{src}')
            if not d:
                continue
            key = f'{look}-{src}'
            t = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
            res[key] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'bursts': {},
                        'strand_stats': re.findall(r'strands drawn: (.*)', t)[:2]}
            for tag, frames in bursts(d).items():
                w, h = 640, 360
                ims = [Image.open(p).convert('RGB').resize((w, h), Image.LANCZOS) for _, p in frames]
                durs = [max(40, (frames[i + 1][0] - frames[i][0]) if i + 1 < len(frames) else 400) for i in range(len(frames))]
                name = f'{key}-{tag}'
                ims[0].save(OUT / f'{name}.webp', save_all=True, append_images=ims[1:], duration=durs, loop=0, quality=80, method=4)
                cols, sw, sh = 6, 400, 225
                rows = (len(ims) + cols - 1) // cols
                strip = Image.new('RGB', (cols * sw, rows * (sh + 18)), (10, 10, 10))
                dr = ImageDraw.Draw(strip)
                for i, (im, (tm, _)) in enumerate(zip(ims, frames)):
                    x, y = (i % cols) * sw, (i // cols) * (sh + 18)
                    strip.paste(im.resize((sw, sh), Image.LANCZOS), (x, y + 18))
                    dr.text((x + 4, y + 3), f'{look} {tag} +{tm} ms', fill=(230, 225, 210))
                strip.save(OUT / f'{name}-strip.jpg', quality=85)
                res[key]['bursts'][tag] = len(frames)
    (OUT / 'silk.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print({k: (len(v['bursts']), v['script_errors']) for k, v in res.items()})
    import gallery_m48
    gallery_m48.main()


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'make'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else make()
