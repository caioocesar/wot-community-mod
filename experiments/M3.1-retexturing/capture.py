"""M3.1 engine captures: config-driven step sequences in the marked working copy.

Every step is a world camera pose, optionally with unlit review panels (WoTModM31 slots).
Overrides are copied into the working copy's HDTextures folder for one run only; the tool
refuses to overwrite an existing override, removes only files it created (hash-checked)
and restores WoT.ini byte for byte. Diagnostics are process environment variables.
Requires WoTModM31 built and the WoTD3D11Drv profile applied. Run with PYTHONPATH=tools.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

from wotlab import runner
from wotlab.workcopy import WorkCopy

TEXTURE = 'MordethT.SurfaceFloor.StonStre4801c1'
SLOTS = [f'WoTModM31.Review.Slot{i}' for i in range(8)]
SECTION = 'WoTModM31.M31Game'
DIAGNOSTIC_ENV = ('WOT_GPU_TIMING', 'WOT_HD_MIP_PROBE', 'WOT_HD_LOCATE')


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def step(name, loc, pitch, yaw, slot=-1, count=0, row=1, size=0.0, dist=0.0):
    return {'name': name, 'loc': [round(float(v), 1) for v in loc], 'pitch': int(pitch),
            'yaw': int(yaw), 'slot': slot, 'count': count, 'row': row, 'size': size, 'dist': dist}


def write_plan(ini, steps, settle, panel_textures=None):
    if not 0 < len(steps) <= 64:
        raise ValueError('1..64 steps per run')
    ini.set(SECTION, 'NumSteps', str(len(steps)))
    ini.set(SECTION, 'Settle', f'{settle:.2f}')
    for i, s in enumerate(steps):
        x, y, z = s['loc']
        ini.set(SECTION, f'StepLoc[{i}]', f'(X={x:.1f},Y={y:.1f},Z={z:.1f})')
        ini.set(SECTION, f'StepRot[{i}]', f'(Pitch={s["pitch"]},Yaw={s["yaw"]},Roll=0)')
        ini.set(SECTION, f'StepSlot[{i}]', str(s['slot']))
        ini.set(SECTION, f'StepCount[{i}]', str(s['count']))
        ini.set(SECTION, f'StepRow[{i}]', str(s['row']))
        ini.set(SECTION, f'StepSize[{i}]', f'{s["size"]:.1f}')
        ini.set(SECTION, f'StepDist[{i}]', f'{s["dist"]:.1f}')
    for i, name in enumerate(panel_textures or SLOTS):
        ini.set(SECTION, f'PanelTex[{i}]', name)


def run_plan(label, steps, overrides=None, env=None, width=1920, height=1080, settle=0.8,
             panel_textures=None):
    """overrides: {engine texture path: png}. Returns the manifest entry (also saved as run.json)."""
    wc = WorkCopy()
    overrides = overrides or {}
    hd = wc.path('HDTextures')
    hd.mkdir(exist_ok=True)
    owned = {}
    ini_path = wc.path('System', 'WoT.ini')
    ini_before = ini_path.read_bytes()
    old_env = {k: os.environ.get(k) for k in DIAGNOSTIC_ENV}
    try:
        for name, png in overrides.items():
            target = hd / f'{name}.png'
            if target.exists():
                raise RuntimeError(f'Existing override must be preserved: {target}')
            with Image.open(png) as im:
                if im.size[0] != im.size[1] or im.size[0] & (im.size[0] - 1):
                    raise ValueError(f'override must be a power-of-two square: {png}')
            shutil.copy2(png, target)
            owned[target] = digest(target)
        for k in DIAGNOSTIC_ENV:
            os.environ.pop(k, None)
        os.environ['WOT_GPU_TIMING'] = '1'
        os.environ.update(env or {})
        ini = wc.ini()
        for key, value in [('StartupFullscreen', 'False'), ('WindowedViewportX', str(width)),
                           ('WindowedViewportY', str(height))]:
            ini.set('WinDrv.WindowsClient', key, value)
        ini.set('WoTD3D11Drv.D3D11RenderDevice', 'FPSLimit', '120')
        ini.set('WoTD3D11Drv.D3D11RenderDevice', 'StatsEveryFrames', '300')
        write_plan(ini, steps, settle, panel_textures)
        ini.save()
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
                 'env': {k: os.environ.get(k) for k in DIAGNOSTIC_ENV},
                 'overrides': {k: {'source': str(v), 'sha256': digest(v)} for k, v in overrides.items()},
                 'steps': steps, 'panel_textures': panel_textures or SLOTS,
                 'shots': {s['name']: str(p) for s, p in zip(steps, result.screenshots)},
                 'step_log': [l for l in log if 'WOTMOD-M31: step=' in l],
                 'complete': any('WOTMOD-M31: sequence complete' in l for l in log),
                 'renderer': [l for l in log if 'WOTD3D11:' in l and 'located' not in l],
                 'located': [l for l in log if 'WOTD3D11: located' in l],
                 'perf': [l for l in log if 'WOTMOD-M31: perf' in l]}
        (ev / 'run.json').write_text(json.dumps(entry, indent=2), encoding='utf-8')
        problems = []
        if result.returncode != 0 or result.timed_out or not entry['complete']:
            problems.append('run failed or sequence incomplete')
        if len(result.screenshots) != len(steps):
            problems.append(f'{len(result.screenshots)} screenshots for {len(steps)} steps')
        if any(s != [width, height] for s in sizes):
            problems.append('unexpected screenshot size')
        for name in overrides:
            if name == TEXTURE and not any(f'HD override {name} ' in l for l in log):
                problems.append(f'override not observed: {name}')
        if problems:
            raise RuntimeError(f'{ev}: ' + '; '.join(problems))
        return entry
    finally:
        for target, h in owned.items():
            if target.exists() and digest(target) == h:
                target.unlink()
        ini_path.write_bytes(ini_before)
        for k, v in old_env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v


_F = r'([-\d.]+)'
LOCATED = re.compile(rf'world=\({_F} {_F} {_F}\) normal=\({_F} {_F} {_F}\) '
                     rf'uaxis=\({_F} {_F} {_F}\) vaxis=\({_F} {_F} {_F}\) '
                     rf'u=\[{_F} {_F}\] v=\[{_F} {_F}\] cam=\({_F} {_F} {_F}\)')


def parse_located(lines):
    out = []
    for line in lines:
        m = LOCATED.search(line)
        if m:
            v = [float(x) for x in m.groups()]
            out.append({'world': v[0:3], 'normal': v[3:6], 'uaxis': v[6:9], 'vaxis': v[9:12],
                        'u': v[12:14], 'v': v[14:16], 'cam': v[16:19]})
    return out


def probe_coverage(png):
    """Screen fraction showing saturated false-colour mips (diagnostic probe runs only)."""
    a = np.asarray(Image.open(png).convert('RGB'), dtype=np.int16)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx = a.max(2)
    sat = (mx - a.min(2)) > np.maximum(10, mx * 0.5)
    return {'mip0_red': float((sat & (r == mx) & (g < r * 0.5) & (b < r * 0.5)).mean()),
            'mip1_green': float((sat & (g == mx) & (r < g * 0.5) & (b < g * 0.5)).mean()),
            'mip2_blue': float((sat & (b == mx) & (r < b * 0.5) & (g < b * 0.5)).mean()),
            'any_probe': float(sat.mean())}


def make_slot_bmp(directory):
    """Our own flat-grey 256x256 8-bit placeholder imported as WoTModM31.Review.Slot0..7.

    python -c "import capture; capture.make_slot_bmp('<dir>')"  then
    python -m wotlab build experiments/packages/WoTModM31 --assets <dir>
    """
    path = Path(directory) / 'wotmod_m31_slot.bmp'
    path.parent.mkdir(parents=True, exist_ok=True)
    im = Image.new('P', (256, 256), 0)
    im.putpalette([128, 128, 128] * 256)
    im.save(path)
    return path
