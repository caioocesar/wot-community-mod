"""M3.1 owner review: identical-camera in-game matrix, comparison sheets, local HTML gallery.

    python review.py matrix  --out <private>/m3_1 [--names original A2 B C1 C2 C3] [--width/--height] [--probe]
    python review.py sheets  --out <private>/m3_1 --manifest <private>/m3_1/ingame-1920x1080.json
    python review.py gallery --out <private>/m3_1

Every candidate is delivered through HDTextures as the override of the actual material;
the unlit panels show the same texture object as the floor. Sheets are built from GAME
SCREENSHOTS; the gallery references private files by relative path and is never published.
Run with PYTHONPATH=tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import html
import json
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3-retexturing'))
from workflow import safe_dir, save_json  # noqa: E402

import rig  # noqa: E402
from capture import run_plan, TEXTURE, probe_coverage, step  # noqa: E402

PRIVATE = (CACHE_DIR / 'private')
SOURCES = {'original': None, 'A2': PRIVATE / 'm3' / 'A2.png', 'B': PRIVATE / 'm3' / 'B.png'}
TITLES = {'original': 'Original (256 P8)', 'A2': 'M3 A2 (prior)', 'B': 'M3 B (prior)',
          'C1': 'C1 conservative', 'C2': 'C2 balanced', 'C3': 'C3 high-detail'}
FLOOR = ['gameplay', 'oblique', 'cross', 'close', 'top', 'wide']
PANELS = ['panel-1x1', 'panel-detail', 'panel-2x2', 'panel-4x4']


def plan():
    o, yaw = rig.PANEL_ORIGIN, rig.PANEL_YAW
    return rig.floor_steps() + [
        step('panel-1x1', o, 0, yaw, 0, 1, 1, 400.0, 230.0),
        step('panel-detail', o, 0, yaw, 0, 1, 1, 427.0, 200.0),   # ~1:1 texels for 2048 at 1080p
        step('panel-2x2', o, 0, yaw, 0, 2, 1, 205.0, 230.0),
        step('panel-4x4', o, 0, yaw, 0, 4, 1, 105.0, 230.0)]


def source_of(out, name):
    return SOURCES[name] if name in SOURCES else out / f'{name}.png'


def matrix(out, names, width, height, probe=False, label='', settle=0.8):
    tag = f'{width}x{height}' + ('-probe' if probe else '') + (f'-{label}' if label else '')
    manifest = out / f'ingame-{tag}.json'
    runs = json.loads(manifest.read_text()) if manifest.exists() else {}
    for name in names:
        src = source_of(out, name)
        overrides = {TEXTURE: src} if src else {}
        env = {'WOT_HD_MIP_PROBE': TEXTURE} if probe else {}
        entry = run_plan(f'm31-{name}-{tag}', plan(), overrides, env, width, height, settle,
                         panel_textures=[TEXTURE])
        entry['name'] = name
        if probe:
            entry['probe_coverage'] = {k: probe_coverage(v) for k, v in entry['shots'].items()}
        runs[name] = entry
        save_json(manifest, runs)
        print(name, 'ok', entry['evidence'], flush=True)
    poses = {n: [re.sub(r'^.*?(step=)', r'\1', l) for l in r['step_log']] for n, r in runs.items()}
    first = next(iter(poses.values()))
    if any(p != first for p in poses.values()):
        raise RuntimeError('camera sequences differ between runs')
    return manifest


def _label(img, text):
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, img.width, 22), fill=(18, 18, 18))
    d.text((6, 5), text, fill=(235, 235, 235))
    return img


def grid(tiles, cols, tile_size):
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new('RGB', (cols * tile_size[0], rows * tile_size[1]), (18, 18, 18))
    for i, (title, im) in enumerate(tiles):
        t = _label(im.resize(tile_size, Image.Resampling.LANCZOS) if im.size != tile_size else im.copy(), title)
        sheet.paste(t, ((i % cols) * tile_size[0], (i // cols) * tile_size[1]))
    return sheet


def framing(runs, reference='original', floor=0.8):
    """Logged poses are not proof of framing: correlate each frame (grey, 96x54, mean
    removed) with the reference run. Lightmapped floor views must exceed `floor`."""
    import numpy as np

    def grey(path):
        a = np.asarray(Image.open(path).convert('L').resize((96, 54)), dtype=np.float32)
        return a - a.mean()
    ref = runs[reference]['shots']
    report, bad = {}, []
    for name, entry in runs.items():
        report[name] = {}
        for pose, path in entry['shots'].items():
            a, b = grey(ref[pose]), grey(path)
            r = float((a * b).sum() / max(np.sqrt((a * a).sum() * (b * b).sum()), 1e-6))
            report[name][pose] = round(r, 3)
            if pose in FLOOR and r < floor:
                bad.append(f'{name}:{pose}={r:.2f}')
    return report, bad


def sheets(out, manifest):
    runs = json.loads(Path(manifest).read_text())
    corr, bad = framing(runs)
    save_json(out / 'review' / 'framing.json', corr) if (out / 'review').exists() else None
    if bad:
        raise RuntimeError('frames differ from the reference camera, re-run: ' + ', '.join(bad))
    names = list(runs)
    rv = safe_dir(out / 'review')
    made = {}
    shots = {n: {k: Image.open(v).convert('RGB') for k, v in runs[n]['shots'].items()} for n in names}
    w, h = runs[names[0]]['resolution']
    for pose in FLOOR + PANELS:
        tiles = [(f'{TITLES.get(n, n)} - {pose}', shots[n][pose]) for n in names]
        path = rv / f'pose-{pose}.png'
        grid(tiles, 3, (w // 3, h // 3)).save(path)
        made[pose] = path.name
    # 1:1 engine pixels (no resampling): centre crops.
    def crops(pose, cw, ch, name):
        tiles = []
        for n in names:
            im = shots[n][pose]
            x0, y0 = (im.width - cw) // 2, (im.height - ch) // 2
            tiles.append((f'{TITLES.get(n, n)} - {pose} (1:1 engine pixels)', im.crop((x0, y0, x0 + cw, y0 + ch))))
        path = rv / name
        grid(tiles, 3, (cw, ch)).save(path)
        return path.name
    made['detail-1to1'] = crops('panel-detail', 640, 480, 'detail-1to1.png')
    made['close-1to1'] = crops('close', 640, 480, 'close-floor-1to1.png')
    made['top-1to1'] = crops('top', 640, 480, 'top-floor-1to1.png')
    # Gameplay distance: lower half of the standing view, where the material is.
    tiles = [(f'{TITLES.get(n, n)} - gameplay distance', shots[n]['gameplay'].crop((0, h // 2, w, h))) for n in names]
    grid(tiles, 2, (w // 2, h // 4)).save(rv / 'gameplay-distance.png')
    made['gameplay-distance'] = 'gameplay-distance.png'
    prior = [n for n in names if n in ('original', 'A2', 'B')]
    if len(prior) > 1:
        tiles = [(f'{TITLES[n]} - {p}', shots[n][p]) for p in ('gameplay', 'top', 'panel-detail') for n in prior]
        grid(tiles, len(prior), (w // 3, h // 3)).save(rv / 'prior-original-A2-B.png')
        made['prior'] = 'prior-original-A2-B.png'
    save_json(rv / 'sheets.json', {'manifest': str(manifest), 'names': names, 'sheets': made})
    print(json.dumps(made, indent=1))


def gallery(out):
    """Local, offline HTML page with relative links into this private folder only."""
    rv = out / 'review'
    meta = json.loads((rv / 'sheets.json').read_text())
    cand = json.loads((out / 'candidates.json').read_text()) if (out / 'candidates.json').exists() else {}
    perf = json.loads((out / 'performance.json').read_text()) if (out / 'performance.json').exists() else {}
    verdicts = json.loads((out / 'visual-review.json').read_text()) if (out / 'visual-review.json').exists() else {}
    s = meta['sheets']

    def img(name, caption):
        return (f'<figure><a href="{html.escape(name)}"><img src="{html.escape(name)}" loading="lazy"></a>'
                f'<figcaption>{html.escape(caption)}</figcaption></figure>')

    def raw(name, caption):
        return img('../' + name, caption) if (out / name).exists() else ''

    rows = ''
    for n, r in cand.items():
        if n.startswith('_'):
            continue
        m = r['metrics']
        rows += (f'<tr><td>{n}</td><td>{m["mean_lab_shift"]:.2f}</td><td>{m["lum_hist_l1"]:.3f}</td>'
                 f'<td>{m["chroma_hist_l1"]:.3f}</td><td>{m["source_edge_correlation_x"]:.3f}</td>'
                 f'<td>{r["region_stats"]["core"]["fine_detail_std"]}</td>'
                 f'<td>{r["seam"]["border_jump_x_full"]:.1f} / {r["seam"]["interior_jump_x_p95_full"]:.1f}</td></tr>')
    vrows = ''.join(f'<tr><td>{html.escape(k)}</td><td>{html.escape(v.get("verdict", ""))}</td>'
                    f'<td>{html.escape(v.get("notes", ""))}</td></tr>' for k, v in verdicts.items())
    sections = [
        ('1. Original vs all candidates (identical cameras, in game)',
         ''.join(img(s[p], p) for p in ('gameplay', 'oblique', 'cross', 'top', 'close', 'wide'))),
        ('2. Original vs previous A2 / B', img(s['prior'], 'Original, M3 A2, M3 B') if 'prior' in s else ''),
        ('3. Enlarged stone detail (1:1 engine pixels)',
         img(s['detail-1to1'], 'Unlit panel, ~1 texel per pixel for 2048 overrides')
         + img(s['close-1to1'], 'Lightmapped floor, close camera') + img(s['top-1to1'], 'Lightmapped floor, top-down')),
        ('4. 2x2 tiling', img(s['panel-2x2'], 'In-engine unlit 2x2')
         + ''.join(raw(f'{n}-2x2.png', f'{n} raw 2x2 sheet') for n in ('C1', 'C2', 'C3'))),
        ('5. 4x4 tiling', img(s['panel-4x4'], 'In-engine unlit 4x4')
         + ''.join(raw(f'{n}-4x4.png', f'{n} raw 4x4 sheet') for n in ('C1', 'C2', 'C3'))
         + ''.join(raw(f'{n}-offset.png', f'{n} half-period offset (seam check)') for n in ('C1', 'C2', 'C3'))),
        ('6. In-game screenshots (full resolution)',
         img(s['panel-1x1'], 'Unlit 1x1 overview') + '<p>Full-resolution captures: see the evidence folders listed in '
         '<code>ingame-*.json</code>.</p>'),
        ('7. Gameplay-distance side by side', img(s['gameplay-distance'], 'Standing eye height, lower half of view')),
        ('Structure (Stage A) and optional maps',
         raw('structure-preview.png', 'Stage A false-colour structure: stones, light joints (white), strip (blue)')
         + ''.join(raw(f'C2-{k}.png', f'C2 optional {k} (not used by the renderer)') for k in ('height', 'normal', 'roughness', 'ao'))),
    ]
    body = ''.join(f'<section><h2>{html.escape(t)}</h2><div class="g">{c}</div></section>' for t, c in sections)
    perf_html = f'<pre>{html.escape(json.dumps(perf, indent=1)[:6000])}</pre>' if perf else ''
    page = f'''<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>M3.1 Review</title>
<style>:root{{--bg:#111;--fg:#e6e6e6;--mut:#9a9a9a;--line:#2a2a2a}}
body{{background:var(--bg);color:var(--fg);font:14px/1.5 system-ui,sans-serif;margin:0 auto;max-width:1600px;padding:16px}}
h1{{font-size:22px}}h2{{font-size:17px;border-bottom:1px solid var(--line);padding-bottom:4px;margin-top:32px}}
.g{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,720px),1fr));gap:12px}}
figure{{margin:0}}img{{width:100%;height:auto;display:block;border:1px solid var(--line)}}
figcaption{{color:var(--mut);font-size:12px}}table{{border-collapse:collapse}}td,th{{border:1px solid var(--line);padding:3px 8px}}
.warn{{border:1px solid #6b5a22;background:#1d1a10;padding:8px 12px}}</style></head><body>
<h1>Milestone 3.1 - Shadar Logoth floor (MordethT.SurfaceFloor.StonStre4801c1)</h1>
<p class="warn">PRIVATE local review of proprietary-derived images. Do not upload or share.
Artistic acceptance: <b>PENDING owner review</b>. Agent notes are not approval.</p>
<h2>Metrics (numbers never approve art)</h2>
<table><tr><th>candidate</th><th>mean Lab shift</th><th>L hist L1</th><th>chroma hist L1</th><th>edge corr.</th>
<th>stone fine-detail std</th><th>wrap jump / interior p95</th></tr>{rows}</table>
<h2>Agent visual notes (owner decides)</h2><table><tr><th>candidate</th><th>agent verdict</th><th>notes</th></tr>{vrows}</table>
{body}<h2>Performance</h2>{perf_html}</body></html>'''
    (rv / 'index.html').write_text(page, encoding='utf-8')
    print(rv / 'index.html')


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('action', choices=['matrix', 'sheets', 'gallery'])
    ap.add_argument('--out', type=Path, required=True)
    ap.add_argument('--names', nargs='+', default=['original', 'A2', 'B', 'C1', 'C2', 'C3'])
    ap.add_argument('--width', type=int, default=1920)
    ap.add_argument('--height', type=int, default=1080)
    ap.add_argument('--probe', action='store_true')
    ap.add_argument('--label', default='')
    ap.add_argument('--manifest', type=Path)
    a = ap.parse_args()
    o = safe_dir(a.out)
    if a.action == 'matrix':
        matrix(o, a.names, a.width, a.height, a.probe, a.label)
    elif a.action == 'sheets':
        sheets(o, a.manifest)
    else:
        gallery(o)
