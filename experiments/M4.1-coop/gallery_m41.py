"""M4.1 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

Writes an `evidence-gallery/1` manifest (AssetPipeline's read-only external evidence galleries, owner
authorization 2026-10-20) plus reduced JPEGs, and a standalone HTML page next to it:

    python gallery_m41.py   # -> <cache>/private/galleries/wot-m4.1/{gallery.json,index.html,img/}

Sections pick the newest evidence run of each label; captions say what the frame shows and what to judge.
Every visual item is PENDING_OWNER_REVIEW: a gallery is evidence, not approval.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import datetime as dt
import html
import json
from pathlib import Path

from PIL import Image

EVIDENCE = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/galleries/wot-m4.1')
IMG = OUT / 'img'


def newest(label: str) -> Path | None:
    runs = sorted(d for d in EVIDENCE.glob(f'*-{label}') if d.is_dir())
    return runs[-1] if runs else None


def shots(label: str) -> list[Path]:
    d = newest(label)
    if not d:
        return []
    files = sorted(d.glob('*.png'))
    if not files:   # multiplayer runs keep the shots per client
        files = sorted(d.glob('**/*.png'))
    return files


def reduce(p: Path, width: int, suffix: str) -> str:
    IMG.mkdir(parents=True, exist_ok=True)
    name = f'{p.parent.name}-{p.stem}{suffix}.jpg'
    dst = IMG / name
    if not dst.exists():
        im = Image.open(p).convert('RGB')
        im.thumbnail((width, width))
        im.save(dst, quality=86)
    return f'img/{name}'


def item(p: Path, caption: str, labels: list[str]) -> dict:
    return {'file': reduce(p, 960, ''), 'full': reduce(p, 2560, '_full'), 'caption': caption, 'labels': labels}


def pick(files: list[Path], idx: list[int]) -> list[Path]:
    return [files[i] for i in idx if 0 <= i < len(files)]


def sections() -> list[dict]:
    out = []
    # final build: ward, refusal and exhaustion frames; the Fire Stream frames come from the earlier saidin run
    # (same textures and code for the stream; its exhaustion frames used the too-dark first version and are
    # left out on purpose)
    run = EVIDENCE / '20261020-221416-m41-solo-saidin'
    fire_run = EVIDENCE / '20261020-215254-m41-solo-saidin'
    sd = sorted(run.glob('*.png'))
    fire = sorted(fire_run.glob('*.png'))
    if sd:
        caps = ['Holding saidin + Spirit Ward just woven: woven knots on the ground ring, ward timer bar at the left',
                "Behind view: saidin's turbulent warm-white crackle, the ward's dome threads",
                'Spirit Ward pressed again: refused - red pulse on slot 7 and "NOT READY YET" above the bar',
                'Exhausted (forced by the test) + a refused Lance: dimmed view, "EXHAUSTED" state line',
                'Exhaustion: the Source returns in 1 s',
                'Exhaustion ending']
        out.append({'title': '1. Spirit Ward, refused casts and exhaustion (saidin, first person)',
                    'text': 'Key 7 lays the ward at your feet: defenders inside take 40 % less damage and heal, Shadowspawn '
                            'inside are seared. Judge: does it read as a protected place; are the HUD messages clear?',
                    'items': [item(p, c, ['saidin', 'Spirit Ward', 'HUD']) for p, c in zip(sd[:6], caps)]})
    if fire:
        caps = {6: 'Fire Stream on a Trolloc (wave 1): flames, embers, warm light on the stones',
                7: 'Fire Stream on a Trolloc at the wall',
                8: "Fire Stream with the Myrddraal's attacks (purple sparks are the Myrddraal's, not ours)",
                9: 'Fire Stream at range on the Myrddraal (wave 2)',
                10: 'Fire Stream at range, second burst',
                11: 'Fire Stream at range, third burst',
                12: 'Low health under the Myrddraal attacks while pouring fire'}
        out.append({'title': '2. Fire Stream (saidin, first person)',
                    'text': 'Key 6: a cone of flame for 2.4 s that follows your aim (press again to stop). The red screen tint '
                            'is the original game damage flash. Judge: does fire read as fire, and does it hide too much?',
                    'items': [item(fire[i], c, ['saidin', 'Fire Stream']) for i, c in caps.items() if i < len(fire)]})
    sr = shots('m41-solo-saidar2')
    if sr:
        out.append({'title': '3. The same weaves with saidar (solo)',
                    'text': 'Neutral-white, calm source threads around the same weaves. Compare with sections 1-2.',
                    'items': [item(p, f'saidar - frame {i + 1}', ['saidar', 'M4.1']) for i, p in enumerate(sr[:9])]})
    fog = shots('m41-fogab3')
    if fog:
        caps = ['Night mist OFF (same camera)', 'Mist of wave 1', 'Mist of the last wave', 'Mist while Mashadar hunts',
                'Original 1999 look (F7) for reference']
        out.append({'title': '4. Night mist progression (F9 compares, F7 = original)',
                    'text': 'Fixed camera in the corridor; only the renderer\'s distance mist changes. Moonlit grey, no colour '
                            'tint. Judge: atmosphere vs. readability.',
                    'items': [item(p, c, ['atmosphere', 'M4.1']) for p, c in zip(fog[:5], caps)]})
    mp = shots('m41-mp-vfx2')
    if mp:
        out.append({'title': '5. Four channelers (multiplayer loopback)',
                    'text': 'Observer view of saidar/saidar/saidin players, circle stream, real wave. Loopback only - not LAN.',
                    'items': [item(p, f'four-player VFX - frame {i + 1}', ['multiplayer']) for i, p in enumerate(mp[:6])]})
    return out


def write_html(manifest: dict):
    parts = [f'<h1>{html.escape(manifest["title"])}</h1><p>{html.escape(manifest["subtitle"])}</p>'
             f'<p class="warn">{manifest["rights"]} - never publish. Art status: {manifest["art_status"]}.</p>']
    for s in manifest['sections']:
        cells = ''.join(f'<figure><a href="{i["full"]}"><img src="{i["file"]}" loading="lazy"></a>'
                        f'<figcaption>{html.escape(i["caption"])}</figcaption></figure>' for i in s['items'])
        parts.append(f'<section><h2>{html.escape(s["title"])}</h2><p>{html.escape(s["text"])}</p><div class="g">{cells}</div></section>')
    page = ('<!doctype html><meta charset="utf-8"><title>WoT M4.1 review</title><style>'
            'body{background:#111;color:#ddd;font:15px Georgia,serif;margin:24px}.g{display:grid;'
            'grid-template-columns:repeat(auto-fill,minmax(420px,1fr));gap:12px}img{width:100%}'
            'figure{margin:0}figcaption{font-size:13px;color:#aaa}.warn{color:#e9a}</style>' + ''.join(parts))
    (OUT / 'index.html').write_text(page, encoding='utf-8')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.1',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.1 review captures',
                'subtitle': 'Fire Stream, Spirit Ward, HUD feedback, night mist, multiplayer. In-game, WoTD3D11Drv, 1920x1080, '
                            'invisible desktop. Play the build to judge; screenshots are not approval.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': sections()}
    (OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    write_html(manifest)
    print(json.dumps({'gallery': str(OUT / 'gallery.json'), 'sections': len(manifest['sections']),
                      'items': sum(len(s['items']) for s in manifest['sections'])}, indent=1))


if __name__ == '__main__':
    main()
