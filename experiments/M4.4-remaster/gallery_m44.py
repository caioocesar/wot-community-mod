"""M4.2-M4.4 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

Writes an `evidence-gallery/1` manifest for AssetPipeline's read-only external evidence galleries (owner
authorization 2026-10-20, ADR-042) plus reduced JPEGs and a standalone index.html:

    python gallery_m44.py   # -> <cache>/private/galleries/wot-m4.4/
Sections take the newest evidence run of each label. Every visual item is PENDING_OWNER_REVIEW.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import datetime as dt
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
import gallery_m41 as g  # noqa: E402

g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.4')
g.IMG = g.OUT / 'img'
PRIVATE = (CACHE_DIR / 'private/m4_4')


def named(label, captions, tags, limit=None):
    files = g.shots(label)
    if limit:
        files = files[:limit]
    return [g.item(p, captions[i] if i < len(captions) else f'{label} - frame {i + 1}', tags) for i, p in enumerate(files)]


def sections() -> list[dict]:
    out = []
    items = named('m42-solo-saidin', [
        'Saidin, holding the Source, before the Light Orb (baseline)',
        'Light Orb woven (key 8): warm-white restless orb upper right; walls and floor around it lit per pixel',
        'Same view, ORIGINAL look (F7): the orb lit by the engine dynamic light of 1999 instead',
        'Same view, remaster with F10 = engine lights (the 1999 method): flatter, floods the corridor',
        'Turned 90 degrees: the orb lighting the near walls', 'Turned 180 degrees',
        'Third person (behind view): the orb above the shoulder', 'Third person, side',
        'Fire Stream on Shadowspawn: warm moving light on stones and on the Myrddraal'], ['M4.2', 'Light Orb', 'saidin'])
    if items:
        out.append({'title': '1. Light Orb and dynamic spell lighting (saidin, solo)',
                    'text': 'Key 8 weaves the orb; again dismisses it. The light is real per-pixel lighting with shadows, not a '
                            'brighter sprite. F10 switches the spell lights to the 1999 engine method for comparison.',
                    'items': items})
    items = named('m42-mp-orb', ['P1 view: every player has an orb; each lights the wall behind its owner',
                                 'P1 dismissed ("Light Orb dismissed", top right) and a quick recast refused ("NOT READY YET")',
                                 'Behind view', 'P4 left the game: its orb unravelled for everyone',
                                 'Later: new orbs after the cooldown'], ['M4.2', 'multiplayer'])
    if items:
        out.append({'title': '2. Light Orbs with four players (loopback multiplayer)',
                    'text': 'Server-authoritative: one orb per player, ends on expiry, dismissal, fall or departure; motion, '
                            'threads and light simulated on each client. Loopback only - not LAN.', 'items': items})
    items = named('hudres-solo', ['HUD at 1280x720 (nine slots, orb timer over slot 8)', 'HUD at 2560x1440',
                                  'HUD at 1920x1080', 'Controls panel (F1) at 1280x720 with the new keys'], ['HUD'])
    if items:
        out.append({'title': '3. HUD with the ninth slot at three resolutions', 'text': 'Slot 8 = Light Orb: cost, cooldown, '
                    'remaining time (bar over the slot), active glow.', 'items': items})
    files = g.shots('m43-aoab')
    if files:
        caps = []
        for v in range(1, 4):
            caps += [f'View {v}: ambient occlusion OFF', f'View {v}: ambient occlusion HIGH', f'View {v}: the occlusion buffer']
        out.append({'title': '4. Ambient occlusion (F6: off / low / high)',
                    'text': 'Same frames, mist off. AO darkens only the baked light (and the moon open-sky share) in creases, '
                            'corners and contacts. Measured: about 7 % darker on average at night, up to ~12 levels in creases; '
                            'subtle in the dark streets by design (no black halos).',
                    'items': [g.item(p, caps[i], ['M4.3', 'AO']) for i, p in enumerate(files[:9])]})
    items = named('m43-solo-saidar', ['All on (AO high, shadows, orb)', 'AO off', 'AO low', 'AO buffer', 'AO buffer',
                                      'Dynamic shadows OFF (F11)', 'Third person, shadows ON', 'Third person, shadows OFF',
                                      'Second view, AO high', 'Second view, AO off', 'Wave 1 mist', 'Wave 2 mist',
                                      'Wave 3 mist', 'Wave 3 mist', 'Victory'], ['M4.3', 'saidar'])
    if items:
        out.append({'title': '5. Saidar: AO, dynamic shadows and the mist through the waves',
                    'text': 'Ground mist thickens wave by wave; lights glow in the mist; drifting mist wisps and ash (ambience).',
                    'items': items})
    rc = PRIVATE / 'route-captures.json'
    if rc.exists():
        d = json.loads(rc.read_text())
        its = []
        for view in ['route-passage', 'route-passage-floor', 'route-court-exit', 'route-junction', 'route-start',
                     'route-start-side', 'route-start-north']:
            for cond, label in [('original', 'original look'), ('baseline-m41', 'D3D11 baseline (M4.1)'),
                                ('remaster-m44', 'M4.4 remaster')]:
                if cond in d and view in d[cond]['shots']:
                    its.append(g.item(Path(d[cond]['shots'][view]), f'{view}: {label}', ['M4.4', 'remaster', cond]))
        out.append({'title': '6. Remastered route: courtyard -> passage -> start area (identical cameras)',
                    'text': 'Six more materials (block wall, door/arch stone, plinth, two floors, border; about half of each '
                            'view) with the M4 scan-guided pipeline, plus AO and character shadows. Groups of three: original / '
                            'M4.1 baseline / M4.4. Real but modest in the dark at gameplay distance (local detail +3..11 %).',
                    'items': its})
    return out


def main():
    g.OUT.mkdir(parents=True, exist_ok=True)
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.4',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestones 4.2-4.4 review captures',
                'subtitle': 'Light Orb, per-pixel spell lights and shadows, ambient occlusion, mist and ambience, remastered '
                            'route, multiplayer. In-game, WoTD3D11Drv, invisible desktop. Play the build to judge.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': sections()}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print(json.dumps({'gallery': str(g.OUT / 'gallery.json'), 'sections': len(manifest['sections']),
                      'items': sum(len(s['items']) for s in manifest['sections'])}, indent=1))


if __name__ == '__main__':
    main()
