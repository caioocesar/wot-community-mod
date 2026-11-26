"""M4.8 performance investigation (Track F): controlled comparisons, same scene, same scripted fight, no screenshots.

Why: the M4.7.3 report gave 93.5 fps at 1080p where M4.7.1's controlled runs held the 120 cap. That figure came from the
Balefire *capture* run (screenshot bursts, GPU timestamps every 6th frame); this script measures under the M4.7.1 conditions
(CoopTest=perfquiet*, solo, real fight, GPU timestamps every 10th frame) and changes one thing at a time:

    perfquiet-off   AO, dynamic shadows and per-pixel spell lights off (the M4.1-equivalent renderer cost)
    perfquiet       the full renderer, the fight's weaves (Lance, Shield, Shockwave, Fireball, Fire Stream; organic strands)
    perfquiet-bale  the same with Balefire held the whole wave (the Power kept full)

    python perf_m48.py run [--only label ...]    # see RUNS
    python perf_m48.py summary                    # -> private/m4_8/perf.json (+ printed table)
Run with PYTHONPATH=<repo>/tools. (Derived from experiments/M4.7.1/perf_m471.py.)
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import json
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M3.3-renderer'))
sys.path.insert(0, str(HERE.parent / 'M4.6'))
import common33 as c  # noqa: E402
from mouse_m46 import ini_keys  # noqa: E402

from wotlab import coopprofile  # noqa: E402
from wotlab.workcopy import WorkCopy  # noqa: E402

EV = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4_8')


def url(plan: str) -> str:
    return (f'Arena_05?Game=WoTCoop.CoopGame?CoopTest={plan}?TestPlayers=1?FirstWave=6?Waves=3?ExitAfter=70?SpawnMin=300?SpawnMax=1400'
            '?Name=P1?Class=WOTPawns.AesSedai?Source=saidar')


# label: (plan, width, height, renderer ini overrides)
RUNS = {
    'm48-perf-1920-off': ('perfquiet-off', '1920', '1080', {}),
    'm48-perf-1920': ('perfquiet', '1920', '1080', {}),
    'm48-perf-1920-bale': ('perfquiet-bale', '1920', '1080', {}),
    'm48-perf-1280-bale': ('perfquiet-bale', '1280', '720', {}),
    'm48-perf-2560-bale': ('perfquiet-bale', '2560', '1440', {}),
    'm48-perf-1920-bale-msaa4': ('perfquiet-bale', '1920', '1080', {'AntialiasMode': 'MSAA_4x'}),
}


def run(only=None):
    wc = WorkCopy()
    for label, (plan, w, h, extra) in RUNS.items():
        if only and label not in only:
            continue
        ch = {('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportX'): w, ('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportY'): h}
        ch.update({('WoTCoop.ini', 'WoTD3D11Drv.D3D11RenderDevice', k): v for k, v in extra.items()})
        with ini_keys(wc, ch):
            subprocess.run([sys.executable, '-m', 'wotlab', 'run', '--label', label, '--timeout', '160', '--', url(plan), *coopprofile.args()[1:], '-nosound'],
                           check=False, cwd=HERE.parents[1],
                           env=dict(os.environ, PYTHONPATH=str(HERE.parents[1] / 'tools'), WOT_GPU_TIMING='1', WOT_GPU_TIMING_EVERY='10'))
        print(label, 'done', flush=True)


def summary():
    import re
    res = {}
    for label in RUNS:
        runs = sorted(EV.glob(f'*-{label}'))
        if not runs:
            continue
        t = ''.join(p.read_text(encoding='latin-1', errors='replace') for p in runs[-1].glob('*.log'))
        row = c.perf_summary({'renderer': [l for l in t.splitlines() if 'WOTD3D11' in l]})
        row.pop('evidence', None)
        row.pop('loads', None)
        row['gpu_fx'] = (re.findall(r'exit gpu-fx (.*)', t) or [None])[-1]
        row['gpu_span'] = (re.findall(r'exit gpu-span (.*)', t) or [None])[-1]
        row['balefire'] = len(re.findall(r'balefire by \S+ starts', t))
        row['evidence'] = str(runs[-1])
        res[label] = row
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'perf.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    for k, v in res.items():
        print(f"{k:28} fps={v.get('fps')} p50={v.get('frame_p50')} p99={v.get('frame_p99')} max={v.get('frame_max')} "
              f"cpu99={v.get('cpu_p99')} gpu50={v.get('gpu_p50')} draws={v.get('draws_avg')} spikes={v.get('spikes')} bale={v.get('balefire')}")
        print(f"{'':28} span {v.get('gpu_span')} | fx {v.get('gpu_fx')}")
    return res


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'summary'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else summary()
