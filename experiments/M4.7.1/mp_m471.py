"""M4.7.1 multiplayer regression: the M4.7 campaign (13 scenarios, dedicated server + 4 loopback clients) on the M4.7.1 build (organic
strands with filaments, flame volumes, Fireball, hit reactions; the scripted fights now pour streams and throw Fireballs), counting
the new effects on the clients and the Fireball blasts / pushes on the server. Derived from experiments/M4.7/mp_m47.py; was: M4.7 regression (co-op
player subclasses, gestures, globes, shoulder camera); counts the new classes and globes too. Was: M4.6 regression on the M4.6 build;
scenario (M4/M4.1 set + the M4.2 orb) on the M4.5 build, plus m45mp (circles need the Source held,
release while linked, auto-embrace never links, ter'angreal pickup and use by a network client).

    python mp_m45.py run [--only m45mp ...]
    python mp_m45.py summary     # -> private m4_5/mp-campaign.json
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
sys.path.insert(0, str(HERE.parent / 'M4.7'))
sys.path.insert(0, str(HERE.parent / 'M4.6'))
sys.path.insert(0, str(HERE.parent / 'M4.5'))
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
sys.path.insert(0, str(HERE.parent / 'M4.4-remaster'))
import mp_m41 as base  # noqa: E402
import mp_m44  # noqa: E402

SCEN = dict(base.SCEN)
SCEN['orb'] = mp_m44.SCEN['orb']
SCEN['m45mp'] = (50, '?CoopTest=m45mp?Waves=1?FirstWave=300')
OUT = (CACHE_DIR / 'private/m4_7_1')
PATTERNS = {'server': dict(mp_m44.PATTERNS['server'],
                           link_needs_source=r'embrace the Source before offering a link',
                           accept_deferred=r'accept by .* deferred: the Source is not held',
                           release_leaves=r'releases the Source and leaves the circle',
                           interrupted=r' interrupted: ',
                           detections=r'magical detection: ',
                           ter_carried=r"ter'angreal \S+ \(.*\) carried by",
                           ter_used=r"ter'angreal \S+ used by",
                           ter_charges=r"ter'angreal \S+ of \S+ charges \d+ -> \d+",
                           coop_class=r'PostLogin .* class=WoTCoop\.Coop(AesSedai|Forsaken)',
                           fireballs=r'fireball by ', fireball_blasts=r'fireball blast hit [1-9]', streams_released=r'ends \(the key was released\)'),
            'client': dict(mp_m44.PATTERNS['client'], strands_drawn=r'WOTD3D11: strands drawn', strand_frames=r'exit strands frames-with=',
                           weave_forms=r'fx weave form', globes_drawn=r'WOTD3D11: globes drawn', glow_drawn=r'WOTD3D11: glow drawn', distort_drawn=r'WOTD3D11: distortion drawn',
                           flames_drawn=r'WOTD3D11: flames drawn', filament_patterns=r'strand pattern 3\d .*filaments=6',
                           coop_class=r'class=WoTCoop\.Coop(AesSedai|Forsaken)')}


def run(only):
    for name, (exit_after, extra) in SCEN.items():
        if only and name not in only:
            continue
        cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm471-mp-{name}', '--mode', 'dedicated',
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
        runs = sorted(ev.glob(f'*-m471-mp-{name}'))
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
              [c['script_errors'] for c in row['clients']], flush=True)
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'mp-campaign.json').write_text(json.dumps(res, indent=1), encoding='utf-8')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'summary'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else summary()
