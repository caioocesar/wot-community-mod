"""M4.7 performance: solo real combat without screenshots (CoopTest=perfquiet) on the M4.6.1 + M4.7 build (gestures, opaque
globe, local glow, distortion, courtyard dressing, preloaded sounds), owner's co-op profile; also MSAA 4x (soft particles
now on with MSAA) and the M4.7 features off (glow, distortion) for their cost.

    python perf_m46.py run       # 1280x720, 1920x1080, 2560x1440 + 1920x1080 with strands and soft particles off
    python perf_m46.py summary   # -> private/m4_6/perf.json
Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M3.3-renderer'))
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / 'M4.6'))
import common33 as c  # noqa: E402
from mouse_m46 import ini_keys  # noqa: E402

from wotlab import coopprofile  # noqa: E402
from wotlab.workcopy import WorkCopy  # noqa: E402

EV = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4_7')
URL = ('Arena_05?Game=WoTCoop.CoopGame?CoopTest=perfquiet?TestPlayers=1?FirstWave=6?Waves=3?ExitAfter=70?SpawnMin=300?SpawnMax=1400'
       '?Name=P1?Class=WOTPawns.AesSedai?Source=saidar')
RUNS = {'m47-perf-1280': ('1280', '720', {}), 'm47-perf-1920': ('1920', '1080', {}), 'm47-perf-2560': ('2560', '1440', {}),
        'm47-perf-1920-msaa4': ('1920', '1080', {'AntialiasMode': 'MSAA_4x'}),
        'm47-perf-1920-nofx': ('1920', '1080', {'StrandGlow': 'False', 'Distortion': 'False'})}


def run():
    wc = WorkCopy()
    for label, (w, h, extra) in RUNS.items():
        ch = {('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportX'): w, ('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportY'): h}
        ch.update({('WoTCoop.ini', 'WoTD3D11Drv.D3D11RenderDevice', k): v for k, v in extra.items()})
        with ini_keys(wc, ch):
            subprocess.run([sys.executable, '-m', 'wotlab', 'run', '--label', label, '--timeout', '160', '--', URL, *coopprofile.args()[1:], '-nosound'],
                           check=False, cwd=HERE.parents[1], env=dict(__import__('os').environ, PYTHONPATH=str(HERE.parents[1] / 'tools')))
        print(label, 'done', flush=True)


def summary():
    res = {}
    for label in RUNS:
        runs = sorted(EV.glob(f'*-{label}'))
        if not runs:
            continue
        t = ''.join(p.read_text(encoding='latin-1', errors='replace') for p in runs[-1].glob('*.log'))
        row = c.perf_summary({'renderer': [l for l in t.splitlines() if 'WOTD3D11' in l]})
        row.pop('evidence', None)
        row.pop('loads', None)
        m = re.search(r'exit strands frames-with=(\d+) max-instances=(\d+) max-ribbons=(\d+) max-vertices=(\d+) cpu=([\d.]+)ms', t)
        if m:
            row.update(strand_frames=int(m[1]), strand_instances_max=int(m[2]), strand_ribbons_max=int(m[3]),
                       strand_vertices_max=int(m[4]), strand_cpu_ms=float(m[5]))
        for k, pat in (('glow_cpu_ms', r'exit glow frames-with=\d+ cpu=([\d.]+)ms'), ('distort_cpu_ms', r'exit distortion frames-with=\d+ max=\d+ cpu=([\d.]+)ms')):
            m = re.search(pat, t)
            if m:
                row[k] = float(m[1])
        row['spike_lines'] = re.findall(r'spike frame=\d+ interval=([\d.]+)ms', t)[:6]
        row['late_packages'] = re.findall(r'Loading: Package (\w+)', t.split('test scenario')[-1])
        row['casts'] = len(re.findall(r'WOTMOD-COOP: \S+ casts ', t)) or len(re.findall(r'fx weave form', t))
        row['script_errors'] = len(re.findall(r'Accessed None|ScriptWarning', t))
        row['evidence'] = str(runs[-1])
        res[label] = row
        print(label, {k: row.get(k) for k in ('fps', 'frame_p50', 'frame_p95', 'frame_p99', 'frame_max', 'spikes', 'cpu_p99', 'gpu_p50',
                                              'gpu_p99', 'gpu_memory_mb', 'cpu_private_mb', 'draws_avg', 'strand_instances_max',
                                              'strand_ribbons_max', 'strand_vertices_max', 'strand_cpu_ms', 'glow_cpu_ms', 'distort_cpu_ms', 'late_packages', 'spike_lines', 'script_errors')})
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'perf.json').write_text(json.dumps(res, indent=1), encoding='utf-8')


if __name__ == '__main__':
    {'run': run, 'summary': summary}[sys.argv[1]]()
