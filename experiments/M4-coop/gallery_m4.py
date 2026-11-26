"""M4 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

    python gallery_m4.py     # -> <cache>/private/m4/review/index.html
Sections pick the newest evidence run of each label. Images are reduced JPEGs next to the page.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import html
import json
from pathlib import Path

from PIL import Image

EVIDENCE = (CACHE_DIR / 'evidence')
PRIVATE = (CACHE_DIR / 'private/m4')
OUT = PRIVATE / 'review'
IMG = OUT / 'img'


def newest(label):
    runs = sorted(EVIDENCE.glob(f'*-{label}'))
    return runs[-1] if runs else None


def shots(label, pick=None):
    d = newest(label)
    if not d:
        return []
    files = sorted(d.glob('*.png'))
    if pick is not None:
        files = [files[i] for i in pick if i < len(files)]
    return files


def thumb(p: Path, width=1280) -> str:
    IMG.mkdir(parents=True, exist_ok=True)
    name = f'{p.parent.name}-{p.stem}.jpg'
    dst = IMG / name
    if not dst.exists():
        im = Image.open(p).convert('RGB')
        im.thumbnail((width, width))
        im.save(dst, quality=88)
    return f'img/{name}'


def section(title, text, images, cols=2):
    cells = ''.join(f'<figure><a href="{thumb(p, 2560)}"><img src="{thumb(p)}" loading="lazy"></a>'
                    f'<figcaption>{html.escape(cap)}</figcaption></figure>' for p, cap in images)
    return (f'<section><h2>{html.escape(title)}</h2><p>{text}</p>'
            f'<div class="grid c{cols}">{cells}</div></section>')


def main():
    parts = []
    ui_in, ui_ar = shots('m4-ui-saidin'), shots('m4-ui-saidar')
    parts.append(section('1. HUD and first-person One Power (saidar)',
                         'Before embracing (controls shown once), holding the Source (edge glow, threads, motes at the hands), '
                         'Air Shield + cooldowns, wave, fallen. Nothing covers the centre of the view.',
                         [(p, p.name) for p in ui_ar[:2] + ui_ar[2:3] + ui_ar[5:6]]))
    parts.append(section('2. First person (saidin) - turbulent warm-white arcs', 'Same states with saidin.',
                         [(p, p.name) for p in ui_in[1:3] + ui_in[5:7]]))
    vfx = shots('m4-mp-vfx2')
    parts.append(section('3. Third person, four players (saidar, saidar, saidin) - auras, shield, circle, wave',
                         'Observer P1 in first person at ~420 units. Circle: P2 leads P3 and P4 - streams flow to the leader, '
                         'ring above the leader.', [(p, p.name) for p in vfx[1:3] + vfx[4:6] + vfx[8:14]], cols=2))
    menu = shots('m4-menu-host')
    parts.append(section('4. Front end: main menu, Cooperative Survival, host, lobby, results',
                         'Without console commands: main menu entry, source choice, host settings, lobby, results.',
                         [(p, p.name) for p in menu], cols=2))
    lob = shots('m4-mp-lobby')
    parts.append(section('5. Four-player lobby (host view / non-host view) and victory', '',
                         [(p, p.name) for p in lob[:4]], cols=2))
    cap = json.loads((PRIVATE / 'c3-captures.json').read_text()) if (PRIVATE / 'c3-captures.json').exists() else {}
    if cap:
        for view in ('court-wide', 'court-close', 'court-side', 'court-back', 'court-floor-close', 'court-pillar-close'):
            imgs = [(Path(cap[c]['shots'][view]), f'{c} - {view} (luma {cap[c]["luma"][view]})')
                    for c in ('original', 'moonlight-only', 'remaster', 'remaster-neutral') if c in cap and view in cap[c]['shots']]
            parts.append(section(f'6. Courtyard remaster - {view}',
                                 'Identical camera: original 1999 look (renderer original path), moonlight 0.20 only, '
                                 'moonlight + remastered floor/wall/carved pillar/border (scan-guided HD albedo + normal maps), '
                                 'neutral light (material view).', imgs, cols=2))
    sweep = json.loads((PRIVATE / 'c1-sweep.json').read_text()) if (PRIVATE / 'c1-sweep.json').exists() else {}
    if sweep:
        parts.append(section('7. Moonlight intensity (court-wide)', 'original, 0.065 (M3.3), 0.15, 0.30 - the co-op profile uses 0.20.',
                             [(Path(sweep[c]['shots']['court-wide']), c) for c in ('original', 'moon-0.065', 'moon-0.15', 'moon-0.30') if c in sweep]))
    mash = shots('m4-mash-arena')
    parts.append(section('8. Mashadar (last wave, solo test)', 'The tentacle wakes, crawls to the defender; on contact the game\'s own fog.',
                         [(p, p.name) for p in mash[4:8]]))
    page = f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>M4 Owner Review</title><style>
:root{{--bg:#111316;--fg:#e8e4dc;--mut:#a9a39a;--card:#1b1e22}}
body{{background:var(--bg);color:var(--fg);font:15px/1.5 Georgia,serif;margin:0;padding:16px}}
h1{{font-weight:600;letter-spacing:.04em}} h2{{margin-top:2em;border-bottom:1px solid #333;padding-bottom:.3em}}
p{{color:var(--mut);max-width:70em}} .grid{{display:grid;gap:12px}} .c2{{grid-template-columns:repeat(auto-fit,minmax(min(100%,560px),1fr))}}
figure{{margin:0;background:var(--card);padding:6px}} img{{width:100%;height:auto;display:block}} figcaption{{color:var(--mut);font-size:12px;padding-top:4px}}
</style></head><body><h1>Wheel of Time Community Mod - Milestone 4 review (local, private)</h1>
<p>Game-derived captures: never upload or share. Click an image for the full size. Nothing here is approved; the owner decides.</p>
{''.join(parts)}</body></html>'''
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'index.html').write_text(page, encoding='utf-8')
    print(OUT / 'index.html')


if __name__ == '__main__':
    main()
