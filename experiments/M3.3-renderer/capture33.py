"""M3.3 engine captures with characters (WoTModM33.M33Game rig) in the marked working copy.

Same rules as capture32.run: HDTextures files are copied for the run only and removed
(hash-checked), WoT.ini and the DLL are restored byte for byte, process-only diagnostics are
cleared before and after. A run = camera steps + frozen character models (+ One Power effects).
"""
from __future__ import annotations

import json
import os
import shutil
from pathlib import Path

from PIL import Image

import common33 as c
from wotlab import runner
from wotlab.workcopy import WorkCopy

SECTION = 'WoTModM33.M33Game'


def model(cls, loc, yaw=0, frame=0.3, fx=''):
    return {'cls': cls, 'loc': [round(float(v), 1) for v in loc], 'yaw': int(yaw), 'frame': float(frame), 'fx': fx}


def write_plan(cfg, steps, models, settle):
    if not 0 < len(steps) <= 64 or len(models) > 16:
        raise ValueError('1..64 steps, <= 16 models')
    cfg.set(SECTION, 'NumSteps', str(len(steps)))
    cfg.set(SECTION, 'Settle', f'{settle:.2f}')
    for i, s in enumerate(steps):
        x, y, z = s['loc']
        cfg.set(SECTION, f'StepLoc[{i}]', f'(X={x:.1f},Y={y:.1f},Z={z:.1f})')
        cfg.set(SECTION, f'StepRot[{i}]', f'(Pitch={s["pitch"]},Yaw={s["yaw"]},Roll=0)')
    cfg.set(SECTION, 'NumModels', str(len(models)))
    for i, m in enumerate(models):
        x, y, z = m['loc']
        cfg.set(SECTION, f'ModelClass[{i}]', m['cls'])
        cfg.set(SECTION, f'ModelLoc[{i}]', f'(X={x:.1f},Y={y:.1f},Z={z:.1f})')
        cfg.set(SECTION, f'ModelYaw[{i}]', str(m['yaw']))
        cfg.set(SECTION, f'ModelFrame[{i}]', f'{m["frame"]:.3f}')
        cfg.set(SECTION, f'ModelFx[{i}]', m['fx'])


def run(label, steps, models=(), files=None, env=None, ini=None, dll=None, width=1920, height=1080, settle=0.8):
    wc = WorkCopy()
    files = files or {}
    hd = wc.path('HDTextures')
    hd.mkdir(exist_ok=True)
    owned = {}
    ini_path = wc.path('System', 'WoT.ini')
    ini_before = ini_path.read_bytes()
    dll_path = wc.path('System', 'WoTD3D11Drv.dll')
    dll_before = dll_path.read_bytes()
    keys = c.cap.DIAGNOSTIC_ENV
    old_env = {k: os.environ.get(k) for k in keys}
    try:
        for name, src in files.items():
            target = hd / name
            if target.exists():
                raise RuntimeError(f'Existing HDTextures file must be preserved: {target}')
            if isinstance(src, bytes):
                target.write_bytes(src)
            else:
                shutil.copy2(src, target)
            owned[target] = c.cap.digest(target)
        shutil.copy2(dll or c.NEW_DLL, dll_path)
        for k in keys:
            os.environ.pop(k, None)
        os.environ['WOT_GPU_TIMING'] = '1'
        os.environ.update(env or {})
        cfg = wc.ini()
        for key, value in [('StartupFullscreen', 'False'), ('WindowedViewportX', str(width)),
                           ('WindowedViewportY', str(height))]:
            cfg.set('WinDrv.WindowsClient', key, value)
        cfg.set(c.cap.RENDERER, 'FPSLimit', '120')
        cfg.set(c.cap.RENDERER, 'StatsEveryFrames', '300')
        for key, value in (ini or {}).items():
            cfg.set(c.cap.RENDERER, key, value)
        write_plan(cfg, steps, list(models), settle)
        cfg.save()
        seconds = 10 + len(steps) * (settle + 0.4)
        ev = runner.new_evidence_dir(label)
        print(f'Running {label} ({len(steps)} steps, {len(models)} models) -> {ev}', flush=True)
        url = f'Arena_05?Game=WoTModM33.M33Game?ExitAfter={int(seconds + 30)}'
        result = runner.run_game(wc, [url, '-nosound'], ev, seconds + 90, label=label)
        log = result.log_lines
        entry = {'label': label, 'evidence': str(ev), 'returncode': result.returncode, 'timed_out': result.timed_out,
                 'resolution': [width, height], 'env': {k: os.environ.get(k) for k in keys}, 'ini': ini or {},
                 'dll': str(dll or c.NEW_DLL), 'files': {k: ('inline' if isinstance(v, bytes) else str(v)) for k, v in files.items()},
                 'steps': steps, 'models': list(models), 'shots': {s['name']: str(p) for s, p in zip(steps, result.screenshots)},
                 'complete': any('WOTMOD-M33: sequence complete' in l for l in log),
                 'renderer': [l for l in log if 'WOTD3D11:' in l and 'located' not in l and 'NM facet' not in l],
                 'rig': [l for l in log if 'WOTMOD-M33: model' in l or 'WOTMOD-COOP' in l]}
        (ev / 'run.json').write_text(json.dumps(entry, indent=2), encoding='utf-8')
        entry['shot_log'] = [l for l in log if 'WOTMOD-M33: shot step=' in l]
        dead = [l for l in entry['shot_log'] if ' hp=' in l and int(l.rsplit('hp=', 1)[1].split()[0]) <= 0]
        if dead:
            raise RuntimeError(f'{ev}: the rig viewer was dead at a shot')
        sizes = [Image.open(s).size for s in result.screenshots]
        if result.returncode != 0 or result.timed_out or not entry['complete'] or len(result.screenshots) != len(steps) \
                or any(sz != (width, height) for sz in sizes):
            raise RuntimeError(f'{ev}: run failed or incomplete')
        return entry
    finally:
        for target, h in owned.items():
            if target.exists() and c.cap.digest(target) == h:
                target.unlink()
        ini_path.write_bytes(ini_before)
        if dll_path.read_bytes() != dll_before:
            dll_path.write_bytes(dll_before)
        for k, v in old_env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v


def run_retry(label, *a, retries=2, **kw):
    for attempt in range(retries + 1):
        try:
            return run(label if not attempt else f'{label}-retry{attempt}', *a, **kw)
        except RuntimeError as e:
            print('retrying:', e, flush=True)
    raise RuntimeError(f'{label}: failed {retries + 1} times')


def sheet(entry, path, cols=4, w=480, h=270):
    shots = list(entry['shots'].values())
    s = Image.new('RGB', (w * cols, h * ((len(shots) + cols - 1) // cols)))
    for i, f in enumerate(shots):
        s.paste(Image.open(f).convert('RGB').resize((w, h)), ((i % cols) * w, (i // cols) * h))
    s.save(path)
    return path
