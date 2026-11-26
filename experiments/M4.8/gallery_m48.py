"""M4.8 owner review gallery (LOCAL ONLY - game-derived images; never upload or publish).

`evidence-gallery/1` manifest for AssetPipeline's read-only external evidence galleries (ADR-123; re-read on every request) +
reduced JPEGs and index.html. `waves_m48.py sheets` calls it after every capture set. Every item is PENDING_OWNER_REVIEW.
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

g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.8')
g.IMG = g.OUT / 'img'
P = (CACHE_DIR / 'private/m4_8')


def main():
    g.OUT.mkdir(parents=True, exist_ok=True)
    data = {}
    if (P / 'waves.json').exists():
        data = json.loads((P / 'waves.json').read_text(encoding='utf-8'))
    secs = []
    v = data.get('all')
    if v:
        items = []
        kinds = {o['wave']: o for o in v.get('over', [])}
        acc = v.get('accounting', [])
        for w in range(1, 9):
            f = P / f'all-wave{w}.jpg'
            o = kinds.get(str(w), {})
            a = acc[w - 1] if w - 1 < len(acc) else {}
            if f.exists():
                cap = (f'Wave {w}: {o.get("kind", "?")} - warning, first seconds, middle (gameplay distance, first person). '
                       f'Objective done={o.get("done")} failed={o.get("failed")}; {o.get("spawned")} Shadowspawn, {o.get("seconds")} s; '
                       f'kills {a.get("kills")}, duplicate reports {a.get("duplicates")}.')
                if o.get('kind') == 'Siege':
                    cap += f' Seal left at {a.get("seal")} %, at most {a.get("at-seal-max", "?")} Shadowspawn at the Seal at once.'
                items.append(g.item(f, cap, ['M4.8', 'waves', o.get('kind', '')]))
            f = P / f'all-upgrade{w}.jpg'
            if f.exists():
                items.append(g.item(f, f'The upgrade screen after wave {w} (U; mouse or 1/2/3) - three offers, the chosen stacks listed above the abilities.',
                                    ['M4.8', 'upgrades', 'UI']))
        f = P / 'all-end.jpg'
        if f.exists():
            items.append(g.item(f, f'The end of the defence: {v.get("end")}.', ['M4.8']))
        last = acc[-1] if acc else {}
        secs.append({'title': '1. Every archetype in one defence (solo, easy, Mashadar on): ' + v.get('plan', ''),
                     'text': f'Ends {v.get("end")}; script errors {v.get("script_errors")}. Elite: {"; ".join(v.get("elite", []))}. '
                             f'Rewards: {", ".join(v.get("rewards", [])) or "none"}. Upgrades: {", ".join(v.get("upgrades_taken", []))}. '
                             f'Navigation over the match: {last.get("stuck-moves")} repositioned to a reachable point, {last.get("nopath-moves")} for no path, '
                             f'{last.get("wander-moves")} brought back from wandering. The scripted channeler was kept alive by the test guard '
                             f'({last.get("guard-heals")} heals) so that all eight waves are reached; balance is judged in the separate 1-4 player runs. '
                             'PENDING_OWNER_REVIEW.',
                     'items': items})
    silk = P / 'silk' / 'silk.json'
    if silk.exists():
        sj = json.loads(silk.read_text(encoding='utf-8'))
        g.IMG.mkdir(parents=True, exist_ok=True)
        for src in ('saidin', 'saidar'):
            items = []
            for tag in sorted((sj.get(f'silk-{src}') or {}).get('bursts', {})):
                for look, what in (('silk', 'SILK (M4.8, new)'), ('organic', 'organic (M4.7.1, previous)')):
                    a = P / 'silk' / f'{look}-{src}-{tag}.webp'
                    if not a.exists():
                        continue
                    import shutil
                    shutil.copyfile(a, g.IMG / f'silk-{a.name}')
                    full = f'img/silk-{a.name}'
                    st = P / 'silk' / f'{look}-{src}-{tag}-strip.jpg'
                    if st.exists():
                        shutil.copyfile(st, g.IMG / f'silk-{st.name}')
                        full = f'img/silk-{st.name}'
                    items.append({'file': f'img/silk-{a.name}', 'full': full,
                                  'caption': f'{src} {tag[4:]}: {what} - animated at the real frame times (normal game speed); open for the strip',
                                  'labels': ['M4.8', 'strands', look, src, 'motion']})
            if items:
                secs.append({'title': f'4{"a" if src == "saidin" else "b"}. Threads of the One Power, {src}: SILK (new) beside ORGANIC (previous)',
                             'text': 'The same cast captured twice in play, once per look (F4 cycles silk -> organic -> the M4.7 gestures). Silk: '
                                     'AssetPipeline ADR-161 - slower primary flow, moderate secondary twist, slow micro-motion; 12 filaments per '
                                     'strand (was 6) in a deeper volume; formations run 1.35x longer and overlap the cast instead of delaying it. '
                                     'PENDING_OWNER_REVIEW - judge them in play, not only here.',
                             'items': items})
    wj = P / 'world' / 'world.json'
    if wj.exists():
        w = json.loads(wj.read_text(encoding='utf-8'))
        caps = {'sky-north': 'From the courtyard centre, looking up (north): the only sky seen there is a small misty opening',
                'sky-south': 'Looking up (south): a dark vault - no sky',
                'horizon-east': 'Towards the horizon, east: walls (carved MordethT stone) - no mountains in view',
                'horizon-north': 'North: the gate arch', 'horizon-west': 'West: walls', 'horizon-south': 'South: the lit passage',
                'floor': 'The floor close (stone tiles): the remastered materials against the original',
                'far5': 'The open part of the level (path node at -10300, 4512): the sky and the distant mountains ARE seen here - overcast sky, low-resolution blurred mountain silhouette (ScottT.mountain2, 256 px palettised), battlements and a statue; identical in both looks (never remastered)'}
        for i in range(4):
            caps[f'open-{i}'] = f'The open area, looking {("east", "north", "west", "south")[i]} a little above the horizon: the M4.9 prototype sky (an original moonlit overcast, 2048 px; the mountains are still the original - a procedural range was tried and rejected) against the original look'
        caps['open-up'] = 'The open area, looking up: the M4.9 prototype sky - moonlit clouds with silver edges and starry rifts where the original is a flat grey'
        items = []
        for v in ('far5', 'sky-north'):
            f = P / 'world' / f'{v}-before-sky.jpg'
            if f.exists():
                items.append(g.item(f, f'{v} BEFORE the M4.9 sky prototype (the M4.8 build without it; left now, right the original)', ['M4.9', 'world', 'sky', 'before']))
        for v in w.get('views', []):
            f = P / 'world' / f'{v}.jpg'
            cap = caps.get(v, f'Far view {v[3:]} (a path node far from the courtyard, at {w.get("far_at", {}).get(v[3:], "?")}), looking up and outwards')
            items.append(g.item(f, cap + '. Left: now; right: the original look.', ['M4.9', 'world', 'sky' if 'sky' in v or 'far' in v else 'materials']))
        secs.append({'title': '5. The world as the player sees it (M4.9 audit): sky, horizon, materials',
                     'text': 'Captured in play (Arena_05), current build against the original look (F7). Finding: from the courtyard where '
                             'the defence is fought almost no sky shows (a small misty opening) and no mountains - the walls, arches and '
                             'floors fill the view, so M4.9 starts with the architecture and the light, and the sky only where the far '
                             'views show it. Audit data: docs/research/WORLD_REMASTER_M49_PLAN.md.',
                     'items': items})
    bal = data.get('balance') or {}
    if bal:
        items, lines = [], []
        for n in sorted(bal):
            b = bal[n]
            e = b.get('end') or ['?', '?', '?', '?']
            dm = b.get('damage') or ['?'] * 4
            lines.append(f'{n} player(s): {e[0]} after wave {e[1]}, {e[2]} kills, {b.get("players_down")} falls, '
                         f'damage dealt {dm[1]} / taken {dm[3]}, script errors {b.get("script_errors")}')
            f = P / f'bal{n}.jpg'
            if f.exists():
                items.append(g.item(f, f'{n} player(s), the same seeded defence (normal): wave 3 (Siege) and 5 (Elite) at gameplay distance, the end.',
                                    ['M4.8', 'balance', f'{n}p']))
        secs.append({'title': '1b. Balance, one to four players (seed 399, normal, no test guard)',
                     'text': '; '.join(lines) + '. Loopback multiplayer on one machine (dedicated server + clients); real LAN not tested.',
                     'items': items})
    for src in ('saidin', 'saidar'):
        v = data.get(src)
        if not v:
            continue
        items = []
        kinds = {o['wave']: o for o in v.get('over', [])}
        for w in range(1, 6):
            f = P / f'{src}-wave{w}.jpg'
            if f.exists():
                o = kinds.get(str(w), {})
                cap = f'Wave {w}: {o.get("kind", "?")} - warning (direction marker on the banner), first seconds, middle.'
                if o:
                    cap += f' Objective done={o.get("done")} failed={o.get("failed")}; {o.get("spawned")} Shadowspawn over {o.get("seconds")} s.'
                items.append(g.item(f, cap, ['M4.8', 'waves', src, o.get('kind', '')]))
        f = P / f'{src}-end.jpg'
        if f.exists():
            items.append(g.item(f, f'The end of the defence: {v.get("end")}.', ['M4.8', src]))
        if items:
            secs.append({'title': f'{"2" if src == "saidin" else "3"}. A five-wave defence, {src} (plan: {v.get("plan", "")})',
                         'text': 'The Wave Director picks every wave\'s archetype from the seed, announces it with its direction during the '
                                 'preparation, paces groups under an active cap and judges the objective. Upgrades chosen: '
                                 + ', '.join(v.get('upgrades_taken', [])) + '. Rewards: ' + (', '.join(v.get('rewards', [])) or 'none') + '. PENDING_OWNER_REVIEW.',
                         'items': items})
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.8',
                'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.8 captures (Cooperative Survival 2.0)',
                'subtitle': 'The Wave Director: archetypes, objectives (Defend the Seal, Purification, Survival), upgrades, ter\'angreal rewards. '
                            'In-game, WoTD3D11Drv, invisible desktop; updated after every capture set.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': secs}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print(json.dumps({'gallery': str(g.OUT / 'gallery.json'), 'sections': len(secs), 'items': sum(len(s['items']) for s in secs)}))


if __name__ == '__main__':
    main()
