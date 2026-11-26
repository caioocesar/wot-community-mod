"""Shared helpers for the M3.3 runs (renderer scalability, unified lighting, One Power VFX).

Everything runs in the marked working copy through the M3.2 capture harness (capture32.run:
temporary HDTextures files, renderer INI values, process-only diagnostics, optional DLL swap;
all restored afterwards). Game-derived outputs stay in <cache>/private/m3_3.
Run with PYTHONPATH=<repo>/tools (absolute).
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M3.2-materials'))
sys.path.append(str(HERE.parent / 'M3.1-retexturing'))
import capture32 as cap  # noqa: E402
import rig  # noqa: E402

# M3.3 process-only diagnostics: cleared before and restored after every run like the M3.2 ones
cap.DIAGNOSTIC_ENV = tuple(cap.DIAGNOSTIC_ENV) + ('WOT_GPU_TIMING_EVERY', 'WOT_NM_STRESS', 'WOT_LIST_TEXTURES',
                                                   'WOT_MOON_PROBE', 'WOT_NM_NOCACHE')

OUT = (CACHE_DIR / 'private/m3_3')
SCRATCH = (CACHE_DIR / 'scratch/m33')
NEW_DLL = (CACHE_DIR / 'build/wotd3d11drv/WoTD3D11Drv.dll')
M32_DLL = (CACHE_DIR / 'build/wotd3d11drv-m32-final/WoTD3D11Drv.dll')
M32_CAND = (CACHE_DIR / 'private/m3_2/candidates')
TEXTURE = cap.TEXTURE
step = cap.step
descriptor_text = cap.descriptor_text

# M3.2 recommended review configuration (C2 + normal map + improved lighting + ridge remap)
RIDGE = dict(Projection='WorldXY', ProjectionScale='1 -1', ProjectionOffset='200 97.3',
             ProjectionMinNormalZ='0.999', ProjectionNormalX='-0.04 -0.005')
FILL_M32 = '0.045 0.05 0.065 -0.5 0.35 0.8'


def c2_material(lighting=True, ridge=True, normal_name='M32_C2.normal.png', albedo_name='M32_C2.albedo.png',
                normal_src=None, albedo_src=None):
    keys = {'Albedo': albedo_name, 'Normal': normal_name, 'NormalConvention': 'OpenGL'}
    keys.update(dict(Relief='1.6', ReliefAmbient='0.3') if lighting else dict(Relief='1.0', ReliefAmbient='0.45'))
    if ridge:
        keys.update(RIDGE)
    return {f'{TEXTURE}.material.ini': descriptor_text(**keys),
            albedo_name: albedo_src or M32_CAND / 'C2.albedo.png',
            normal_name: normal_src or M32_CAND / 'C2.normal.png'}


def regression_poses():
    """M3.2 regression set: the six floor poses and four horizontal views (walls of every orientation)."""
    out = rig.floor_steps()
    for i, yaw in enumerate((0, 16384, 32768, 49152)):
        out.append(step(f'horizon{i}', (rig.X, rig.Y, rig.STAND + 40), -600, yaw))
    return out


def image_diff(a: str, b: str) -> dict:
    x = np.asarray(Image.open(a).convert('RGB'), np.int16)
    y = np.asarray(Image.open(b).convert('RGB'), np.int16)
    d = np.abs(x - y)
    return {'mean_abs': round(float(d.mean()), 4), 'max_abs': int(d.max()),
            'pixels_over_8': round(float((d.max(2) > 8).mean()), 5), 'identical': bool(d.max() == 0)}


def mean_luma(path: str) -> float:
    a = np.asarray(Image.open(path).convert('RGB'), np.float64)
    return round(float((a @ [0.299, 0.587, 0.114]).mean()), 2)


def renderer_lines(entry: dict, pattern: str) -> list[str]:
    return [l for l in entry.get('renderer', []) if re.search(pattern, l)]


def save(name: str, data) -> Path:
    OUT.mkdir(parents=True, exist_ok=True)
    p = OUT / name
    p.write_text(json.dumps(data, indent=1), encoding='utf-8')
    print('wrote', p, flush=True)
    return p




def perf_summary(entry: dict) -> dict:
    """Numbers from the renderer's WOTD3D11 lines (exit report = whole run; periodic = medians)."""
    lines = entry.get('renderer', [])
    out = {'evidence': entry.get('evidence')}

    def last(pattern):
        hits = [re.search(pattern, l) for l in lines]
        hits = [h for h in hits if h]
        return hits[-1] if hits else None

    m = last(r'exit frames=(\d+) avg=([\d.]+)ms \(([\d.]+) fps\) p50=([\d.]+)ms p95=([\d.]+)ms p99=([\d.]+)ms max=([\d.]+)ms')
    if m:
        out.update(frames=int(m[1]), avg_ms=float(m[2]), fps=float(m[3]), frame_p50=float(m[4]), frame_p95=float(m[5]),
                   frame_p99=float(m[6]), frame_max=float(m[7]))
    m = last(r'exit cpu-busy p50=([\d.]+)ms p95=([\d.]+)ms p99=([\d.]+)ms .* spikes>\d+ms=(\d+) draws/frame avg=([\d.]+) max=(\d+)')
    if m:
        out.update(cpu_p50=float(m[1]), cpu_p95=float(m[2]), cpu_p99=float(m[3]), spikes=int(m[4]), draws_avg=float(m[5]), draws_max=int(m[6]))
    m = last(r'exit gpu-span p50=([\d.]+)ms p95=([\d.]+)ms p99=([\d.]+)ms samples=(\d+)')
    if m:
        out.update(gpu_p50=float(m[1]), gpu_p95=float(m[2]), gpu_p99=float(m[3]), gpu_samples=int(m[4]))
    m = last(r'exit gpu-timestamp samples=(\d+) mean=([\d.]+)ms max=([\d.]+)ms')
    if m:
        out.update(gpu_mean=float(m[2]), gpu_max=float(m[3]))
    m = last(r'exit gpu-memory process-usage=([\d.]+)MB')
    if m:
        out['gpu_memory_mb'] = float(m[1])
    m = last(r'exit cpu-memory private=([\d.]+)MB working-set=([\d.]+)MB peak-working-set=([\d.]+)MB')
    if m:
        out.update(cpu_private_mb=float(m[1]), cpu_ws_mb=float(m[2]), cpu_peak_ws_mb=float(m[3]))
    nm = [re.search(r'normal-mapped facets=([\d.]+) vertices=([\d.]+) cpu=([\d.]+)ms \(light selection ([\d.]+)ms\)', l) for l in lines]
    nm = [h for h in nm if h]
    if nm:
        mid = sorted(nm, key=lambda h: float(h[3]))[len(nm) // 2]
        out.update(nm_facets=float(mid[1]), nm_vertices=float(mid[2]), nm_cpu_ms=float(mid[3]), light_select_ms=float(mid[4]))
    old = [re.search(r'normal-mapped facets=([\d.]+) vertices=([\d.]+) cpu=([\d.]+)ms per frame', l) for l in lines]
    old = [h for h in old if h]
    if old and not nm:
        mid = sorted(old, key=lambda h: float(h[3]))[len(old) // 2]
        out.update(nm_facets=float(mid[1]), nm_vertices=float(mid[2]), nm_cpu_ms=float(mid[3]))
    moon = [re.search(r'moonlight per frame queries=([\d.]+) traces=([\d.]+) lit-share=([\d.]+) trace-cpu=([\d.]+)ms mesh-light-cpu=([\d.]+)ms', l) for l in lines]
    moon = [h for h in moon if h]
    if moon:
        mid = sorted(moon, key=lambda h: float(h[4]) + float(h[5]))[len(moon) // 2]
        out.update(moon_queries=float(mid[1]), moon_traces=float(mid[2]), moon_lit_share=float(mid[3]),
                   moon_trace_ms=float(mid[4]), mesh_light_ms=float(mid[5]))
    out['spike_lines'] = [l for l in lines if 'spike frame=' in l][:10]
    out['loads'] = [l for l in lines if 'HD load' in l or 'HD timing' in l or ' loaded normal' in l][:20]
    return out
