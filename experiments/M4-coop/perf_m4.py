"""M4 performance: the playable build (co-op HUD, One Power VFX, moonlight 0.20, courtyard remaster)
at 1920x1080 and 2560x1440, solo in first person through the HUD/VFX states, plus the four
clients of the 4-player VFX and lobby runs (from their logs).

    python perf_m4.py solo        # runs the 'ui' scenario at both resolutions (co-op profile INIs)
    python perf_m4.py summary     # renderer exit lines of the M4 runs -> private m4/perf.json
Run with PYTHONPATH=<repo>/tools.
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
sys.path.insert(0, str(HERE.parent / 'M3.3-renderer'))
import common33 as c  # noqa: E402

from wotlab import coopprofile  # noqa: E402
from wotlab.workcopy import WorkCopy  # noqa: E402

EVIDENCE = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4')
URL = ('Arena_05?Game=WoTCoop.CoopGame?CoopTest=perf?TestPlayers=1?FirstWave=6?Waves=3?ExitAfter=70?SpawnMin=300?SpawnMax=1400?Name=P1'
       '?Class=WOTPawns.AesSedai?Source=saidar')


def solo(args):
    wc = WorkCopy()
    for w, h in ((1920, 1080), (2560, 1440)):
        ini = wc.ini(coopprofile.INI)
        ini.set('WinDrv.WindowsClient', 'WindowedViewportX', str(w))
        ini.set('WinDrv.WindowsClient', 'WindowedViewportY', str(h))
        ini.save()
        subprocess.run([sys.executable, '-m', 'wotlab', 'run', '--label', f'm4-perf-solo-{w}', '--timeout', '150', '--',
                        URL, *coopprofile.args()[1:], '-nosound'], check=False)
    coopprofile.make(wc)   # back to the profile's own window size


def parse(text: str) -> dict:
    entry = {'renderer': [l for l in text.splitlines() if 'WOTD3D11' in l]}
    out = c.perf_summary(entry)
    out.pop('evidence', None)
    out.pop('loads', None)
    return out


def summary(args):
    res = {}
    for d in sorted(EVIDENCE.glob('*-m4-*')):
        for log in sorted(d.glob('*.log')):
            name = log.name.lower()
            if 'server' in name or 'ucc' in name:
                continue
            t = log.read_text(encoding='latin-1', errors='replace')
            if 'WOTD3D11: exit frames=' not in t:
                continue
            m = re.search(r'Viewport resized to (\d+)x(\d+)|SetRes\((\d+), (\d+)', t)
            row = parse(t)
            row['resolution'] = '{}x{}'.format(*[g for g in m.groups() if g][:2]) if m else None
            res[f'{d.name}/{log.name}'] = row
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'perf.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    for k, v in res.items():
        if 'perf' in k or 'vfx2' in k or 'lobby' in k:
            print(k, {x: v.get(x) for x in ('resolution', 'fps', 'frame_p50', 'frame_p95', 'frame_p99', 'frame_max',
                                            'cpu_p99', 'spikes', 'gpu_p50', 'gpu_p99', 'gpu_memory_mb', 'cpu_private_mb')})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['solo', 'summary'])
    a = ap.parse_args()
    {'solo': solo, 'summary': summary}[a.cmd](a)


if __name__ == '__main__':
    main()
