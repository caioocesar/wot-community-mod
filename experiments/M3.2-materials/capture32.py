"""M3.2 engine captures in the marked working copy (same rules as M3.1's capture.py).

One run = one step list of world camera poses (WoTModM31.M31Game) with a given set of
HDTextures files (albedo PNGs, normal maps, material descriptors), renderer INI values,
process-only diagnostics and optionally a different WoTD3D11Drv.dll (A/B baselines). Files
are copied for the run only (never overwriting existing ones, removed hash-checked), WoT.ini
and the DLL are restored byte for byte. Requires PYTHONPATH=tools.
"""
from __future__ import annotations

import json
import os
import shutil
import sys
from pathlib import Path

from PIL import Image

sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3.1-retexturing'))
import capture as c31  # noqa: E402  (M3.1 step/plan helpers)
from wotlab import runner  # noqa: E402
from wotlab.workcopy import WorkCopy  # noqa: E402

TEXTURE = c31.TEXTURE
DIAGNOSTIC_ENV = ('WOT_GPU_TIMING', 'WOT_HD_MIP_PROBE', 'WOT_HD_LOCATE', 'WOT_HD_MIP_VERIFY',
                  'WOT_NM_NEUTRAL', 'WOT_NM_DEBUG', 'WOT_NM_MIRROR_U', 'WOT_FILL_LIGHT')
RENDERER = 'WoTD3D11Drv.D3D11RenderDevice'
step = c31.step
digest = c31.digest


def descriptor_text(**keys):
    """Material descriptor INI text (see docs/research/MATERIAL_RENDERING.md)."""
    lines = ['; WoT HD material descriptor (written by experiments/M3.2-materials)', '[Material]']
    lines += [f'{k}={v}' for k, v in keys.items() if v is not None]
    return ('\n'.join(lines) + '\n').encode('ascii')


def framing_ok(entry, reference, worst_min=0.6, median_min=0.9):
    """Layout correlation (48x27 box-downsampled luminance) of every shot with the same pose in
    a reference run. Catches the rare transient runs where the pawn died or a pose was not
    applied (measured: -0.10 for such a run, >= 0.96 for valid ones), while tolerating the
    material/lighting differences under test. Returns (ok, worst, per-pose)."""
    import numpy as np
    per = {}
    for name, shot in entry['shots'].items():
        if name not in reference['shots']:
            continue
        a = np.asarray(Image.open(shot).convert('L').resize((48, 27), Image.Resampling.BOX), np.float64).ravel()
        b = np.asarray(Image.open(reference['shots'][name]).convert('L').resize((48, 27), Image.Resampling.BOX), np.float64).ravel()
        if a.std() < 1e-6 or b.std() < 1e-6:
            continue
        per[name] = float(np.corrcoef(a, b)[0, 1])
    if not per:
        return True, 1.0
    vals = sorted(per.values())
    worst, median = vals[0], vals[len(vals) // 2]
    return worst >= worst_min and median >= median_min, worst


def run_checked(label, steps, reference, retries=2, **kw):
    """run() and retry when its framing disagrees with `reference` (a previous run entry)."""
    for attempt in range(retries + 1):
        entry = run(label if not attempt else f'{label}-retry{attempt}', steps, **kw)
        ok, worst = framing_ok(entry, reference)
        entry['framing_correlation_min'] = worst
        if ok:
            return entry
        print(f'framing mismatch ({worst:.3f}), retrying', flush=True)
    raise RuntimeError(f'{label}: framing never matched the reference')


def run(label, steps, files=None, env=None, ini=None, dll=None, width=1920, height=1080,
        settle=0.8, expect_override=None, panel_textures=None):
    """files: {file name inside HDTextures: source path, or bytes for inline content}."""
    wc = WorkCopy()
    files = files or {}
    hd = wc.path('HDTextures')
    hd.mkdir(exist_ok=True)
    owned = {}
    ini_path = wc.path('System', 'WoT.ini')
    ini_before = ini_path.read_bytes()
    dll_path = wc.path('System', 'WoTD3D11Drv.dll')
    dll_before = dll_path.read_bytes()
    old_env = {k: os.environ.get(k) for k in DIAGNOSTIC_ENV}
    try:
        for name, src in files.items():
            target = hd / name
            if target.exists():
                raise RuntimeError(f'Existing HDTextures file must be preserved: {target}')
            if isinstance(src, bytes):          # inline content (descriptors)
                target.write_bytes(src)
            else:
                if name.lower().endswith('.png'):
                    with Image.open(src) as im:
                        if im.size[0] & (im.size[0] - 1) or im.size[1] & (im.size[1] - 1):
                            raise ValueError(f'PNG must be power-of-two: {src}')
                shutil.copy2(src, target)
            owned[target] = digest(target)
        if dll:
            shutil.copy2(dll, dll_path)
        for k in DIAGNOSTIC_ENV:
            os.environ.pop(k, None)
        os.environ['WOT_GPU_TIMING'] = '1'
        os.environ.update(env or {})
        cfg = wc.ini()
        for key, value in [('StartupFullscreen', 'False'), ('WindowedViewportX', str(width)),
                           ('WindowedViewportY', str(height))]:
            cfg.set('WinDrv.WindowsClient', key, value)
        cfg.set(RENDERER, 'FPSLimit', '120')
        cfg.set(RENDERER, 'StatsEveryFrames', '300')
        for key, value in (ini or {}).items():
            cfg.set(RENDERER, key, value)
        c31.write_plan(cfg, steps, settle, panel_textures)
        cfg.save()
        seconds = 8 + len(steps) * (settle + 0.4)
        ev = runner.new_evidence_dir(label)
        print(f'Running {label} ({len(steps)} steps) -> {ev}', flush=True)
        url = f'Arena_05?Game=WoTModM31.M31Game?ExitAfter={int(seconds + 30)}'
        result = runner.run_game(wc, [url, '-nosound'], ev, seconds + 90, label=label)
        log = result.log_lines
        sizes = []
        for shot in result.screenshots:
            with Image.open(shot) as image:
                sizes.append(list(image.size))
        entry = {'label': label, 'evidence': str(ev), 'returncode': result.returncode,
                 'timed_out': result.timed_out, 'wall_seconds': result.seconds,
                 'resolution': [width, height], 'observed_screenshot_sizes': sizes,
                 'env': {k: os.environ.get(k) for k in DIAGNOSTIC_ENV}, 'ini': ini or {},
                 'dll': {'source': str(dll) if dll else 'working copy', 'sha256': digest(dll_path)},
                 'files': {k: ('inline' if isinstance(v, bytes) else str(v)) for k, v in files.items()},
                 'steps': steps, 'shots': {s['name']: str(p) for s, p in zip(steps, result.screenshots)},
                 'complete': any('WOTMOD-M31: sequence complete' in l for l in log),
                 'renderer': [l for l in log if 'WOTD3D11:' in l and 'located' not in l and 'NM facet' not in l],
                 'nm_facets': [l for l in log if 'NM facet' in l],
                 'material': [l for l in log if 'material' in l.lower() and 'WOTD3D11' in l],
                 'step_log': [l for l in log if 'WOTMOD-M31: step=' in l]}
        (ev / 'run.json').write_text(json.dumps(entry, indent=2), encoding='utf-8')
        problems = []
        if result.returncode != 0 or result.timed_out or not entry['complete']:
            problems.append('run failed or sequence incomplete')
        if len(result.screenshots) != len(steps):
            problems.append(f'{len(result.screenshots)} screenshots for {len(steps)} steps')
        if any(s != [width, height] for s in sizes):
            problems.append('unexpected screenshot size')
        if expect_override and not any(f'HD override {expect_override} ' in l for l in log):
            problems.append(f'override not observed: {expect_override}')
        if problems:
            raise RuntimeError(f'{ev}: ' + '; '.join(problems))
        return entry
    finally:
        for target, h in owned.items():
            if target.exists() and digest(target) == h:
                target.unlink()
        ini_path.write_bytes(ini_before)
        if dll_path.read_bytes() != dll_before:
            dll_path.write_bytes(dll_before)
        for k, v in old_env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
