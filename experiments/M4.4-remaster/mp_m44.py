"""M4.2-M4.4 multiplayer regression (dedicated server + 4 loopback clients, co-op profile): the new
Light Orb scenario plus a subset of the M4 scenarios on the final build (weaves, respawn, lobby, vfx2).

    python mp_m44.py run [--only orb ...]
    python mp_m44.py summary     # -> private m4_4/mp-campaign.json
Loopback only: nothing here proves LAN or Internet play.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
import mp_m41 as base  # noqa: E402

SCEN = {k: base.SCEN[k] for k in ('weaves', 'respawn', 'lobby', 'vfx2')}
SCEN['orb'] = (48, '?CoopTest=orb?Waves=1?FirstWave=300')
OUT = (CACHE_DIR / 'private/m4_4')
PATTERNS = {'server': dict(base.PATTERNS['server'], orbs=r'light orb by .* for', orb_ends=r'light orb by .* ends',
                           orb_max=r'max-per-player=([2-9])', no_weave=r'has no weave'),
            'client': dict(base.PATTERNS['client'], orb_fx=r'fx light orb formed', orb_unravel=r'fx light orb unravels')}


def run(only):
    for name, (exit_after, extra) in SCEN.items():
        if only and name not in only:
            continue
        cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm44-mp-{name}', '--mode', 'dedicated',
               '--game', 'WoTCoop.CoopGame', '--server-packages', 'WoTCoop', '--clients', '4',
               '--client-classes', 'WOTPawns.AesSedai', 'WOTPawns.AesSedai', 'WOTPawns.Forsaken', 'WOTPawns.Forsaken',
               '--client-options', '?Source=saidar', '?Source=saidar', '?Source=saidin', '?Source=saidin',
               '--extra', extra, '--exit-after', str(exit_after), '--timeout', str(exit_after + 70), '--coop-profile']
        print('running', name, flush=True)
        subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True)


def summary():
    ev = (CACHE_DIR / 'evidence')
    res = {}
    for name in SCEN:
        runs = sorted(ev.glob(f'*-m44-mp-{name}'))
        if not runs:
            continue
        d = runs[-1]
        s = json.loads((d / 'session.json').read_text())
        row = {'evidence': str(d), 'server_rc': s.get('server', {}).get('returncode'),
               'clients_rc': [c.get('returncode') for c in s.get('clients', [])]}
        txt = (d / 'server.log').read_text(errors='replace')
        row['server'] = {k: len(re.findall(p, txt)) for k, p in PATTERNS['server'].items()}
        row['clients'] = []
        for f in sorted(d.glob('client*.log')):
            t = f.read_text(errors='replace')
            row['clients'].append({k: len(re.findall(p, t)) for k, p in PATTERNS['client'].items()})
        res[name] = row
        print(name, row['server_rc'], row['clients_rc'], {k: v for k, v in row['server'].items() if v},
              [c['script_errors'] for c in row['clients']])
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'mp-campaign.json').write_text(json.dumps(res, indent=1), encoding='utf-8')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'summary'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else summary()
