"""AssetPipeline VFX for the co-op mod (Milestone 4.5, Track D) - validation and conversion.

AssetPipeline delivers legacy-UE1 VFX packages (``integrations/assetpipeline/<effect>/delivery_manifest.json``,
schema ``assetpipeline.wot_legacy_delivery/1``): per technical profile a package folder in the AssetPipeline
outputs with 8-bit BMP frames (``ue1_stock``) and true-colour PNG flipbook atlases + ``neutral/flipbooks.json``
(schema ``assetpipeline.flipbook_set/1``). This module reads them **in place** (nothing is copied into Git or
into the AssetPipeline folders, nothing there is modified) and writes two build products:

* ``<assets>/CoopVfxAP.uc`` + the BMP frames it imports (``#exec TEXTURE IMPORT``, group per set): the UE1
  textures of the mod package, i.e. the fallback every renderer shows;
* ``<hd>/WoTCoop.vfx.ini``: the WoTD3D11Drv descriptor mapping each of those frame textures to its cell of the
  true-colour atlas (absolute path into the delivery, read by the renderer; optional tint/desaturation).

Every consumed file is checked against the sha256 recorded in the delivery manifest; any mismatch stops the
conversion. Approval, licence and production-readiness states are copied into ``vfx-provenance.json`` as they
are recorded upstream - this tool never approves anything.
"""
from __future__ import annotations

import hashlib
import json
import shutil
from pathlib import Path

DELIVERY_SCHEMA = 'assetpipeline.wot_legacy_delivery/1'
FLIPBOOK_SCHEMA = 'assetpipeline.flipbook_set/1'
LEGACY_SCHEMA = 'assetpipeline.vfx_legacy_ue1/1'

# The sets the co-op mod uses. ``group`` is the texture group inside WoTCoop.u, ``base`` the name stem
# (frame textures are "<base>_<anim>NN"). Saidin and saidar take the same weave art twice, with the art's
# own hue dropped and their own white (lore: saidin warm, saidar neutral; see ONE_POWER_VISUAL_IDENTITY.md).
SETS = [
    dict(effect='fireball_v005', stock='vfx_shared_fireball_6c_v005__ue1_stock',
         neutral='vfx_shared_fireball_6c_v005__ue1_wotd3d11', group='APFire', base='APFire',
         anims=['prep', 'conj', 'core', 'puff', 'ember', 'impact', 'dissip'], tint=(1.0, 1.0, 1.0), desaturate=False),
    dict(effect='arcane_weaving_v004', stock='vfx_shared_arcane_weave_6c_v004__ue1_stock__corebloom',
         neutral='vfx_shared_arcane_weave_6c_v004__ue1_wotd3d11__corebloom', group='APSaidin', base='APSaidin',
         anims=['strands', 'mote', 'core'], tint=(1.0, 0.88, 0.70), desaturate=True),
    dict(effect='arcane_weaving_v004', stock='vfx_shared_arcane_weave_6c_v004__ue1_stock__corebloom',
         neutral='vfx_shared_arcane_weave_6c_v004__ue1_wotd3d11__corebloom', group='APSaidar', base='APSaidar',
         anims=['strands', 'mote', 'core'], tint=(0.93, 0.97, 1.0), desaturate=True),
]


class VfxError(RuntimeError):
    pass


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def load_delivery(path: Path) -> dict:
    d = json.loads(Path(path).read_text(encoding='utf-8'))
    if d.get('schema') != DELIVERY_SCHEMA:
        raise VfxError(f'{path}: schema {d.get("schema")!r}, expected {DELIVERY_SCHEMA}')
    if d.get('contains_game_content') is not False:
        raise VfxError(f'{path}: the delivery does not declare contains_game_content=false')
    return d


def package_entry(delivery: dict, name: str) -> dict:
    for p in delivery.get('packages', []):
        if p.get('package') == name:
            return p
    raise VfxError(f'package {name} not in the delivery manifest')


def pinned_hashes(pkg: dict) -> dict:
    """relative path -> sha256 as recorded in the delivery manifest (plus manifest.json and flipbooks.json)."""
    out = {f['path'].replace('\\', '/'): f['sha256'] for f in pkg.get('files', []) if 'path' in f and 'sha256' in f}
    if pkg.get('manifest_sha256'):
        out.setdefault('manifest.json', pkg['manifest_sha256'])
    n = pkg.get('engine_neutral') or {}
    if n.get('file') and n.get('sha256'):
        out.setdefault(n['file'].replace('\\', '/'), n['sha256'])
    return out


def verified(pkg: dict, rel: str, cache: dict) -> Path:
    """The file of a package after its sha256 matched the pinned value (refused when unpinned or different)."""
    rel = rel.replace('\\', '/')
    root = Path(pkg['path'])
    pins = pinned_hashes(pkg)
    if rel not in pins:
        raise VfxError(f'{pkg["package"]}/{rel}: no sha256 recorded in the delivery manifest')
    path = root / rel
    if not path.is_file():
        raise VfxError(f'{path}: missing')
    key = str(path)
    if key not in cache:
        cache[key] = sha256(path)
    if cache[key] != pins[rel]:
        raise VfxError(f'{path}: sha256 {cache[key][:12]} differs from the delivery manifest ({pins[rel][:12]})')
    return path


def convert(integrations: Path, assets: Path, hd: Path, sets=None) -> dict:
    sets = sets or SETS
    assets.mkdir(parents=True, exist_ok=True)
    hd.mkdir(parents=True, exist_ok=True)
    cache: dict = {}
    execs = ['// Generated by `wotlab vfx` (M4.5) from AssetPipeline deliveries; build input only, never committed.',
             'class CoopVfxAP extends Object abstract;', '']
    ini = ['; Generated by `wotlab vfx` (M4.5): AssetPipeline flipbook atlases for WoTD3D11Drv, read in place.', '[Vfx]']
    sections = []
    prov = {'sets': [], 'note': 'approval/licence states as recorded upstream; nothing approved by this tool'}
    copied = {}
    for s in sets:
        delivery = load_delivery(integrations / s['effect'] / 'delivery_manifest.json')
        stock, neutral = package_entry(delivery, s['stock']), package_entry(delivery, s['neutral'])
        legacy = json.loads(verified(stock, 'manifest.json', cache).read_text(encoding='utf-8'))
        if legacy.get('schema') != LEGACY_SCHEMA:
            raise VfxError(f'{s["stock"]}: manifest schema {legacy.get("schema")!r}')
        fb = json.loads(verified(neutral, (neutral.get('engine_neutral') or {}).get('file', 'neutral/flipbooks.json'),
                                 cache).read_text(encoding='utf-8'))
        if fb.get('schema') != FLIPBOOK_SCHEMA:
            raise VfxError(f'{s["neutral"]}: flipbooks schema {fb.get("schema")!r}')
        books = {b['id']: b for b in fb['flipbooks']}
        frames_of = {}
        for t in legacy.get('textures', []):
            frames_of.setdefault(t['animation'], []).append(t)
        entry = {'set': s['group'], 'effect': s['effect'], 'stock_package': s['stock'], 'neutral_package': s['neutral'],
                 'source_approval': delivery.get('source_approval'), 'derivative_review': delivery.get('derivative_review'),
                 'licence': (delivery.get('licence') or {}).get('licence'), 'anims': {}}
        for anim in s['anims']:
            if anim not in books or anim not in frames_of:
                raise VfxError(f'{s["effect"]}: animation {anim} missing (neutral or stock)')
            b, bmps = books[anim], sorted(frames_of[anim], key=lambda t: t['frame'])
            n = min(b['frames'], len(bmps))
            if n != b['frames'] or n != len(bmps):
                raise VfxError(f'{s["effect"]}/{anim}: {b["frames"]} neutral frames vs {len(bmps)} BMP frames')
            atlas = verified(neutral, b['file'], cache)
            for t in bmps:
                src = verified(stock, t['file'], cache)
                dst_name = f'ap_{s["effect"]}_{Path(t["file"]).name}'.lower()
                if dst_name not in copied:
                    shutil.copy2(src, assets / dst_name)
                    copied[dst_name] = cache[str(src)]
                execs.append(f'#exec TEXTURE IMPORT NAME={s["base"]}_{anim}{t["frame"]:02d} FILE=Textures\\{dst_name} '
                             f'GROUP={s["group"]} MIPS=ON')
            k = sum(1 for line in sections if line.startswith('[Set'))
            sections += [f'[Set{k}]', f'Atlas={atlas}', f'Prefix=wotcoop.{s["group"].lower()}.{s["base"].lower()}_{anim}',
                         f'Cols={b["grid"]["cols"]}', f'FrameW={b["frame_px"][0]}', f'FrameH={b["frame_px"][1]}',
                         f'Frames={n}', 'Tint=' + ' '.join(f'{c:.3f}' for c in s['tint']),
                         f'Desaturate={1 if s["desaturate"] else 0}', f'; sha256 {cache[str(atlas)]}', '']
            entry['anims'][anim] = {'frames': n, 'fps': b.get('fps'), 'loop': b.get('loop'), 'frame_px': b['frame_px'],
                                    'atlas': str(atlas), 'atlas_sha256': cache[str(atlas)]}
        prov['sets'].append(entry)
    ini.insert(2, f'Sets={sum(1 for l in sections if l.startswith("[Set"))}')
    (assets / 'CoopVfxAP.uc').write_text('\r\n'.join(execs) + '\r\n', encoding='ascii')
    (hd / 'WoTCoop.vfx.ini').write_text('\r\n'.join(ini + [''] + sections) + '\r\n', encoding='ascii')
    prov['bmp_frames'] = copied
    (assets / 'vfx-provenance.json').write_text(json.dumps(prov, indent=1), encoding='utf-8')
    return prov
