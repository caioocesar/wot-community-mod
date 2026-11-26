"""M4.7.1 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

`evidence-gallery/1` manifest for AssetPipeline's read-only external evidence galleries (ADR-123; the dashboard re-reads it
on every request, so a rewrite shows at once) + reduced JPEGs and index.html. `fx_m471.py sheets` calls it after every
capture set. Every visual item is PENDING_OWNER_REVIEW.

    python gallery_m471.py   # -> <cache>/private/galleries/wot-m4.7.1/
"""
from __future__ import annotations

from wotpaths import CACHE_DIR, STRANDS_DIR
import datetime as dt
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
import gallery_m41 as g  # noqa: E402

g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.7.1')
g.IMG = g.OUT / 'img'
P = (CACHE_DIR / 'private/m4_7_1')
SETS = STRANDS_DIR
SRC = ('saidin', 'saidar')


def fx(src, view, w):
    p = P / 'fx' / f'{src}-{view}-{w}.jpg'
    return p if p.exists() else None


def section(title, text, entries):
    items = [g.item(p, cap, labels) for p, cap, labels in entries if p]
    if items:
        return {'title': title, 'text': text, 'items': items}


WHAT = {'lance': 'Air Lance: the gesture releases with the shot, a braided tether joins the hands to the flying Lance, its organic wake, the impact',
        'fireball': 'Fireball: ignition threads at the hand, the ball of fire and its tongue in flight, the burst rolling and cooling',
        'stream': 'Fire Stream: ignition, the flame growing out of the hand, pouring, released mid-way: it cools and collapses',
        'shock': 'Earth Shockwave: the ring driven into the ground and racing out along it, Shadowspawn thrown back',
        'shield': 'Air Shield: loops widening round the caster, then wisps sliding over an unseen sphere',
        'bind': 'Water Bind: the double curl sent at the target, the braided coil holding it',
        'ward': 'Spirit Ward: the ring laid on the ground, braided arcs sliding round it',
        'embrace': 'The Source taken: threads drawn in from all round in a vortex'}


def motion_section():
    """Animated WebP of every burst (played by the dashboard) + its strip; copied as they are (no JPEG reduction)."""
    import shutil
    m = P / 'motion'
    items = []
    if not m.exists():
        return None
    g.IMG.mkdir(parents=True, exist_ok=True)
    for src in SRC:
        for view in ('fp', 'tp'):
            for w in ('lance', 'fireball', 'stream', 'shock', 'shield', 'bind', 'ward', 'embrace'):
                anim = m / f'{src}-seq-{view}-{w}.webp'
                strip = m / f'{src}-seq-{view}-{w}-strip.jpg'
                if not anim.exists():
                    continue
                shutil.copyfile(anim, g.IMG / anim.name)
                full = f'img/{anim.name}'
                if strip.exists():
                    shutil.copyfile(strip, g.IMG / strip.name)
                    full = f'img/{strip.name}'
                items.append({'file': f'img/{anim.name}', 'full': full,
                              'caption': f'{src.upper()} {view.upper()} - {WHAT[w]} (animated, real frame times; open for the strip)',
                              'labels': ['M4.7.1', 'motion', src, view, w]})
    if items:
        return {'title': '0. Motion: every weave through its whole life (animated)',
                'text': 'A burst of screenshots per weave from formation to dissipation, played at the real frame times (a screenshot costs '
                        '~0.1 s, so about 7-10 frames a second - the game itself runs at 120). This is where the continuity between the '
                        'stages shows (or does not). PENDING_OWNER_REVIEW.', 'items': items}


def main():
    g.OUT.mkdir(parents=True, exist_ok=True)
    secs = []
    secs.append(motion_section())
    secs.append(section(
        '1. The threads as silk: organic strands (AssetPipeline generator v4)',
        'Bundles of fine threads that braid, part and rejoin; every strand drawn by WoTD3D11Drv as six finer filaments. Saidin: '
        'the turbulent profile (fast, restless, bundles turning against each other); saidar: the harmonious one (slow, synchronised, '
        'close). Fixed rig in the dark passage: everything on / filaments off / flame volumes low / off. F4 in play: the M4.7 '
        'gestures. PENDING_OWNER_REVIEW.',
        [(P / 'rig' / 'rig-sources.jpg', 'SAIDIN (left) and SAIDAR (right), the same patterns side by side in one frame: above the Source taken '
          '(frozen mid-formation), below the held coil of the Bind. LEFT everything on, RIGHT filaments off. Saidin warm white with a golden '
          'undertone, saidar neutral white.', ['M4.7.1', 'strands', 'rig', 'saidin vs saidar']),
         (P / 'rig' / 'rig-motion.jpg', 'Motion, three frames 0.2 s apart: the saidin coil turns faster and restless, bundles against each '
          'other; the saidar coil slower and together. (Motion is the main difference - judge it in play.)', ['M4.7.1', 'strands', 'motion']),
         (P / 'rig' / 'rig-flames.jpg', 'Flame volumes: high (half resolution, 14 steps), low (8 steps), off (the M4.7 flipbooks).',
          ['M4.7.1', 'flames', 'rig'])]
        + [(P / 'fx' / f'{s}-embrace.jpg', f'{s.upper()}: the Source taken, threads drawn in from all round in a vortex (first person).',
            ['M4.7.1', 'strands', s]) for s in SRC]
        + [(SETS / f'strand_shared_organic_{fam}_{st}_v001' / 'preview_sheet.png',
            f'AssetPipeline preview (offline drawing, not an engine capture): {fam.replace("_", " ")}, {st} profile.',
            ['M4.7.1', 'AssetPipeline', 'preview']) for fam in ('embrace', 'spiral_forward', 'coil_hold') for st in ('turbulent', 'harmonious')]))
    secs.append(section(
        '2. Fire Stream rebuilt: real fire',
        'The owner rejected the glowing coil. Now ray-marched flame volumes (a turbulent outer cone, a hotter core) pour from the hand, '
        'lick upward, are cut by walls; the threads only ignite it. Hold the Fire key (6) to pour, release to stop. Frames a/b/c: '
        'ignition, sustained, later; "end": released.',
        [(fx(s, v, w), f'{s.upper()} {v.upper()} {w}', ['M4.7.1', 'fire stream', s, v]) for s in SRC for v in ('fp', 'tp')
         for w in ('stream', 'stream-end')]))
    secs.append(section(
        '3. Fireball (tap the Fire key, or 9)',
        'A ball of churning fire with a cooling tongue behind it, thrown at the aim (server projectile); it bursts into a rolling ball '
        'of flame that cools into smoke, embers, debris, a pressure ring, a strong short light; Shadowspawn in the blast burn and are '
        'thrown back. Frames: formation, flight, burst.',
        [(fx(s, v, 'fireball'), f'{s.upper()} {v.upper()} Fireball', ['M4.7.1', 'fireball', s, v]) for s in SRC for v in ('fp', 'tp')]))
    secs.append(section(
        '4. Combat feedback: knockback and stagger',
        'The Lance drives the struck Shadowspawn back; the Shockwave throws them back and up with a short stagger (dust, stones, a '
        'pressure ring); heavier bodies move less; no stun-lock (1.3 s recovery).',
        [(fx(s, v, w), f'{s.upper()} {v.upper()} {w}', ['M4.7.1', 'combat', s, v]) for s in SRC for v in ('fp', 'tp') for w in ('lance', 'shock')]))
    secs.append(section(
        '5. The other weaves with organic threads',
        'Shield (wisps over an unseen sphere, never a cage), Bind (braided coil), Ward (braided arcs on the ground, dimmer when you '
        'stand inside it).',
        [(fx(s, v, w), f'{s.upper()} {v.upper()} {w}', ['M4.7.1', s, v]) for s in SRC for v in ('fp', 'tp') for w in ('shield', 'bind', 'ward')]))
    secs.append(section(
        '6. A/B in the same session',
        'The Lance with the M4.7 gesture threads (F4) and the Fire Stream without the flame volumes (WOTFLAMES 0: the M4.7 flipbooks).',
        [(fx(s, v, w), f'{s.upper()} {v.upper()} {w}', ['M4.7.1', 'A/B', s, v]) for s in SRC for v in ('fp', 'tp')
         for w in ('lance-classic', 'stream-noflames')]))
    secs = [s for s in secs if s]
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.7.1',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.7.1 captures (organic weaving, fire, Fireball)',
                'subtitle': 'Organic threads of the One Power, a rebuilt Fire Stream, the Fireball, hit reactions. In-game, WoTD3D11Drv, '
                            'invisible desktop; updated after every capture set.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': secs}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print(json.dumps({'gallery': str(g.OUT / 'gallery.json'), 'sections': len(secs), 'items': sum(len(s['items']) for s in secs)}))


if __name__ == '__main__':
    main()
