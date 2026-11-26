"""Aggregate M3.1 manifests into performance.json (numbers from renderer/game logs only)."""
import argparse
import json
import re
from pathlib import Path

from perf import timing
from review import framing


def run_summary(e):
    exit_line = next((l for l in reversed(e['renderer']) if 'exit frames=' in l), '')
    gpu = next((l for l in reversed(e['renderer']) if 'gpu-timestamp' in l), '')
    mem = [float(m[1]) for l in e['renderer'] if (m := re.search(r'process-usage=([\d.]+)MB', l))]
    f = re.search(r'avg=([\d.]+)ms \(([\d.]+) fps\) p50=([\d.]+)ms p95=([\d.]+)ms p99=([\d.]+)ms max=([\d.]+)ms', exit_line)
    g = re.search(r'mean=([\d.]+)ms max=([\d.]+)ms', gpu)
    return {'evidence': e['evidence'], 'returncode': e['returncode'],
            'fps': float(f[2]) if f else None, 'frame_ms_p50_p99_max': [float(f[3]), float(f[5]), float(f[6])] if f else None,
            'gpu_render_span_ms_mean_max': [float(g[1]), float(g[2])] if g else None,
            'gpu_memory_mb_final': mem[-1] if mem else None, 'hd_timing': timing(e)}


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--out', type=Path, required=True)
    o = ap.parse_args().out
    res = {}
    for name in ('ingame-1920x1080.json', 'ingame-2560x1440.json', 'ingame-1920x1080-probe.json'):
        runs = json.loads((o / name).read_text())
        res[name] = {n: run_summary(e) for n, e in runs.items()}
        if 'probe' in name:
            for n, e in runs.items():
                res[name][n]['probe_coverage'] = {k: {a: round(b, 3) for a, b in v.items()} for k, v in e.get('probe_coverage', {}).items()}
        else:
            res[name]['_framing_vs_original'] = framing(runs)[0]
    for name in ('loader-ab.json', 'steady-60s.json'):
        if (o / name).exists():
            res[name] = json.loads((o / name).read_text())
    (o / 'performance.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    for k, v in res.items():
        if k.startswith('ingame'):
            for n, r in v.items():
                if not n.startswith('_'):
                    t = r['hd_timing'][0] if r['hd_timing'] else {}
                    print(k[7:-5], n, r['fps'], r['frame_ms_p50_p99_max'], r['gpu_render_span_ms_mean_max'], r['gpu_memory_mb_final'],
                          t.get('png_decode_ms'), t.get('mipgen_ms'), t.get('create_submit_ms'))
