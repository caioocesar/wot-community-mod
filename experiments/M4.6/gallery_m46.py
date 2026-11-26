"""M4.6 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

`evidence-gallery/1` manifest for AssetPipeline's read-only external evidence galleries (ADR-042) + reduced JPEGs and
index.html. Re-run after every capture set: the owner follows the progress in the dashboard.

    python gallery_m46.py   # -> <cache>/private/galleries/wot-m4.6/
Every visual item is PENDING_OWNER_REVIEW.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR, STRANDS_DIR
import datetime as dt
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
sys.path.insert(0, str(HERE.parent / 'M4.5'))
import gallery_m41 as g  # noqa: E402

g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.6')
g.IMG = g.OUT / 'img'
PRIVATE = (CACHE_DIR / 'private/m4_6')
WORK = PRIVATE / 'gallery'
EV = (CACHE_DIR / 'evidence')
AP_STRANDS = STRANDS_DIR


def latest(label: str) -> Path | None:
    runs = sorted(EV.glob(f'*-{label}'))
    return runs[-1] if runs else None


def pngs(label: str) -> list[Path]:
    d = latest(label)
    return sorted(d.glob('*.png')) if d else []


def pair(a: Path, b: Path, name: str, labels=('', '')) -> Path:
    WORK.mkdir(parents=True, exist_ok=True)
    A, B = Image.open(a).convert('RGB'), Image.open(b).convert('RGB')
    w, h = A.size
    s = Image.new('RGB', (w * 2 + 16, h), (12, 12, 12))
    s.paste(A, (0, 0))
    s.paste(B.resize((w, h)), (w + 16, 0))
    dr = ImageDraw.Draw(s)
    for i, t in enumerate(labels):
        if t:
            dr.rectangle((i * (w + 16) + 8, 8, i * (w + 16) + 16 + 9 * len(t), 34), fill=(0, 0, 0))
            dr.text((i * (w + 16) + 14, 14), t, fill=(240, 232, 215))
    out = WORK / f'{name}.png'
    s.save(out)
    return out


def mouse_section():
    items = []
    shots = pngs('m46-mouse-1920x1080')
    captions = ['Main menu with the hit boxes drawn (test overlay, not shown in play): every box matches its entry',
                'Hover selects the last entry (Quit) - the original highlight',
                'Cooperative Survival screen opened by a click', 'A click on "Your channeler" switched saidin/saidar',
                'Join a game: a click on the address field starts typing', 'Host a game: values change by clicking their sides or with the wheel',
                'Original Controls screen opened by a click (labels left, values right)', 'Controls: hover selects rows',
                'Controls: Invert Mouse toggled by a click on its value (restored right after)',
                'Customize Controls opened by a click', 'Key bindings: hover selects (binding a key keeps keyboard and mouse buttons)',
                'Original Hardware screen opened by a click', 'Hardware: hover only (resolution untouched by the test)',
                'Fullscreen pointer: the cursor drawn by the game, moved by the mouse - the camera does not turn']
    for i, p in enumerate(shots[:len(captions)]):
        items.append(g.item(p, captions[i], ['M4.6', 'Track A', 'mouse']))
    for res in ('1280x720', '2560x1440'):
        s = pngs(f'm46-mouse-{res}')
        if s:
            items.append(g.item(s[0], f'Main menu hit boxes at {res}', ['M4.6', 'Track A', res]))
    if items:
        return {'title': '1. Mouse in every menu (Track A)',
                'text': 'Hover selects, left click acts (Enter / changes a value), right click goes back, the wheel scrolls or changes '
                        'values; original menus (Controls, Hardware, key bindings) and the co-op screens; Windows cursor when windowed, '
                        'a drawn cursor in fullscreen. Tests: 36/36 at 1280x720, 1920x1080, 2560x1440; real window messages; lobby and '
                        'results clicked through a listen session.', 'items': items}


def orb_section():
    items = []
    tags = ['none', 'm45-form1', 'm45-form2', 'm45-fp', 'm45-tp', 'm45-end1', 'm45-end2', 'm46-form1', 'm46-form2', 'm46-fp',
            'm46-tp', 'm46-end1', 'm46-end2', 'after']
    for src in ('saidin', 'saidar'):
        files = pngs(f'm46-orb-{src}')
        if len(files) != len(tags):
            continue
        f = dict(zip(tags, files))
        for k, what in (('fp', 'first person'), ('tp', 'third person'), ('form2', 'forming (0.45 s)'), ('end1', 'dismissed (0.25 s)')):
            items.append(g.item(pair(f[f'm45-{k}'], f[f'm46-{k}'], f'orb-{src}-{k}', ('M4.5 orb', 'M4.6 globe')),
                                f'{src.upper()} {what}: LEFT the M4.5 orb (threads, arcs), RIGHT the M4.6 globe. Same corridor, same pose.',
                                ['M4.6', 'Track B', src]))
        items.append(g.item(pair(f['none'], f['m46-fp'], f'orb-{src}-light', ('no orb', 'M4.6 globe')),
                            f'{src.upper()}: the light it gives - LEFT no orb, RIGHT the globe (+37..40 % on the stone; M4.5 gave about '
                            f'three quarters of that)', ['M4.6', 'Track B', 'light']))
    if items:
        return {'title': '2. Light Orb: a simple globe of light, a little more light (Track B)',
                'text': 'No sustained threads, arcs, rays or trail; threads only close on it while it forms; it contracts as it fades. '
                        'Light 1.5 -> 2.0, reach 1000 -> 1200 units: measured +25 % from the orb alone on the same stone.',
                'items': items}


def weaves_sections():
    path = PRIVATE / 'weaves' / 'weaves.json'
    if not path.exists():
        return []
    d = json.loads(path.read_text())
    out = []
    moments = [('embrace-a', 'taking the Source'), ('shield-fp-b', 'Air Shield forming round you'), ('shield-tp', 'Air Shield held (behind view)'),
               ('lance-a', 'Air Lance cast'), ('lance-b', 'Air Lance released'), ('shockwave-b', 'Earth Shockwave'),
               ('bind-a', 'Water Bind cast'), ('bind-b', 'Water Bind wound round the target'), ('fire-fp-a', 'Fire Stream starting'),
               ('fire-fp-b', 'Fire Stream pouring'), ('fire-tp-b', 'Fire Stream (behind view)'), ('ward-fp-a', 'Spirit Ward traced'),
               ('ward-tp', 'Spirit Ward held (behind view)')]
    for src in ('saidin', 'saidar'):
        a, b = d.get(f'{src}-classic'), d.get(f'{src}-new')
        if not (a and b):
            continue
        items = []
        for tag, what in moments:
            if tag in a['shots'] and tag in b['shots']:
                items.append(g.item(pair(Path(a['shots'][tag]), Path(b['shots'][tag]), f'weave-{src}-{tag}', ('M4.5 (F3)', 'M4.6')),
                                    f'{src.upper()} - {what}. LEFT the M4.5 effects, RIGHT M4.6 woven strands, same moment of the same '
                                    f'script in real combat (the red tint is damage from the Shadowspawn).', ['M4.6', 'Track C', src]))
        out.append({'title': f'3{"ab"[src == "saidar"]}. The weaves re-woven, {src} - M4.5 vs M4.6 (Track C)',
                    'text': 'Every weave now forms from real woven threads (GPU ribbons from AssetPipeline strand sets) and has its own '
                            'shape: braid and helix trail (Lance), lattice (Shield), ground threads (Shockwave), coil (Bind), '
                            'interlaced sigil (Ward), threads in and along the flame (Fire). Saidin restless, warm white; saidar fluid, '
                            'neutral white; no lightning.', 'items': items})
    return out


def strands_section():
    items = []
    files = pngs('m46-strands')
    names = ['formation turbulent', 'formation fluid', 'embrace turbulent', 'embrace fluid', 'lance braid', 'lance trail',
             'shield forming', 'shield held', 'shockwave', 'bind forming', 'bind held', 'ward traced', 'ward held',
             'fire cone', 'fire held', 'circle link']
    for i, p in enumerate(files[:16]):
        items.append(g.item(p, f'In game, WoTD3D11Drv: strand pattern {i + 1} - {names[i]} (smoke test: each pattern alone in the courtyard)',
                            ['M4.6', 'Track D', 'ribbons']))
    for sheet in sorted(AP_STRANDS.glob('*/preview_sheet.png'))[:16]:
        items.append(g.item(sheet, f'AssetPipeline offline preview of {sheet.parent.name} (not an engine capture)',
                            ['M4.6', 'Track D', 'AssetPipeline']))
    if items:
        return {'title': '4. Woven-strand renderer and the AssetPipeline strand sets (Track D)',
                'text': 'assetpipeline.strand_set/1: animated polylines per time key (engine-neutral, centimetres, sha256-pinned '
                        'delivery int_4a8f12ca9395). WoTD3D11Drv evaluates them on the GPU (Catmull-Rom, camera-facing ribbons, core + '
                        'glow + halo, pulses, soft depth fade). 16 patterns, 0.04-0.06 ms CPU per frame.', 'items': items}


def soft_section():
    a, b = latest('m46-soft-false'), latest('m46-soft-true')
    if not (a and b):
        return None
    fa, fb = sorted(a.glob('*.png')), sorted(b.glob('*.png'))
    items = [g.item(pair(fa[-1], fb[-1], 'soft-fixed', ('soft particles OFF', 'soft particles ON')),
                    'A large glow sprite half sunk into the floor, the same in both runs: OFF a hard straight cut where it meets the '
                    'floor, ON a smooth fade', ['M4.6', 'Track D', 'soft particles'])]
    if len(fa) > 1 and len(fb) > 1:
        items.append(g.item(pair(fa[0], fb[0], 'soft-dust', ('OFF', 'ON')), 'Shockwave dust on the floor (random particles: comparable, '
                            'not identical)', ['M4.6', 'Track D', 'soft particles']))
    return {'title': '5. Soft particles (Track D)', 'text': 'World sprites fade by their depth difference to solid geometry; small stones '
            'and sparks keep their edges (fade distance from each sprite\'s size).', 'items': items}


def east_section():
    p = PRIVATE / 'remaster' / 'east-captures.json'
    if not p.exists():
        return None
    d = json.loads(p.read_text())
    items = []
    for view in sorted(d.get('m46', {})):
        imgs = [Image.open(d[c][view]).convert('RGB') for c in ('original', 'm46')]
        items.append(g.item(pair(Path(d['original'][view]), Path(d['m46'][view]), f'east-{view}', ('original (1999)', 'M4.6')),
                            f'East quarter, {view}: LEFT the original look, RIGHT M4.6 (remastered lighting + the material sets; seven '
                            f'more materials this milestone). Same camera.', ['M4.6', 'Track E']))
    return {'title': '6. Environment: the east quarter of Aridhol (Track E)',
            'text': 'A second representative area, 3 km east of the M4.4 route: most of its walls and floors already use the earlier '
                    'sets (+49..167 % local detail over the original); seven more originals visible there were remastered (small share '
                    'of these views).', 'items': items}


def mp_section():
    files = pngs('m46-mp-vfx2')
    items = [g.item(p, f'Four channelers on one loopback session (vfx2): a client\'s view of the others\' weaves - frame {i + 1}',
                    ['M4.6', 'multiplayer']) for i, p in enumerate(files[:10])]
    if items:
        return {'title': '7. Multiplayer: every client draws the others\' woven strands',
                'text': 'Nothing new is replicated: strands are spawned on each client from the replicated cast counter, effect events '
                        'and weave actors. Loopback only - LAN not tested.', 'items': items}


def perf_section():
    p = PRIVATE / 'perf.json'
    if not p.exists():
        return None
    d = json.loads(p.read_text())
    rows = [('run', 'fps', 'p50', 'p95', 'p99', 'max', 'cpu p99', 'strands')]
    for k, v in d.items():
        rows.append((k.replace('m46-perf-', ''), str(v.get('fps')), str(v.get('frame_p50')), str(v.get('frame_p95')), str(v.get('frame_p99')),
                     str(v.get('frame_max')), str(v.get('cpu_p99')), f"{v.get('strand_instances_max')}/{v.get('strand_ribbons_max')}"))
    img = Image.new('RGB', (980, 40 + 30 * len(rows)), (14, 14, 14))
    dr = ImageDraw.Draw(img)
    for i, r in enumerate(rows):
        for j, cell in enumerate(r):
            dr.text((16 + j * 118 + (0 if j else 0), 20 + i * 30), cell, fill=(235, 228, 215) if i else (200, 190, 160))
    WORK.mkdir(parents=True, exist_ok=True)
    out = WORK / 'perf-table.png'
    img.save(out)
    return {'title': '8. Performance (solo combat, no screenshots)', 'text': 'Frame times in ms; strands = max instances/ribbons in a '
            'frame. 120 fps cap held at 720p, 1080p and 1440p.', 'items': [g.item(out, 'perfquiet runs of the M4.6 build', ['M4.6', 'performance'])]}


def main():
    g.OUT.mkdir(parents=True, exist_ok=True)
    secs = [s for s in [mouse_section(), orb_section(), *weaves_sections(), strands_section(), soft_section(), east_section(),
                        mp_section(), perf_section()] if s]
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.6',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.6 progress captures',
                'subtitle': 'Mouse in every menu, the Light Orb as a globe, the weaves re-woven from real strands, soft particles, the east '
                            'quarter. In-game, WoTD3D11Drv, invisible desktop. Updated as the work advances.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': secs}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print(json.dumps({'gallery': str(g.OUT / 'gallery.json'), 'sections': len(secs), 'items': sum(len(s['items']) for s in secs)}, indent=1))


if __name__ == '__main__':
    main()
