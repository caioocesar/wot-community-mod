"""M4.5 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

Writes an `evidence-gallery/1` manifest for AssetPipeline's read-only external evidence galleries (ADR-042;
the dashboard lists every folder under private/galleries) plus reduced JPEGs and index.html. Re-run after
every new capture set: the owner follows the visual progress there.

    python gallery_m45.py   # -> <cache>/private/galleries/wot-m4.5/
Every visual item is PENDING_OWNER_REVIEW.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import datetime as dt
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
sys.path.insert(0, str(HERE))
import gallery_m41 as g  # noqa: E402
import lighting_a45 as la  # noqa: E402

g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.5')
g.IMG = g.OUT / 'img'
PRIVATE = (CACHE_DIR / 'private/m4_5')


def named(label, captions, tags, limit=None):
    files = g.shots(label)
    if limit:
        files = files[:limit]
    return [g.item(p, captions[i] if i < len(captions) else f'{label} - frame {i + 1}', tags) for i, p in enumerate(files)]


def side_by_side(a: Path, b: Path, out: Path, labels=('', '')) -> Path:
    out.parent.mkdir(parents=True, exist_ok=True)
    A, B = Image.open(a).convert('RGB'), Image.open(b).convert('RGB')
    w, h = A.size
    s = Image.new('RGB', (w * 2 + 16, h), (12, 12, 12))
    s.paste(A, (0, 0))
    s.paste(B.resize((w, h)), (w + 16, 0))
    s.save(out)
    return out


def lighting_section() -> dict | None:
    before, after = PRIVATE / 'before' / 'lighting-full.json', PRIVATE / 'lighting-full.json'
    if not (before.exists() and after.exists()):
        return None
    b, a = json.loads(before.read_text()), json.loads(after.read_text())
    work = PRIVATE / 'gallery'
    items = []
    for pose, pitch, what in (('start', 3000, 'start area, level -> looking up'),
                              ('start', -6000, 'start area, level -> looking down'),
                              ('passage', -3000, 'carved passage, level -> looking down'),
                              ('court', 3000, 'courtyard, level -> looking up')):
        yaw = la.POSES[pose][1]
        for tag, run in (('BEFORE (M4.4 build)', b), ('AFTER (M4.5 fix)', a)):
            p0, p1 = Path(run['shots'][f'{pose}_p0']), Path(run['shots'][f'{pose}_p{pitch}'])
            pair = side_by_side(p0, p1, work / f'pair-{tag[:5]}-{pose}-{pitch}.png')
            s = la.stability(la.luma(p0), la.luma(p1), 0, pitch, yaw)
            items.append(g.item(pair, f'{tag}: {what}. Same eye, only the camera pitch changes. Same surfaces: median '
                                      f'brightness ratio {s["median_ratio"]:.3f}, {100 * s["share_off_25pct"]:.0f}% of pixels '
                                      f'more than 25% off (1.000 / ~1% = stable)', ['M4.5', 'Track A', tag.split()[0]]))
            dm = work / f'diff-{tag[:5]}-{pose}-{pitch}.png'
            la.diff_map(la.luma(p0), la.luma(p1), 0, pitch, yaw, dm)
            items.append(g.item(dm, f'{tag}: change map of the same surfaces (red brighter, blue darker after the camera '
                                    f'moved; dark = unchanged)', ['M4.5', 'Track A', 'diagnostic']))
    return {'title': '1. Lighting no longer changes when you look up or down (Track A)',
            'text': 'Two renderer bugs: (1) when sky was in view the level was lit with the sky camera\'s position (moon shadows, '
                    'spell lights, ground mist jumped); (2) ambient occlusion depth was stored at half precision, so tilted walls '
                    'darkened. Measured on fixed surfaces by reprojecting the same pixels, not by screen averages.', 'items': items}


def sections() -> list[dict]:
    out = []
    s = lighting_section()
    if s:
        out.append(s)
    items = named('m45-solo2', [
        'Start: the Source released. New panel bottom right: the original ter\'angreal carried (game icon, name, charges, '
        '[G] use, [H] next) - separate from the nine weave slots',
        'After walking onto two original pickups: Water Shield picked up and used through the game\'s own item code',
        'Holding the Source and casting Air Shield: a Myrddraal out of sight SENSES the Power (top left of the bar) - the cue '
        'appears only while an enemy really senses you',
        'Fireball ter\'angreal selected: charges and its resonance (Fire weaves cost 15% less)',
        'Source released again: no signature, the cue fades'], ['M4.5', 'Track B/C', 'HUD'])
    if items:
        out.append({'title': '2. Original ter\'angreal, holding the Source, magical detection (solo)',
                    'text': 'Pickups are the game\'s own spawn pools; use goes through the game\'s own item path on the server. '
                            'Only enemies able to sense the One Power react to a channeler (gameplay adaptation: Fades); '
                            'Trollocs keep sight and hearing only.', 'items': items})
    moments = ['taking the Source (first person)', 'a weave taking form - Air Shield (first person)',
               'Fire Stream starting at the hand (first person)', 'Fire Stream pouring at the far wall (first person)',
               'a weave taking form - Spirit Ward (behind view)', 'Fire Stream pouring (behind view)']
    for src in ('saidin', 'saidar'):
        files = g.shots(f'm45-vfx-{src}')
        if len(files) < 12:
            continue
        items = []
        for i, what in enumerate(moments):
            pair = side_by_side(files[i], files[i + 6], PRIVATE / 'gallery' / f'vfx-{src}-{i}.png')
            items.append(g.item(pair, f'{src.upper()} - {what}. LEFT: new (AssetPipeline Fireball v005 / Arcane Weaving v004 '
                                      f'in WoTD3D11Drv). RIGHT: classic M4.4 effects, same moment of the same script.',
                                ['M4.5', 'Track D', src]))
        out.append({'title': f'3{"ab"[src == "saidar"]}. New effects vs classic - {src}',
                    'text': 'AssetPipeline frames drawn from their true-colour atlases (read in place, sha256-pinned); weave art '
                            'desaturated and re-tinted: saidin warm white, turbulent and quick; saidar neutral white, calm. '
                            'F3 switches new/classic in game. Derivatives PENDING review, licence review required upstream.',
                    'items': items})
    rc = PRIVATE / 'route-captures.json'
    if rc.exists():
        d = json.loads(rc.read_text())
        items = []
        for view in ('route-start-side', 'route-junction', 'route-start', 'route-passage'):
            if not all(view in d.get(c, {}) for c in ('original', 'm44', 'm45')):
                continue
            imgs = [Image.open(d[c][view]).convert('RGB') for c in ('original', 'm44', 'm45')]
            w, h = imgs[0].size
            s = Image.new('RGB', (w * 3 + 32, h), (12, 12, 12))
            for i, im in enumerate(imgs):
                s.paste(im, (i * (w + 16), 0))
            p = PRIVATE / 'gallery' / f'route-{view}.png'
            s.save(p)
            items.append(g.item(p, f'{view}: LEFT original look (1999) - MIDDLE M4.4 materials - RIGHT M4.5 (+ second '
                                   f'block wall, window stone). Same camera, owner settings.', ['M4.5', 'Track E']))
        if items:
            out.append({'title': '4. Environment: two more route materials (Track E)',
                        'text': "The next most visible stone materials of the waves' route (about 2 % of the views each), "
                                'same identity-first pipeline and CC0 rock scans as M4/M4.4. Modest at gameplay distance in '
                                'the dark - the lighting fix (section 1) is the larger visible change.', 'items': items})
    menu = [g.shots(f'm45-menu-{r}') for r in ('1280x720', '1920x1080', '2560x1440')]
    items = [g.item(f[0], f'Main menu at {r}: Cooperative Survival is the second entry, with the Source emblem and its '
                           f'subtitle', ['M4.5', 'Track F']) for f, r in zip(menu, ('1280x720', '1920x1080', '2560x1440')) if f]
    hud = g.shots('m45-hudres')
    items += [g.item(p, f"HUD at {r}: nine weave slots unchanged, ter'angreal panel bottom right", ['M4.5', 'HUD'])
              for p, r in zip(hud[:3], ('1280x720', '2560x1440', '1920x1080'))]
    if items:
        out.append({'title': '5. Main menu and HUD (Track F)', 'text': 'Original menu code; the entry moved up and '
                    'marked. HUD checked at three resolutions.', 'items': items})
    return out


def main():
    g.OUT.mkdir(parents=True, exist_ok=True)
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.5',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.5 progress captures',
                'subtitle': 'Lighting stability, original ter\'angreal, Source and magical detection, AssetPipeline VFX, '
                            'menu and HUD. In-game, WoTD3D11Drv, invisible desktop. Updated as the work advances.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': sections()}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print(json.dumps({'gallery': str(g.OUT / 'gallery.json'), 'sections': len(manifest['sections']),
                      'items': sum(len(s['items']) for s in manifest['sections'])}, indent=1))


if __name__ == '__main__':
    main()
