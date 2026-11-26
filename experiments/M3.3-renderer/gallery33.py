"""Local review gallery for M3.3 (never uploaded): private m3_3/review/index.html."""
from __future__ import annotations

from wotpaths import CACHE_DIR
import html
import json
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common33 as c  # noqa: E402

REV = c.OUT / 'review'


def label(im, text):
    im = im.copy()
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 10 + 7 * len(text), 20], fill=(0, 0, 0))
    d.text((5, 4), text, fill=(255, 255, 255))
    return im


def grid(cells, cols, w, h, name, crop=None):
    rows = (len(cells) + cols - 1) // cols
    s = Image.new('RGB', (cols * w, rows * h), (16, 16, 16))
    for i, (path, text) in enumerate(cells):
        im = Image.open(path).convert('RGB')
        if crop:
            im = im.crop(crop)
        s.paste(label(im.resize((w, h), Image.Resampling.LANCZOS), text), ((i % cols) * w, (i // cols) * h))
    out = REV / name
    s.save(out)
    return out.name


def load(name):
    p = c.OUT / name
    return json.loads(p.read_text()) if p.exists() else {}


def main():
    if REV.exists():
        shutil.rmtree(REV)
    REV.mkdir(parents=True)
    sections = []
    b4 = load('b4-consistency.json')
    conds = [k for k in ('original', 'moon-bsp-only', 'moon-bsp-meshes', 'control-m32-fill-unshadowed') if k in b4]
    if conds:
        for shot in ('court-wide', 'court-close', 'court-back', 'gameplay', 'top'):
            imgs = [grid([(b4[k]['shots'][shot], k) for k in conds], 2, 960, 540, f'b4-{shot}.png')]
            sections.append((f'B4 lighting consistency — {shot}', 'Identical camera and frozen characters. Original | moon on BSP only | '
                             'moon on BSP + characters | control: M3.2 unshadowed fill (leaks indoors).', imgs))
        for shot in ('court-close',):
            imgs = [grid([(b4[k]['shots'][shot], k + ' x2.5') for k in conds], 2, 960, 540, f'b4-{shot}-bright.png')]
            # brightened copy for judging the dark range on ordinary monitors
            im = Image.open(REV / imgs[0]).point(lambda v: min(255, int(v * 2.5)))
            im.save(REV / imgs[0])
            sections.append(('B4 — brightened x2.5 (inspection aid only)', 'Same frames, display gain only.', imgs))
    cv = load('c-vfx.json')
    for k, note in (('auras', 'Left: saidar (neutral white, smooth spirals). Right: saidin (warm white, turbulent crackle).'),
                    ('auras time-lapse', '0.1 s apart: motion character.'),
                    ('air-shield', 'Air Shield: pale Air streak rings (element layer) + source threads.'),
                    ('air-shield time-lapse', '0.1 s apart.'),
                    ('aura+shield', 'Both together.'),
                    ('swapped-sources', 'Control: saidin on the left model, saidar on the right - the look follows the source.'),
                    ('no-fx', 'Reference without effects.'),
                    ('auras 2560x1440', '1440p.')):
        if k in cv:
            cells = [(p, f'{k} {s}') for s, p in cv[k]['shots'].items()]
            sections.append((f'C — {k}', note, [grid(cells, 2 if len(cells) <= 4 else 3, 960 if len(cells) <= 4 else 640,
                                                      540 if len(cells) <= 4 else 360, f'c-{k.replace(" ", "-")}.png')]))
    b3 = load('b3-meshnm.json')
    for k in ('off', 'on', 'on-worldnormal', 'on-real-light'):
        if k in b3:
            sections.append((f'B3 mesh normal-map prototype — {k}', 'Diagnostic dome map on the Trolloc skin (technical fixture, not art).',
                             [grid([(p, f'{k} {s}') for s, p in b3[k]['shots'].items()], 3, 640, 360, f'b3-{k}.png')]))
    ev = (CACHE_DIR / 'evidence')
    for pattern, title, note in (('*-m33-mp-vfx', 'C — multiplayer (4 loopback clients)', "P1's third-person view: the other "
                                  'players auras and Air Shields, spawned on this client from replicated state.'),
                                 ('*-m33-menu-test', 'D — front-end menu prototype', 'Original main menu with the appended entry; '
                                  'the original arena server screen opened by it (GameClass = CoopGame).')):
        dirs = sorted(ev.glob(pattern))
        if dirs:
            shots = sorted(dirs[-1].glob('*.png'))
            sections.append((title, note, [grid([(s_, s_.stem) for s_ in shots], 2, 960, 540, f'{pattern.strip("*-")}.png')]))
    body = ['<!doctype html><meta charset="utf-8"><title>M3.3 review</title>',
            '<style>body{background:#111;color:#ddd;font:14px sans-serif;margin:16px}img{max-width:100%;display:block;margin:6px 0 24px}</style>',
            '<h1>M3.3 review (private, local only)</h1><p>Nothing here is approved. Technical fixtures are labelled.</p>']
    for title, note, imgs in sections:
        body.append(f'<h2>{html.escape(title)}</h2><p>{html.escape(note)}</p>')
        body += [f'<img src="{html.escape(i)}">' for i in imgs]
    (REV / 'index.html').write_text('\n'.join(body), encoding='utf-8')
    print('gallery', REV / 'index.html', len(sections), 'sections')


if __name__ == '__main__':
    main()
