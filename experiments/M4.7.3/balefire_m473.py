"""M4.7.3 Balefire in play.

    python balefire_m473.py solo | mp | report     # report -> private/m4_7_3/ + the dashboard gallery wot-m4.7.3
solo: CoopTest=m473solo (first wave coming; GPU timestamps on): /cast balefire with the Source released, the beam swept over the
      Shadowspawn, /stop, third person /cast fogodevastador until the Power runs out; bursts of screenshots -> animated WebP.
mp:   CoopTest=m473mp, dedicated server + 4 loopback clients: two at once, /stop balefire, death and disconnect while channelling.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import datetime as dt
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.6.1'))
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
sys.path.insert(0, str(HERE.parent / 'M4.7.1'))
import m461lib as L  # noqa: E402
import gallery_m41 as g  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_7_3')


def bursts(d: Path) -> dict[str, list[tuple[int, Path]]]:
    log = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
    times = {m.group(1): int(m.group(2)) for m in re.finditer(r'm461 shot (\S+) dt=(\d+)ms', log)}
    out: dict[str, list[tuple[int, Path]]] = {}
    for tag, shot in L.pairs(d).items():
        m = re.match(r'(bf-[\w-]+?)-f(\d+)$', tag)
        if m:
            out.setdefault(m.group(1), []).append((times.get(tag, 0), shot))
    return {k: sorted(v) for k, v in out.items()}


def solo():
    print(L.run('m473-solo', 'm473solo', 'saidin', 36, '?Waves=3?FirstWave=3?SpawnMin=900?SpawnMax=1800?Difficulty=0',
                env_extra={'WOT_GPU_TIMING': '1', 'WOT_GPU_TIMING_EVERY': '6'}, timeout=160), flush=True)


def boss():
    print(L.run('m473-boss', 'm473boss', 'saidin', 44, '?Director=1?Plan=2?Prep=4?Waves=1?Difficulty=0?SpawnMin=500?SpawnMax=1400', timeout=170), flush=True)


def mp():
    cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', 'm473-mp', '--mode', 'dedicated', '--game', 'WoTCoop.CoopGame',
           '--server-packages', 'WoTCoop', '--clients', '4',
           '--client-classes', 'WOTPawns.AesSedai', 'WOTPawns.AesSedai', 'WOTPawns.Forsaken', 'WOTPawns.Forsaken',
           '--client-options', '?Source=saidar', '?Source=saidar', '?Source=saidin', '?Source=saidin',
           '--extra', '?CoopTest=m473mp?FirstWave=2?SpawnMin=600?SpawnMax=1600', '--exit-after', '52', '--timeout', '160', '--coop-profile']
    env = dict(os.environ, PYTHONPATH=str(HERE.parents[1] / 'tools'))
    subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True, env=env)
    print(L.latest('m473-mp'), flush=True)


def reg():
    """M4.8 regressions: /release and joining another channeler's circle end the beam (dedicated + 2 clients)."""
    cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', 'm473-reg', '--mode', 'dedicated', '--game', 'WoTCoop.CoopGame',
           '--server-packages', 'WoTCoop', '--clients', '2', '--client-classes', 'WOTPawns.Forsaken', 'WOTPawns.AesSedai',
           '--client-options', '?Source=saidin', '?Source=saidar',
           '--extra', '?CoopTest=m473reg?TestPlayers=2?FirstWave=2?SpawnMin=600?SpawnMax=1600', '--exit-after', '34', '--timeout', '120', '--coop-profile']
    env = dict(os.environ, PYTHONPATH=str(HERE.parents[1] / 'tools'))
    subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True, env=env)
    print(L.latest('m473-reg'), flush=True)


def mash():
    """M4.8: a Mashadar Event with the director - the beam through Mashadar (immune), then over the Shadowspawn (accounting)."""
    print(L.run('m473-mash', 'm473mash', 'saidin', 90, '?Director=1?Plan=7?Waves=1?Mashadar=1?TestGuard=1?Prep=4?Difficulty=0?SpawnMin=500?SpawnMax=1400',
                timeout=150), flush=True)


def report():
    OUT.mkdir(parents=True, exist_ok=True)
    res = {}
    d = L.latest('m473-solo')
    if d:
        t = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
        res['solo'] = {'evidence': str(d), 'script_errors': L.script_errors(d),
                       'starts': re.findall(r'balefire by \S+ starts (.*)', t), 'ends': re.findall(r'balefire by \S+ ends \((.*?)\) (.*)', t),
                       'state': re.findall(r'm473 (state before|after stop|end) (.*)', t), 'embraced': len(re.findall(r'Host embraces the Source', t)),
                       'kills': re.findall(r'kills=(\d+)', t)[-1:] if re.findall(r'kills=(\d+)', t) else [],
                       'gpu_fx': re.findall(r'exit gpu-fx (.*)', t), 'gpu_span': re.findall(r'exit gpu-span (.*)', t),
                       'frames': re.findall(r'exit frames=\d+ avg=([\d.]+)ms \(([\d.]+) fps\) p50=([\d.]+)ms p95=([\d.]+)ms p99=([\d.]+)ms max=([\d.]+)ms', t)}
        res['solo']['bursts'] = {}
        for tag, frames in bursts(d).items():
            w, h = 640, 360
            ims = [Image.open(p).convert('RGB').resize((w, h), Image.LANCZOS) for _, p in frames]
            durs = [max(40, (frames[i + 1][0] - frames[i][0]) if i + 1 < len(frames) else 400) for i in range(len(frames))]
            ims[0].save(OUT / f'{tag}.webp', save_all=True, append_images=ims[1:], duration=durs, loop=0, quality=80, method=4)
            cols, sw, sh = 6, 400, 225
            rows = (len(ims) + cols - 1) // cols
            strip = Image.new('RGB', (cols * sw, rows * (sh + 18)), (10, 10, 10))
            dr = ImageDraw.Draw(strip)
            for i, (im, (tm, _)) in enumerate(zip(ims, frames)):
                x, y = (i % cols) * sw, (i // cols) * (sh + 18)
                strip.paste(im.resize((sw, sh), Image.LANCZOS), (x, y + 18))
                dr.text((x + 4, y + 3), f'{tag} +{tm} ms', fill=(230, 225, 210))
            strip.save(OUT / f'{tag}-strip.jpg', quality=85)
            res['solo']['bursts'][tag] = len(frames)
    d = L.latest('m473-boss')
    if d:
        t = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
        res['boss'] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'plan': re.findall(r'wave director seed=\d+ plan=(.*)', t)[:1],
                       'health': re.findall(r'm473 boss (\S+) health=(-?\d+)', t), 'down': re.findall(r'enemy down (\S+) by \S+ type=(\w+)', t),
                       'ends': re.findall(r'balefire by \S+ ends \((.*?)\) (.*)', t)}
    d = L.latest('m473-mp')
    if d:
        srv = (d / 'server.log').read_text(encoding='latin-1', errors='replace')
        res['mp'] = {'evidence': str(d), 'server_errors': len(re.findall(r'Accessed None|ScriptWarning', srv)),
                     'starts': re.findall(r'balefire by (\S+) starts', srv), 'ends': re.findall(r'balefire by (\S+) ends \((.*?)\)', srv),
                     'unmade_kills': re.findall(r'enemy down (\S+) by (\S+) type=Balefire', srv),
                     'logout': re.findall(r'Logout (\S+)', srv), 'clients': {}}
        for f in sorted(d.glob('client*.log')):
            t = f.read_text(encoding='latin-1', errors='replace')
            res['mp']['clients'][f.stem] = {'errors': len(re.findall(r'Accessed None|ScriptWarning', t)),
                                             'beam_volumes': len(re.findall(r'flames drawn: \d+ volume\(s\), first kind=3', t)),
                                             'seen': sorted(set(re.findall(r'balefire seen caster=(\(not relevant\)|\S+)', t))),
                                             'summary': re.findall(r'm473 client (.*)', t)}
    (OUT / 'balefire.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print(json.dumps(res, indent=1)[:5000])
    gallery(res)


def gallery(res):
    g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.7.3')
    g.IMG = g.OUT / 'img'
    g.IMG.mkdir(parents=True, exist_ok=True)
    caps = {'bf-fp-start': 'First person: /cast balefire with the Source released - the Source taken, threads drawn into a line, the beam born from the hand',
            'bf-fp-sustain': 'First person: the beam held and swept over the Shadowspawn - struck, they flash white and are gone',
            'bf-fp-stop': 'First person: /stop - the beam dies away',
            'bf-tp-start': 'Third person: /cast fogodevastador',
            'bf-tp-sustain': 'Third person: sustained, sweeping; it ends by itself when the Power runs out',
            'bf-side': 'From the side (a fixed test camera): the whole beam from the hand to where it strikes, swept over the Shadowspawn'}
    items = []
    for tag, cap in caps.items():
        a = OUT / f'{tag}.webp'
        if a.exists():
            shutil.copyfile(a, g.IMG / a.name)
            full = f'img/{a.name}'
            st = OUT / f'{tag}-strip.jpg'
            if st.exists():
                shutil.copyfile(st, g.IMG / st.name)
                full = f'img/{st.name}'
            items.append({'file': f'img/{a.name}', 'full': full, 'caption': cap + ' (animated, real frame times; open for the strip)',
                          'labels': ['M4.7.3', 'Balefire', 'motion']})
    secs = [{'title': '1. Balefire / Fogo Devastador (command-only)',
             'text': 'A thin continuous beam of white liquid fire (procedural flame volume, AssetPipeline profile beam_shared_liquid_energy_v001), '
                     'formation threads with the Source\'s own motion, a cold light where it strikes; struck Shadowspawn flash white and are '
                     'gone. Power drains every tick. PENDING_OWNER_REVIEW.', 'items': items}] if items else []
    so, bo, mp = res.get('solo', {}), res.get('boss', {}), res.get('mp', {})
    lines = []
    if so:
        lines.append(f"Solo: starts {len(so.get('starts', []))}, ends {[e[0] for e in so.get('ends', [])]}, script errors {so.get('script_errors')}; "
                     f"GPU effects pass {(so.get('gpu_fx') or ['-'])[-1]}.")
    if bo:
        hp = [h for _, h in bo.get('health', [])]
        lines.append(f"Boss rule (the Elite Myrddraal): health while burnt {' > '.join(dict.fromkeys(hp))}; down {bo.get('down')}; ends {[e[0] for e in bo.get('ends', [])]}.")
    if mp:
        lines.append(f"4 players (dedicated): starts {mp.get('starts')}, ends {mp.get('ends')}, unmade {len(mp.get('unmade_kills', []))}, "
                     f"server errors {mp.get('server_errors')}; each client drew its own beam and the others' (named when that caster was in view, '(not relevant)' when only the beam's own replicated origin and aim were known): "
                     + '; '.join(f"{k}: {v.get('seen')}" for k, v in mp.get('clients', {}).items()) + '.')
    if lines:
        secs.append({'title': '2. Rules checked in play (logs)', 'text': ' '.join(lines), 'items': []})
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.7.3', 'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.7.3 (Balefire / Fogo Devastador)',
                'subtitle': 'In-game, WoTD3D11Drv, invisible desktop; updated after every capture set.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': secs}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print('gallery', len(items))


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['solo', 'boss', 'mp', 'reg', 'mash', 'report'])
    a = ap.parse_args()
    {'solo': solo, 'boss': boss, 'mp': mp, 'reg': reg, 'mash': mash, 'report': report}[a.cmd]()
