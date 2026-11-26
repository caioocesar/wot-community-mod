"""M4.7 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

`evidence-gallery/1` manifest for AssetPipeline's read-only external evidence galleries (ADR-042) + reduced JPEGs and
index.html. Re-run after every capture set.

    python gallery_m47.py   # -> <cache>/private/galleries/wot-m4.7/
Every visual item is PENDING_OWNER_REVIEW.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import datetime as dt
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
sys.path.insert(0, str(HERE.parent / 'M4.6.1'))
import gallery_m41 as g  # noqa: E402
import m461lib as L  # noqa: E402

g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.7')
g.IMG = g.OUT / 'img'
P = (CACHE_DIR / 'private/m4_7')


def env_section():
    items = []
    for cam, what in ((0, 'into the courtyard'), (1, 'back towards the passage'), (2, 'towards Mordeth\'s statue')):
        p = P / 'env' / f'env-cam{cam}.jpg'
        if p.exists():
            items.append(g.item(p, f'Camera {cam}, {what}: ORIGINAL 1999 (F7) / M4.6 / M4.7 - same camera, same session.',
                                ['M4.7', 'environment']))
    if items:
        return {'title': '1. The courtyard of Aridhol as one composition',
                'text': 'Rubble at the foot of the walls (the game\'s own stones), skull torches throwing warm pools against the cold '
                        'moonlight, Mordeth\'s statue picked out by a cold light. Additive and client-local; F7 shows 1999. A modest '
                        'step, not a transformation (see the report). PENDING_OWNER_REVIEW.', 'items': items}


def glow_section():
    items = []
    for name, cap in (('rig.jpg', 'Fixed rig, dark passage: TOP-LEFT everything on; TOP-RIGHT glow off; BOTTOM-LEFT distortion off (glow on); '
                                  'BOTTOM-RIGHT both off (the M4.6.1 look). Lattice threads, a luminous globe, a heat patch at the right.'),
                      ('rig-globe.jpg', 'The globe close up: LEFT with the local glow (the limb blooms, the heart keeps its shading), RIGHT without.')):
        p = P / 'fx' / name
        if p.exists():
            items.append(g.item(p, cap, ['M4.7', 'glow', 'distortion']))
    for src in ('saidin', 'saidar'):
        for view in ('fp', 'tp'):
            for w, wn in (('fire', 'Fire Stream (heat shimmer)'), ('lance', 'Air Lance (pressure)'), ('shock', 'Earth Shockwave (pressure ring)')):
                p = P / 'fx' / f'fx-{src}-{view}-{w}-b.jpg'
                if p.exists():
                    items.append(g.item(p, f'{src.upper()} {view.upper()} {wn}: LEFT glow + distortion off (M4.6.1), RIGHT on (M4.7) - '
                                           f'separate casts in real combat, so not pixel-identical.', ['M4.7', src, view]))
    if items:
        return {'title': '2. Local glow and distortion',
                'text': 'Only the One Power glows - its threads and globes, blurred at two radii and added before the HUD; no global '
                        'bloom. Distortion: pressure around the Air Lance, heat over the Fire Stream, the Shockwave\'s pressure ring; '
                        'never over the HUD, depth-aware. Both have switches (WOTSTRANDS GLOW / DISTORT). PENDING_OWNER_REVIEW.',
                'items': items}


def gestures_section():
    items = []
    for src in ('saidin', 'saidar'):
        for view, vn in (('fp', 'first person'), ('tp', 'third person')):
            p = P / 'weaves' / f'weaves-{src}-{view}.jpg'
            if p.exists():
                items.append(g.item(p, f'{src.upper()} - every weave in {vn}, with the character of the element inside the gesture '
                                       f'(Earth angular, Fire flame, Water flow, Spirit precise; Air the vortex), glow and distortion on.',
                                    ['M4.7', 'gestures', src, view]))
    if items:
        return {'title': '2b. Elemental gestures (AssetPipeline generator v3)',
                'text': 'The same weaving structure for every element (two hands, one focus, interlace, release) - the element shows '
                        'in the loop: a hard-cornered ring for Earth, tongues licking upward for Fire, a second curl for Water, exact '
                        'concentric rings for Spirit. PENDING_OWNER_REVIEW.', 'items': items}


def soft_section():
    p = P / 'soft' / 'soft-msaa-fixed.jpg'
    if p.exists():
        return {'title': '3. Soft particles now also with MSAA',
                'text': 'Before M4.7 soft particles were switched off with MSAA. Same rig as M4.6: a glow sprite half sunk into the floor.',
                'items': [g.item(p, 'MSAA 4x: LEFT soft particles off (hard straight cut), RIGHT on (smooth fade).', ['M4.7', 'soft particles'])]}


def mp_section():
    items = []
    d = L.latest('m47-mp-vfx2')
    if d:
        for f in sorted(d.glob('*.png'))[2:10:2]:
            items.append(g.item(f, 'Four channelers on one loopback session (vfx2), a client\'s view: the others\' gestures, strands and glow '
                                   'drawn on every client (after the M4.6.1 client fix).', ['M4.7', 'multiplayer']))
    if items:
        return {'title': '4. Multiplayer (loopback)', 'text': 'Dedicated server + 4 clients, 13 scenarios; LAN not tested.', 'items': items}


def main():
    g.OUT.mkdir(parents=True, exist_ok=True)
    secs = [s for s in [env_section(), glow_section(), gestures_section(), soft_section(), mp_section()] if s]
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.7',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.7 captures',
                'subtitle': 'Local glow and distortion for the One Power, soft particles with MSAA, the courtyard of Aridhol as one '
                            'composition. In-game, WoTD3D11Drv, invisible desktop.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': secs}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print(json.dumps({'gallery': str(g.OUT / 'gallery.json'), 'sections': len(secs), 'items': sum(len(s['items']) for s in secs)}, indent=1))


if __name__ == '__main__':
    main()
