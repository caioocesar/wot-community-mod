"""M4.8 Cooperative Survival 2.0 in play (CoopTest=m48waves, ?Director=1): two seeded five-wave defences that together cover every
archetype - seed 399 (Standard, Survival, Darkness, Siege, Elite) as saidin, seed 393 with Mashadar (Standard, Flanking,
Purification, Siege, Mashadar) as saidar. The channeler fights as the scripted players do and takes the first upgrade offered.

    python waves_m48.py run [--only saidin] | sheets      # sheets -> private/m4_8/ + the dashboard gallery wot-m4.8
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'M4.6.1'))
import m461lib as L  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_8')
RUNS = {'saidin': '?Seed=399', 'saidar': '?Seed=393?Mashadar=1'}
# every archetype in one defence, in order (Standard .. Mashadar), at the easy setting; the test guard keeps the scripted
# channeler alive so that all eight are reached (its heals are counted: how hard each wave pressed)
ALL = '?Director=1?Waves=8?Plan=0,1,2,3,4,5,6,7?Mashadar=1?TestGuard=1?Prep=10?FirstWave=8?Difficulty=0?SpawnMin=600?SpawnMax=2600'
BASE = '?Director=1?Waves=5?Prep=10?FirstWave=8?Difficulty=1?SpawnMin=600?SpawnMax=2600'


def run(only):
    if only and 'all' in only:
        print('all', L.run('m48-all', 'm48waves', 'saidin', 900, ALL, timeout=980), flush=True)
        return
    for src, extra in RUNS.items():
        if not only or src in only:
            print(src, L.run(f'm48-waves-{src}', 'm48waves', src, 560, BASE + extra, timeout=640), flush=True)


# balance: the same seeded five-wave defence (Standard, Survival, Siege, Purification, Elite with seed 399) at the normal
# setting, no test guard - one listen host, then 2-4 loopback clients on a dedicated server; everyone fights as the
# scripted players do
BAL = '?Director=1?Seed=399?Waves=5?Prep=10?FirstWave=8?Difficulty=1?SpawnMin=600?SpawnMax=2600'


def balance(counts):
    import os
    import subprocess
    for n in counts:
        if n == 1:
            print(1, L.run('m48-bal1', 'm48waves', 'saidin', 620, BAL, timeout=700), flush=True)
            continue
        cls = ['WOTPawns.Forsaken', 'WOTPawns.AesSedai'] * 2
        src = ['?Source=saidin', '?Source=saidar'] * 2
        cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm48-bal{n}', '--mode', 'dedicated', '--game', 'WoTCoop.CoopGame',
               '--server-packages', 'WoTCoop', '--clients', str(n), '--client-classes', *cls[:n], '--client-options', *src[:n],
               '--extra', f'?CoopTest=m48waves?TestPlayers={n}' + BAL, '--exit-after', '620', '--timeout', '720', '--coop-profile']
        env = dict(os.environ, PYTHONPATH=str(Path(__file__).resolve().parents[2] / 'tools'))
        subprocess.run(cmd, cwd=Path(__file__).resolve().parents[2], capture_output=True, text=True, env=env)
        print(n, L.latest(f'm48-bal{n}'), flush=True)


def balance_summary() -> dict:
    out = {}
    for n in (1, 2, 3, 4):
        d = L.latest(f'm48-bal{n}')
        if not d:
            continue
        log = d / ('host.log' if n == 1 else 'server.log')
        if not log.exists():
            continue        # still running
        t = log.read_text(encoding='latin-1', errors='replace')
        s = summary(d, log)
        s['players_down'] = len(re.findall(r'player down ', t))
        dmg = re.findall(r'damage summary hits-on-enemies=(\d+) dmg=(\d+) blows-on-players=(\d+) dmg=(\d+)', t)
        s['damage'] = dmg[-1] if dmg else None
        out[str(n)] = s
    return out


def summary(d: Path, log: Path | None = None) -> dict:
    t = (log or d / 'host.log').read_text(encoding='latin-1', errors='replace')
    errors = L.script_errors(d) if log is None else len(re.findall(r'Accessed None|ScriptWarning|^Critical', t, re.M))
    waves = re.findall(r'wave director wave (\d+) (.+?) budget=(\d+) cap=(\d+) groups=(\d+) sectors=(\d+) objective=(\d+)', t)
    overs = re.findall(r'wave director wave (\d+) over kind=(.+?) objective=(\d+) done=(\w+) failed=(\w+) spawned=(\d+) seconds=(\d+)', t)
    return {'evidence': str(d), 'script_errors': errors,
            'plan': (re.findall(r'wave director (?:seed=\d+|explicit) plan=(.*)', t) or [''])[0].strip(),
            'accounting': [dict(re.findall(r'([\w-]+)=(-?\d+)', a)) for a in re.findall(r'wave director accounting (wave \d+ .*)', t)],
            'elite': re.findall(r'elite (?:\S+ leads the wave health=\d+|down by \S+ type=\S+)', t),
            'waves': [dict(zip(('wave', 'kind', 'budget', 'cap', 'groups', 'sectors', 'objective'), w)) for w in waves],
            'over': [dict(zip(('wave', 'kind', 'objective', 'done', 'failed', 'spawned', 'seconds'), w)) for w in overs],
            'upgrades_taken': re.findall(r'upgrade (.+?) taken by', t),
            'rewards': re.findall(r'reward (\S+) set down', t),
            'end': (re.findall(r'm48 end phase=(\w+) waves=(\d+) kills=(\d+) upgrades=(\d+)', t) or [None])[0],
            'phases': re.findall(r'phase (\w+) wave=(\d+)', t)[-3:],
            'seal_failed': 'objective seal failed' in t, 'purified': 'objective purification done' in t,
            'pushes': len(re.findall(r'fireball blast hit|shockwave by', t))}


def sheets():
    OUT.mkdir(parents=True, exist_ok=True)
    res = {}
    for src in ('all', *RUNS):
        d = L.latest('m48-all' if src == 'all' else f'm48-waves-{src}')
        if not d:
            continue
        res[src] = summary(d)
        p = L.pairs(d)
        res[src]['shots'] = {k: str(v) for k, v in p.items()}
        for w in range(1, 9):
            items = [(f'{src} {k}', p[k]) for k in (f'm48-warn-{w}', f'm48-wave{w}-start', f'm48-wave{w}-mid') if k in p]
            if f'm48-upgrade-{w}' in p:
                L.sheet([(f'{src} upgrade screen after wave {w}', p[f'm48-upgrade-{w}'])], OUT / f'{src}-upgrade{w}.jpg', cols=1, w=960)
            if items:
                L.sheet(items, OUT / f'{src}-wave{w}.jpg', cols=3, w=640)
        if 'm48-end' in p:
            L.sheet([(f'{src} end', p['m48-end'])], OUT / f'{src}-end.jpg', cols=1, w=960)
    res['balance'] = balance_summary()
    for n, b in res['balance'].items():
        if not (Path(b['evidence']) / 'host.log').exists():
            continue        # multiplayer: the clients take the screenshots (no host log to pair them with)
        p = L.pairs(Path(b['evidence']))
        items = [(f'{n} players {k}', p[k]) for k in ('m48-wave3-mid', 'm48-wave5-mid', 'm48-end') if k in p]
        if items:
            L.sheet(items, OUT / f'bal{n}.jpg', cols=3, w=640)
    (OUT / 'waves.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    for k, v in res.items():
        if k == 'balance':
            for n, b in v.items():
                print('balance', n, 'end', b['end'], 'down', b['players_down'], 'damage', b['damage'], 'errors', b['script_errors'])
            continue
        print(k, v['plan'], 'errors', v['script_errors'], 'end', v['end'], 'rewards', v['rewards'], 'upgrades', v['upgrades_taken'])
        for o in v['over']:
            print('   ', o)
    import gallery_m48     # the dashboard gallery follows every capture set
    gallery_m48.main()


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'sheets', 'balance'])
    ap.add_argument('--only', nargs='*')
    ap.add_argument('--players', nargs='*', type=int, default=[1, 2, 3, 4])
    a = ap.parse_args()
    if a.cmd == 'run':
        run(a.only)
    elif a.cmd == 'balance':
        balance(a.players)
    else:
        sheets()
