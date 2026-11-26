"""M3.2 Track C: identical-camera captures, controls, panels, mip proof, performance, gallery.

    python review32.py matrix  [--width 1920 --height 1080] [--only name ...]
    python review32.py panels                  # unlit albedo / normal-map panels
    python review32.py probe                   # false-colour mip proof (C2)
    python review32.py perf    [--seconds 60]  # steady state + material load timings
    python review32.py gallery                 # <private m3_2>/review/index.html (local only)
Run with PYTHONPATH=tools and the M3.2 WoTD3D11Drv applied. Everything stays private.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import html
import json
import re
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import capture32 as cap  # noqa: E402

sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3.1-retexturing'))
import rig  # noqa: E402

OUT = (CACHE_DIR / 'private/m3_2')
CAND = OUT / 'candidates'
M31_C2 = (CACHE_DIR / 'private/m3_1/C2.png')
NEUTRAL = '1 0.3 0.8 0.3 1'                       # world dir towards the light, ambient, intensity
FILL = '0.045 0.05 0.065 -0.5 0.35 0.8'           # modest moonlight fill (rgb, world dir)
RIDGE = dict(Projection='WorldXY', ProjectionScale='1 -1', ProjectionOffset='200 97.3',
             ProjectionMinNormalZ='0.999', ProjectionNormalX='-0.04 -0.005')
LIGHTING = {'L1': dict(Relief='1.0', ReliefAmbient='0.45'),   # relief on the original lighting
            'L2': dict(Relief='1.6', ReliefAmbient='0.3')}    # + stronger relief (and the fill)


def material(c, normal=True, lighting='L1', extra=None):
    keys = {'Albedo': f'M32_{c}.albedo.png'}
    if normal:
        keys.update(Normal=f'M32_{c}.normal.png', NormalConvention='OpenGL', **LIGHTING[lighting])
    keys.update(extra or {})
    files = {f'{cap.TEXTURE}.material.ini': cap.descriptor_text(**keys),
             f'M32_{c}.albedo.png': CAND / f'{c}.albedo.png'}
    if normal:
        files[f'M32_{c}.normal.png'] = CAND / f'{c}.normal.png'
    return files


def conditions():
    """name -> (files, env, group). Groups: real (Arena_05 lighting), neutral, control."""
    out = {'original': ({}, {}, 'real'),
           'original+fill': ({}, {'WOT_FILL_LIGHT': FILL}, 'control')}
    for c in ('C1', 'C2', 'C3'):
        out[f'{c}-albedo'] = (material(c, normal=False), {}, 'real')
        out[f'{c}-nm'] = (material(c), {}, 'real')
        out[f'{c}-nm-lit'] = (material(c, lighting='L2'), {'WOT_FILL_LIGHT': FILL}, 'real')
    out['C2-nm-lit-ridge'] = (material('C2', lighting='L2', extra=RIDGE), {'WOT_FILL_LIGHT': FILL}, 'real')
    out['neutral-original'] = ({}, {'WOT_NM_NEUTRAL': NEUTRAL}, 'neutral')
    for c in ('C1', 'C2', 'C3'):
        out[f'neutral-{c}-albedo'] = (material(c, normal=False), {'WOT_NM_NEUTRAL': NEUTRAL}, 'neutral')
        out[f'neutral-{c}-nm'] = (material(c), {'WOT_NM_NEUTRAL': NEUTRAL}, 'neutral')
    return out


def save(name, data):
    p = OUT / name
    p.write_text(json.dumps(data, indent=1), encoding='utf-8')
    print('wrote', p)


def matrix(width, height, only):
    steps = rig.floor_steps()
    conds = conditions()
    names = only or list(conds)
    manifest_path = OUT / f'ingame-{width}x{height}.json'
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    refs = {}
    for name in names:
        files, env, group = conds[name]
        label = f'm32-{width}-{name}'
        ref_name = 'neutral-original' if group == 'neutral' else 'original'
        ref = refs.get(ref_name) or manifest.get(ref_name)
        # UV remaps change the large-scale layout on floor-filling poses: verified visually instead.
        if ref and name != ref_name and 'ridge' not in name:
            e = cap.run_checked(label, steps, ref, files=files, env=env, width=width, height=height)
        else:
            e = cap.run(label, steps, files=files, env=env, width=width, height=height)
        e['group'] = group
        manifest[name] = e
        refs[name] = e
        manifest_path.write_text(json.dumps(manifest, indent=1), encoding='utf-8')
    print('wrote', manifest_path)


def panels():
    """Unlit review panels: slot 0 = original texture itself, slots 1..3 = C1..C3 albedo,
    slot 4 = M3.1 C2, slot 5 = C2 normal map (shown as an image)."""
    slots = ['WoTModM31.Review.Slot0', 'WoTModM31.Review.Slot1', 'WoTModM31.Review.Slot2',
             'WoTModM31.Review.Slot3', 'WoTModM31.Review.Slot4', 'WoTModM31.Review.Slot5']
    textures = [cap.TEXTURE] + slots[1:]
    files = {f'{slots[1]}.png': CAND / 'C1.albedo.png', f'{slots[2]}.png': CAND / 'C2.albedo.png',
             f'{slots[3]}.png': CAND / 'C3.albedo.png', f'{slots[4]}.png': M31_C2,
             f'{slots[5]}.png': CAND / 'C2.normal.png'}
    steps = rig.panel_steps(6)
    e = cap.run('m32-panels', steps, files=files, panel_textures=textures + ['WoTModM31.Review.Slot6', 'WoTModM31.Review.Slot7'])
    e['slot_meaning'] = ['original (engine texture)', 'C1 albedo', 'C2 albedo', 'C3 albedo', 'M3.1 C2', 'C2 normal map']
    save('panels.json', e)


def probe():
    steps = rig.floor_steps()
    files = material('C2')
    e = cap.run('m32-probe-C2', steps, files=files, env={'WOT_HD_MIP_PROBE': cap.TEXTURE})
    sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3.1-retexturing'))
    from capture import probe_coverage
    e['coverage'] = {n: probe_coverage(p) for n, p in e['shots'].items()}
    save('probe.json', e)
    print(json.dumps(e['coverage'], indent=1))


NUM = r'([\d.]+)'


def perf(seconds):
    steps = [rig.floor_steps()[0]]
    res = {}
    for name in ('original', 'C2-albedo', 'C2-nm', 'C2-nm-lit'):
        files, env, _ = conditions()[name]
        e = cap.run(f'm32-steady-{name}-{seconds}s', steps, files=files, env=env, settle=seconds)
        rows = [l for l in e['renderer'] if 'periodic frames=' in l or 'exit frames=' in l]
        res[name] = {'evidence': e['evidence'], 'frame_lines': rows[-4:],
                     'gpu_lines': [l for l in e['renderer'] if 'gpu' in l.lower()][-3:],
                     'gpu_memory_mb': [float(m[1]) for l in e['renderer'] if (m := re.search(r'process-usage=([\d.]+)MB', l))],
                     'nm_lines': [l for l in e['renderer'] if 'normal-mapped' in l][-3:],
                     'load': [l for l in e['renderer'] + e['material'] if 'HD timing' in l or 'loaded normal' in l]}
        print(name, res[name]['frame_lines'][-1:], res[name]['gpu_memory_mb'][-2:], flush=True)
    save(f'steady-{seconds}s.json', res)


# ------------------------------------------------------------------------------- gallery

def label_img(im, text):
    im = im.copy()
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 8 + 7 * len(text), 18], fill=(0, 0, 0))
    d.text((4, 3), text, fill=(255, 255, 255))
    return im


def grid(cells, cols, size, path):
    w, h = size
    rows = (len(cells) + cols - 1) // cols
    s = Image.new('RGB', (cols * w, rows * h), (20, 20, 20))
    for k, (img, text) in enumerate(cells):
        im = Image.open(img).convert('RGB').resize((w, h), Image.Resampling.LANCZOS)
        s.paste(label_img(im, text), ((k % cols) * w, (k // cols) * h))
    s.save(path)
    return path


def crop_grid(cells, box, cols, path, scale=1):
    x0, y0, x1, y1 = box
    w, h = (x1 - x0) * scale, (y1 - y0) * scale
    rows = (len(cells) + cols - 1) // cols
    s = Image.new('RGB', (cols * w, rows * h), (20, 20, 20))
    for k, (img, text) in enumerate(cells):
        im = Image.open(img).convert('RGB').crop(box).resize((w, h), Image.Resampling.NEAREST)
        s.paste(label_img(im, text), ((k % cols) * w, (k // cols) * h))
    s.save(path)
    return path


def gallery():
    rev = OUT / 'review'
    if rev.exists():
        shutil.rmtree(rev)
    rev.mkdir()
    m = json.loads((OUT / 'ingame-1920x1080.json').read_text())
    hi = OUT / 'ingame-2560x1440.json'
    m14 = json.loads(hi.read_text()) if hi.exists() else {}
    sections = []

    def add(title, note, imgs):
        sections.append((title, note, [str(Path(i).name) for i in imgs]))

    poses = ['gameplay', 'oblique', 'cross', 'close', 'top', 'wide']
    # 1. Neutral light: the material itself
    imgs = []
    for pose in ('close', 'oblique', 'top'):
        cells = [(m[k]['shots'][pose], k) for k in ('neutral-original', 'neutral-C1-nm', 'neutral-C2-nm', 'neutral-C3-nm')]
        imgs.append(grid(cells, 2, (960, 540), rev / f'neutral-{pose}.png'))
    for pose in ('close',):
        cells = [(m[k]['shots'][pose], k) for k in ('neutral-C2-albedo', 'neutral-C2-nm', 'neutral-C3-albedo', 'neutral-C3-nm')]
        imgs.append(grid(cells, 2, (960, 540), rev / f'neutral-nm-vs-albedo-{pose}.png'))
    add('Condition 1 - neutral material lighting', 'WOT_NM_NEUTRAL: one directional light (+X, slightly +Y, 39 deg elevation) and 30 % ambient replace the lightmaps on every BSP surface. Same cameras. Evaluates the material, not the level.', imgs)
    # 2. Real Arena_05 lighting: controls per candidate
    imgs = []
    for pose in ('gameplay', 'close', 'oblique'):
        for c in ('C1', 'C2', 'C3'):
            cells = [(m[k]['shots'][pose], k) for k in ('original', f'{c}-albedo', f'{c}-nm', f'{c}-nm-lit')]
            imgs.append(grid(cells, 2, (960, 540), rev / f'real-{c}-{pose}.png'))
    add('Condition 2 - real Shadar Logoth lighting (controls)', 'Per candidate: original | HD albedo only | HD albedo + normal map (relief on the baked lighting) | + improved lighting (relief 1.6, ambient 0.3, modest global moonlight fill). One variable at a time.', imgs)
    # 3. Lighting alone vs material
    imgs = []
    for pose in ('gameplay', 'wide'):
        cells = [(m[k]['shots'][pose], k) for k in ('original', 'original+fill', 'C2-nm', 'C2-nm-lit')]
        imgs.append(grid(cells, 2, (960, 540), rev / f'lighting-control-{pose}.png'))
    add('Lighting control', 'The improved lighting applied to the ORIGINAL texture shows what lighting alone does; compare with C2.', imgs)
    # 4. Close-up detail crops (1:1 and 2x)
    imgs = []
    for pose, box in (('close', (640, 300, 1280, 660)), ('gameplay', (560, 700, 1360, 1060))):
        cells = [(m[k]['shots'][pose], k) for k in ('original', 'C1-nm-lit', 'C2-nm-lit', 'C3-nm-lit')]
        imgs.append(crop_grid(cells, box, 2, rev / f'crop-{pose}.png'))
        cells = [(m[k]['shots'][pose], k) for k in ('neutral-original', 'neutral-C1-nm', 'neutral-C2-nm', 'neutral-C3-nm')]
        imgs.append(crop_grid(cells, box, 2, rev / f'crop-neutral-{pose}.png'))
    add('Enlarged detail (1:1 crops of the captures)', 'Same pixels of the same cameras.', imgs)
    # 5. Gameplay distance and repetition
    imgs = []
    for pose in ('gameplay', 'wide', 'top', 'cross'):
        cells = [(m[k]['shots'][pose], k) for k in ('original', 'C1-nm-lit', 'C2-nm-lit', 'C3-nm-lit')]
        imgs.append(grid(cells, 2, (960, 540), rev / f'distance-{pose}.png'))
    add('Gameplay distance, oblique and repeated areas', 'wide/top show the patch repeating; the strip repeats by design (original composition).', imgs)
    # 6. UV discontinuity remap
    uvj = OUT / 'uv-variants.json'
    imgs = []
    if uvj.exists():
        u = json.loads(uvj.read_text())['runs']
        for kind in ('diag', 'orig'):
            cells = [(u[f'{kind}-{v}']['shots'][p], f'{kind} {v} {p}') for p in ('top', 'oblique') for v in ('texture', 'global', 'ridge')]
            imgs.append(grid(cells, 3, (640, 360), rev / f'uv-{kind}.png'))
    for pose in ('top', 'oblique'):
        cells = [(m[k]['shots'][pose], k) for k in ('C2-nm-lit', 'C2-nm-lit-ridge')]
        imgs.append(grid(cells, 2, (960, 540), rev / f'uv-c2-{pose}.png'))
    add('UV discontinuity (renderer material coordinates, no map edit)', 'texture = original BSP mapping (seam at the camber ridge); global = one planar projection (moves the curb strip into the street: rejected); ridge = inner-right facet remapped as the mirrored continuation of the inner-left facet (continuous, strip-free).', imgs)
    # 7. Tangent validation
    imgs = []
    for f in ('tangent_worldnormal.png', 'tangent_floordiag.png', 'tangent_mirror_compare.png'):
        if (OUT / 'diag' / f).exists():
            shutil.copy2(OUT / 'diag' / f, rev / f)
            imgs.append(rev / f)
    add('Tangent-space validation (our own diagnostic content)', 'Dome normal map on every BSP surface under a known light; world-normal colours; mirrored-U run.', imgs)
    # 8. Panels
    pj = OUT / 'panels.json'
    if pj.exists():
        pn = json.loads(pj.read_text())
        imgs = []
        for kind in ('detail', '2x2', '4x4'):
            cells = [(pn['shots'][f'slot{i}-{kind}'], f'{pn["slot_meaning"][i]} {kind}') for i in range(6)]
            imgs.append(grid(cells, 3, (640, 360), rev / f'panels-{kind}.png'))
        add('Unlit panels (albedo only; no lighting)', 'original | C1 | C2 | C3 | M3.1 C2 | C2 normal map.', imgs)
    # 9. 1440p
    if m14:
        imgs = []
        for pose in ('gameplay', 'close'):
            cells = [(m14[k]['shots'][pose], k) for k in m14]
            imgs.append(grid(cells, 2, (1280, 720), rev / f'1440-{pose}.png'))
        add('2560x1440', 'Same cameras at 1440p.', imgs)
    # 10. Mip proof
    pr = OUT / 'probe.json'
    if pr.exists():
        p = json.loads(pr.read_text())
        imgs = [grid([(p['shots'][n], f'{n} mip0 red {p["coverage"][n]["mip0_red"]:.2f} mip1 green {p["coverage"][n]["mip1_green"]:.2f}') for n in poses], 3, (640, 360), rev / 'mip-probe.png')]
        add('Mip selection proof (C2, false colour)', 'red = mip0, green = mip1, blue = mip2; the normal map uses the same coordinates and sampler.', imgs)
    body = []
    for title, note, imgs in sections:
        body.append(f'<h2>{html.escape(title)}</h2><p>{html.escape(note)}</p>')
        body += [f'<figure><a href="{i}"><img src="{i}" loading="lazy"></a><figcaption>{html.escape(i)}</figcaption></figure>' for i in imgs]
    page = ('<!doctype html><html><head><meta charset="utf-8"><title>M3.2 material review</title>'
            '<style>body{background:#111;color:#ddd;font:14px sans-serif;margin:16px}img{max-width:100%;border:1px solid #333}'
            'figure{margin:8px 0 24px}h2{color:#fff;border-bottom:1px solid #444}</style></head><body>'
            '<h1>WoT M3.2 - normal-mapped, scan-guided Shadar Logoth floor (PRIVATE, local only)</h1>'
            '<p>Original game-derived images: never upload. Artistic approval belongs to the owner; nothing here is approved.</p>'
            + '\n'.join(body) + '</body></html>')
    (rev / 'index.html').write_text(page, encoding='utf-8')
    print('gallery', rev / 'index.html', len(list(rev.glob('*.png'))), 'images')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['matrix', 'panels', 'probe', 'perf', 'gallery'])
    ap.add_argument('--width', type=int, default=1920)
    ap.add_argument('--height', type=int, default=1080)
    ap.add_argument('--only', nargs='*')
    ap.add_argument('--seconds', type=int, default=60)
    a = ap.parse_args()
    if a.cmd == 'matrix':
        matrix(a.width, a.height, a.only)
    elif a.cmd == 'panels':
        panels()
    elif a.cmd == 'probe':
        probe()
    elif a.cmd == 'perf':
        perf(a.seconds)
    else:
        gallery()


if __name__ == '__main__':
    main()
