"""M4.1 multiplayer regression: the eleven M4 scenarios (dedicated server + 4 loopback clients, co-op
profile) on the M4.1 WoTD3D11Drv (fog) and WoTCoop (Fire Stream, Spirit Ward, refusal feedback, mist).
The 'weaves' scenario now also pours Fire Streams (P1, P3) and lays Spirit Wards (P2).

    python mp_m41.py run [--only weaves ...]    # runs the campaign (python -m wotlab mp)
    python mp_m41.py summary                    # counts per scenario -> private m4_1/mp-campaign.json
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

EVIDENCE = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4_1')
REPO = Path(__file__).resolve().parents[2]
SCEN = {
    'weaves': (90, '?CoopTest=weaves?Waves=2?FirstWave=8?SpawnMin=300?SpawnMax=1200'),
    'combat': (80, '?CoopTest=combat?Waves=2?FirstWave=8?SpawnMin=300?SpawnMax=1400'),
    'respawn': (60, '?CoopTest=respawn?Waves=2?FirstWave=16?Respite=6?SpawnMin=600?SpawnMax=3000'),
    'circlecombat': (85, '?CoopTest=circlecombat?Waves=2?FirstWave=14?Respite=6?SpawnMin=300?SpawnMax=1300'),
    'range-noanswer-P4': (75, '?CoopTest=range-noanswer-P4?Waves=1?FirstWave=300'),
    'waves': (60, '?CoopTest=waves?Waves=3'),
    'defeat': (60, '?CoopTest=defeat?Waves=3'),
    'circle-decline-P4': (70, '?CoopTest=circle-decline-P4?Waves=3?FirstWave=300'),
    'vfx': (40, '?CoopTest=vfx?Waves=1?FirstWave=300'),
    'vfx2': (60, '?CoopTest=vfx2?Waves=1?FirstWave=14?SpawnMin=300?SpawnMax=1000'),
    'lobby': (75, '?Lobby=1?CoopTest=lobby?Waves=5?FirstWave=4?SpawnMin=300?SpawnMax=1200'),
}
PATTERNS = {
    'server': {
        'real_hits': r'WOTMOD-COOP: .*(hit|dmg|damage)(?!.*WOTMODTest)',
        'kills': r'WOTMOD-COOP: .*(killed|dies|died)',
        'casts_ok': r'cast ok by',
        'casts_refused': r'cast refused|refused:',
        'wave_events': r'WOTMOD-COOP: .*[Ww]ave \d',
        'victory': r'[Vv]ictory',
        'defeat': r'[Dd]efeat',
        'respawn_refused': r'respawn refused',
        'restart': r'RestartPlayer|revive',
        'circle_formed': r'circle formed|joins the circle|added to the circle',
        'circle_invite_rejected': r'invite .* rejected',
        'declined': r'declined the link',
        'expired': r'expired',
        'disconnect': r'(Logout|left the game|disconnect)',
        'shield_absorbed': r'shield.*absorb|absorbed',
        'bind': r'bind by',
        'pass_lead': r'passed the lead',
        'fire_streams': r'fire stream by .* for',
        'fire_hits': r'type=xxFxx',
        'wards': r'spirit ward by',
        'ward_sears': r'type=xxxxS',
        'refusals_shown': r'refused:',
        'script_errors': r'(Accessed None|Script warning|Runaway loop|Infinite script recursion|Critical)',
    },
    'client': {
        'fx_aura': r'WOTMOD-COOP: fx aura',
        'fx_shield': r'WOTMOD-COOP: fx air shield',
        'fx_on_client_netmode3': r'WOTMOD-COOP: fx .*netmode=3',
        'script_errors': r'(Accessed None|Script warning|Runaway loop|Infinite script recursion|Critical)',
        'renderer_exit': r'WOTD3D11: exit frames=',
    },
}


def run(only):
    for name, (exit_after, extra) in SCEN.items():
        if only and name not in only:
            continue
        cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm41-mp-{name}', '--mode', 'dedicated',
               '--game', 'WoTCoop.CoopGame', '--server-packages', 'WoTCoop', '--clients', '4',
               '--client-classes', 'WOTPawns.AesSedai', 'WOTPawns.AesSedai', 'WOTPawns.Forsaken', 'WOTPawns.Forsaken',
               '--client-options', '?Source=saidar', '?Source=saidar', '?Source=saidin', '?Source=saidin',
               '--extra', extra, '--exit-after', str(exit_after), '--coop-profile']
        print('running', name, flush=True)
        r = subprocess.run(cmd, cwd=REPO, capture_output=True, text=True)
        print(name, 'rc', r.returncode, flush=True)


def count(text, pat):
    return sum(1 for l in text.splitlines() if re.search(pat, l))


def summary():
    res = {}
    for name in SCEN:
        dirs = sorted(EVIDENCE.glob(f'*-m41-mp-{name}'))
        if not dirs:
            continue
        ev = dirs[-1]
        if not (ev / 'session.json').exists():
            continue
        s = json.loads((ev / 'session.json').read_text())
        logs = {p.name: p.read_text(encoding='latin-1', errors='replace') for p in ev.glob('*.log')}
        server = '\n'.join(t for n, t in logs.items() if 'server' in n.lower())
        clients = {n: t for n, t in logs.items() if 'server' not in n.lower() and 'ucc' not in n.lower()}
        row = {'evidence': str(ev), 'server_ready': s.get('server_ready'),
               'client_returncodes': [c.get('returncode') for c in s.get('clients', [])] if isinstance(s.get('clients'), list) else s.get('clients'),
               'server': {k: count(server, p) for k, p in PATTERNS['server'].items()},
               'clients': {n: {k: count(t, p) for k, p in PATTERNS['client'].items()} for n, t in clients.items()},
               'result_lines': [l for l in server.splitlines() if re.search(r'WOTMOD-COOP: .*(Victory|Defeat|victory|defeat|wave \d+ (cleared|begins|complete))', l)][-6:]}
        res[name] = row
        print(name, row['server_ready'], row['server'], flush=True)
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'mp-campaign.json').write_text(json.dumps(res, indent=1), encoding='utf-8')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'summary'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else summary()
