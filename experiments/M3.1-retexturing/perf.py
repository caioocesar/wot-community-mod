"""M3.1 performance: HD loader A/B (reference powf mip filter vs exact threshold search),
byte-exactness check, and steady-state observations per candidate. Never during generation.

    python perf.py loader --out <private>/m3_1 --baseline-dll <path> --texture <png> [--repeat 3]
    python perf.py steady --out <private>/m3_1 --names original C2 [--seconds 60]
Run with PYTHONPATH=tools; it re-applies the normal d3d11 profile at the end.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3-retexturing'))
from workflow import safe_dir, save_json  # noqa: E402

import rig  # noqa: E402
from capture import run_plan, TEXTURE, step  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
PROFILE = REPO / 'experiments/M2-renderer/profiles/d3d11.json'
NUM = r'([\d.]+)'


def apply_profile(path):
    import os
    env = dict(os.environ, PYTHONPATH=str(REPO / 'tools'))
    subprocess.run([sys.executable, '-m', 'wotlab', 'profile', 'apply', str(path)], check=True,
                   capture_output=True, cwd=REPO, env=env)


def timing(entry):
    out = []
    for line in entry['renderer']:
        m = re.search(rf'HD timing (\S+) decode\+mips={NUM}ms create\+submit={NUM}ms bytes=(\d+).*?'
                      rf'(?:png-decode={NUM}ms mipgen={NUM}ms)?$', line)
        if m:
            out.append({'texture': m[1], 'decode_plus_mips_ms': float(m[2]), 'create_submit_ms': float(m[3]),
                        'bytes': int(m[4]), 'png_decode_ms': float(m[5]) if m[5] else None,
                        'mipgen_ms': float(m[6]) if m[6] else None})
    return out


def frames(entry):
    rows = [l for l in entry['renderer'] if 'exit frames=' in l or 'periodic frames=' in l]
    gpu = [l for l in entry['renderer'] if 'gpu-timestamp' in l or 'exit gpu' in l]
    mem = [float(m[1]) for l in entry['renderer'] if (m := re.search(r'process-usage=([\d.]+)MB', l))]
    return {'frame_lines': rows[-3:], 'gpu_lines': gpu[-2:], 'gpu_memory_mb': mem}


def loader(out, baseline_dll, texture, repeat):
    steps = [rig.floor_steps()[0]]
    profile = json.loads(PROFILE.read_text())
    profile['files'][0]['from'] = str(baseline_dll)
    tmp = out / 'profile-baseline.json'
    tmp.write_text(json.dumps(profile, indent=1))
    result = {'texture': str(texture), 'baseline_dll': str(baseline_dll), 'runs': {}}
    try:
        for name, prof, env in (('reference-powf', tmp, {}), ('threshold-search', PROFILE, {}),
                                ('threshold-search-verify', PROFILE, {'WOT_HD_MIP_VERIFY': '1'})):
            apply_profile(prof)
            for i in range(1 if 'verify' in name else repeat):
                e = run_plan(f'm31-loader-{name}-{i}', steps, {TEXTURE: texture}, env, settle=1.5)
                result['runs'].setdefault(name, []).append(
                    {'evidence': e['evidence'], 'timing': timing(e),
                     'verify': [l for l in e['renderer'] if 'mip verify' in l]})
                print(name, i, timing(e), flush=True)
    finally:
        apply_profile(PROFILE)
    save_json(out / 'loader-ab.json', result)


def steady(out, names, seconds):
    from review import source_of
    res = {}
    for n in names:
        src = source_of(out, n)
        s = [rig.floor_steps()[0]]
        e = run_plan(f'm31-steady-{n}-{seconds}s', s, {TEXTURE: src} if src else {}, {}, settle=seconds)
        res[n] = {'evidence': e['evidence'], 'timing': timing(e), **frames(e), 'perf': e['perf'][-5:]}
        print(n, res[n]['frame_lines'][-1:], res[n]['gpu_memory_mb'][-3:], flush=True)
    save_json(out / f'steady-{seconds}s.json', res)


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('action', choices=['loader', 'steady'])
    ap.add_argument('--out', type=Path, required=True)
    ap.add_argument('--baseline-dll', type=Path)
    ap.add_argument('--texture', type=Path)
    ap.add_argument('--repeat', type=int, default=3)
    ap.add_argument('--names', nargs='+', default=['original', 'C2'])
    ap.add_argument('--seconds', type=int, default=60)
    a = ap.parse_args()
    o = safe_dir(a.out)
    if a.action == 'loader':
        loader(o, a.baseline_dll, a.texture, a.repeat)
    else:
        steady(o, a.names, a.seconds)
