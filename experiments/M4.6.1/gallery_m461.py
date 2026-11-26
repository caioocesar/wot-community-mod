"""M4.6.1 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

`evidence-gallery/1` manifest for AssetPipeline's read-only external evidence galleries (ADR-042) + reduced JPEGs and
index.html. Re-run after every capture set: the owner follows the progress in the dashboard.

    python gallery_m461.py   # -> <cache>/private/galleries/wot-m4.6.1/
Every visual item is PENDING_OWNER_REVIEW; the owner's M4.6 rejections (orb too transparent, weaves strange in first
person) are the starting point, not a verdict on this build.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import datetime as dt
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
sys.path.insert(0, str(HERE.parent / 'M4.6'))
import gallery_m41 as g  # noqa: E402
import gallery_m46 as g46  # noqa: E402
import m461lib as L  # noqa: E402

g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.6.1')
g.IMG = g.OUT / 'img'
g46.WORK = L.PRIVATE / 'gallery'
M46 = (CACHE_DIR / 'private/m4_6')


def jpgs(folder: Path, pattern: str) -> list[Path]:
    return sorted(folder.glob(pattern)) if folder.exists() else []


def orb_section():
    items = []
    for src in ('saidin', 'saidar'):
        for bg, what in (('dark', 'a dark wall (the carved passage)'), ('court', 'the moonlit courtyard'), ('pale', 'pale stone (start area)')):
            for view, vname in (('fp', 'first person'), ('tp', 'third person')):
                p = L.PRIVATE / 'orb' / f'orb-{src}-{bg}-{view}.jpg'
                if p.exists():
                    items.append(g.item(p, f'{src.upper()} - {what}, {vname}: LEFT the M4.6 sprite globe (rejected: too transparent), '
                                           f'RIGHT the M4.6.1 opaque globe - the same orb one second later (WOTGLOBES 0/1).',
                                        ['M4.6.1', 'Light Orb', src, view]))
        p = L.PRIVATE / 'orb' / f'orb-{src}-form-end.jpg'
        if p.exists():
            items.append(g.item(p, f'{src.upper()} - forming (threads close on it, 0.2 / 0.5 s) and dismissed (contracts, 0.3 / 0.7 s).',
                                ['M4.6.1', 'Light Orb', src]))
    if items:
        return {'title': '1. Light Orb: an opaque globe of light',
                'text': 'Owner (M4.6): "too transparent". The body is now drawn by WoTD3D11Drv as a shaded sphere that covers what is behind '
                        'it (opacity 0.96, round limb, white heart, the Source\'s colour towards the rim: warm white for saidin, neutral '
                        'for saidar) with a restrained halo; no lightning, rays or trail. Light unchanged (2.0 / 1200 units): opacity, '
                        'not more light. PENDING_OWNER_REVIEW.', 'items': items}


def fp_section():
    items = []
    old = json.loads((M46 / 'weaves' / 'weaves.json').read_text()) if (M46 / 'weaves' / 'weaves.json').exists() else {}
    new = json.loads((L.PRIVATE / 'weaves' / 'weaves.json').read_text()) if (L.PRIVATE / 'weaves' / 'weaves.json').exists() else {}
    pairs = [('shield-fp-b', 'shield-b', 'Air Shield'), ('lance-a', 'lance-b', 'Air Lance'), ('bind-a', 'bind-a', 'Water Bind'),
             ('fire-fp-b', 'fire-b', 'Fire Stream'), ('ward-fp-a', 'ward-b', 'Spirit Ward'), ('shockwave-b', 'shockwave-b', 'Earth Shockwave')]
    for src in ('saidin', 'saidar'):
        a, b = old.get(f'{src}-new', {}).get('shots', {}), new.get(src, {}).get('shots', {})
        for ta, tb, what in pairs:
            if ta in a and tb in b:
                items.append(g.item(g46.pair(Path(a[ta]), Path(b[tb]), f'fp-{src}-{tb}', ('M4.6 (rejected)', 'M4.6.1')),
                                    f'{src.upper()} - {what} in first person: LEFT M4.6 (ribbons across the camera), RIGHT M4.6.1 '
                                    f'(the gesture at the hands, below the crosshair). Real combat; red tint = damage.',
                                    ['M4.6.1', 'first person', src]))
    for src in ('saidin', 'saidar'):
        p = L.PRIVATE / 'weaves' / f'weaves-{src}-fp.jpg'
        if p.exists():
            items.append(g.item(p, f'{src.upper()} - every weave in first person at three moments (converge / interlace / release).',
                                ['M4.6.1', 'first person', src]))
    if items:
        return {'title': '2. First-person weaves: formed at the hands, never across the camera',
                'text': 'Diagnosis of M4.6: formations 22 units from the eye with ribbons wider than the screen; the Air Shield lattice '
                        'drawn round the body (= round the camera); the Bind thread starting under the camera; helices seen end-on as '
                        'springs. Now every weave is a two-handed gesture (AssetPipeline strand generation v002): threads rise from both '
                        'hands just below the view, meet at a focus below the crosshair, interlace into the weave\'s motif and are '
                        'released; ribbons fade before the camera and are never wider than 2.2 % of the view. PENDING_OWNER_REVIEW.',
                'items': items}


def tp_section():
    items = []
    for p, cap in ((L.PRIVATE / 'camera' / 'camera-saidar.jpg', 'Third-person camera (key V): courtyard, a lance cast with the aim marker, '
                    'passage, left shoulder, far, looking down / up, back to first person.'),
                   (L.PRIVATE / 'camera' / 'camera-wall.jpg', 'Backed against a wall: the camera pulls in instead of entering the stone; '
                    'very close, the player is drawn see-through.')):
        if p.exists():
            items.append(g.item(p, cap, ['M4.6.1', 'third person', 'camera']))
    for src in ('saidin', 'saidar'):
        p = L.PRIVATE / 'weaves' / f'weaves-{src}-tp.jpg'
        if p.exists():
            items.append(g.item(p, f'{src.upper()} - weaves in third person on the shoulder camera: the gesture forms beside the right '
                                   f'shoulder, visible from behind.', ['M4.6.1', 'third person', src]))
    if items:
        return {'title': '3. Third-person camera and third-person weaves',
                'text': 'Audit: the game had only the engine\'s console "behindview" (fixed, centred, no key). New: V toggles a smooth '
                        'over-the-shoulder camera (collision-aware, configurable in Cooperative Survival > Controls: distance, shoulder, '
                        'smoothing, key). Aiming is unchanged - the weaves still leave from the eyes; a marker shows where they land '
                        'when that differs from the screen centre. Nothing about the camera is replicated. PENDING_OWNER_REVIEW.',
                'items': items}


def fix_section():
    items = []
    for name, cap in (('myrd.jpg', 'BEFORE: the Myrddraal\'s black blood smoke drawn as white blocks in the remastered look (left), dark '
                                   'in the original look (middle).'),
                      ('myrd-ab-crop.jpg', 'AFTER: remastered and original look 0.3 s apart at 4 s and 10 s - dark smoke in both.')):
        p = L.PRIVATE / 'diag' / name
        if p.exists():
            items.append(g.item(p, cap, ['M4.6.1', 'renderer fix']))
    if items:
        return {'title': '4. Renderer fix: white / cyan / green blocks around Myrddraal fights',
                'text': 'Pre-existing since M4.3 (visible as green spots in the M4.6 captures): ambient occlusion subtracted its darkening '
                        'below zero over dark smoke drawn after the opaque scene; negative colour = NaN after gamma = flat blocks. The '
                        'final image now never goes below black (measured: ~2000 white pixels -> 6 at the same spot with AO on).',
                'items': items}


def controls_section():
    items = []
    d = L.latest('m46-mouse-1920x1080')
    if d:
        logf = next(iter(sorted(d.glob('*.log'))), None)
        log = logf.read_text(encoding='latin-1', errors='replace') if logf else ''
        shots = sorted(d.glob('*.png'))
        tags = [l.split('shot ')[-1].split()[0] for l in log.splitlines() if 'WOTMOD-M46MOUSE: shot ' in l]
        for t, f in zip(tags, shots):
            if t.startswith('controls'):
                items.append(g.item(f, 'Cooperative Survival > Controls by mouse: ' + ('the screen' if t == 'controls' else 'waiting for a key'),
                                    ['M4.6.1', 'mouse', 'controls']))
    if items:
        return {'title': '5. Controls (mouse navigation kept as approved)',
                'text': 'The approved mouse behaviour is unchanged (44/44 checks at 1280x720, 1920x1080, 2560x1440). New screen: camera key, '
                        'distance, shoulder, smoothing; declining a link moved from V to N.', 'items': items}


def main():
    g.OUT.mkdir(parents=True, exist_ok=True)
    secs = [s for s in [orb_section(), fp_section(), tp_section(), fix_section(), controls_section()] if s]
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.6.1',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.6.1 corrections',
                'subtitle': 'The owner\'s M4.6 playtest: opaque Light Orb, first-person weaves at the hands, third-person camera (V). '
                            'In-game, WoTD3D11Drv, invisible desktop. Updated as the work advances.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': secs}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print(json.dumps({'gallery': str(g.OUT / 'gallery.json'), 'sections': len(secs), 'items': sum(len(s['items']) for s in secs)}, indent=1))


if __name__ == '__main__':
    main()
