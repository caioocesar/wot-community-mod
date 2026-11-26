"""Woven strands for WoTD3D11Drv (Milestone 4.6, Tracks C/D) - AssetPipeline strand sets -> renderer file.

AssetPipeline exports engine-neutral strand sets (``assetpipeline.strand_set/1``, JSON; contract
``AssetPipeline/docs/CONTRACT_STRAND_SET.md``): per strand, polyline control points at fixed time keys in a local
frame (+X forward, +Y left, +Z up, centimetres), a ribbon width per point, opacity and a visible window
[tail, head] per key, a linear colour and a pulse phase, plus material hints. This module reads them **in place**
(from a delivery manifest that pins every file by sha256, or - while iterating - from a folder of sets), checks
them against the contract and writes the one binary file the renderer loads:

    <hd>\\WoTCoop.strands.bin     "WOTSTRD1", pattern table, float4 data (world units)
    <hd>\\WoTCoop.strands.json    provenance: which set, version, sha256, licence and review state per pattern

Pattern ids are the co-op mod's own (``PATTERNS``, mirrored by the constants of ``CoopStrandFx.uc``); the
renderer draws every ``CoopStrandFx`` actor with the pattern of its id. Units: 1 world unit = 1.905 cm (the
conventional UE1 scale; the effects scale their patterns themselves, so the exact factor is not critical).
"""
from __future__ import annotations

import hashlib
import json
import math
import struct
from pathlib import Path

SET_SCHEMA = 'assetpipeline.strand_set/1'
DELIVERY_SCHEMA = 'assetpipeline.wot_strand_delivery/1'
CM_PER_UU = 1.905
MAGIC = b'WOTSTRD2'   # M4.7.1: version 2 records carry the filaments/1 block (152 bytes; the renderer still reads WOTSTRD1)

# id -> (effect family of the strand set, what the co-op mod uses it for). Keep in step with CoopStrandFx.uc.
PATTERNS = {
    1: ('strand_shared_converge_turbulent', 'weave formation, saidin'),
    2: ('strand_shared_converge_fluid', 'weave formation, saidar'),
    3: ('strand_shared_orbit_turbulent', 'Source embraced, saidin; Light Orb forming, saidin'),
    4: ('strand_shared_orbit_fluid', 'Source embraced, saidar; Light Orb forming, saidar'),
    5: ('strand_shared_braid_release', 'Air Lance: preparation and release'),
    6: ('strand_shared_helix_trail', 'Air Lance: flight'),
    7: ('strand_shared_lattice_form', 'Air Shield: forming'),
    8: ('strand_shared_lattice_hold', 'Air Shield: held'),
    9: ('strand_shared_ground_radial', 'Earth Shockwave'),
    10: ('strand_shared_coil_form', 'Water Bind: wrapping'),
    11: ('strand_shared_coil_hold', 'Water Bind: held'),
    12: ('strand_shared_sigil_form', 'Spirit Ward: traced'),
    13: ('strand_shared_sigil_hold', 'Spirit Ward: held'),
    14: ('strand_shared_cone_form', 'Fire Stream: conjuration'),
    15: ('strand_shared_cone_hold', 'Fire Stream: held around the stream'),
    16: ('strand_shared_link_arc', 'circle link to the leader'),
    # M4.6.1: strand generation v002 (AssetPipeline composition "gesture") - first/third-person formations
    17: ('strand_shared_gesture_spiral_forward_turbulent', 'Air Lance formation, saidin'),
    18: ('strand_shared_gesture_spiral_forward_fluid', 'Air Lance formation, saidar'),
    19: ('strand_shared_gesture_knot_forward_short_turbulent', 'Fire Stream formation, saidin'),
    20: ('strand_shared_gesture_knot_forward_short_fluid', 'Fire Stream formation, saidar'),
    21: ('strand_shared_gesture_knot_expand_turbulent', 'Air Shield formation, saidin'),
    22: ('strand_shared_gesture_knot_expand_fluid', 'Air Shield formation, saidar'),
    23: ('strand_shared_gesture_ring_down_turbulent', 'Earth Shockwave formation, saidin'),
    24: ('strand_shared_gesture_ring_down_fluid', 'Earth Shockwave formation, saidar'),
    25: ('strand_shared_gesture_curl_forward_turbulent', 'Water Bind formation, saidin'),
    26: ('strand_shared_gesture_curl_forward_fluid', 'Water Bind formation, saidar'),
    27: ('strand_shared_gesture_ring_settle_turbulent', 'Spirit Ward formation, saidin'),
    28: ('strand_shared_gesture_ring_settle_fluid', 'Spirit Ward formation, saidar'),
}
# M4.7.1: organic strands (AssetPipeline generator v4, composition "organic": bundles + filaments), turbulent (saidin) at
# the even id, harmonious (saidar) at the odd id after it. Mirrored by CoopStrandFx.SP_ORG_* (base + 1 for saidar).
ORGANIC = [('embrace', 'Source embraced'), ('spiral_forward', 'Air Lance formation'), ('ignite', 'Fire Stream ignition'),
           ('sphere_form', 'Fireball formation'), ('expand', 'Air Shield formation'), ('surface_hold', 'Air Shield held'),
           ('ground_drive', 'Earth Shockwave formation'), ('curl_forward', 'Water Bind formation'), ('coil_hold', 'Water Bind held'),
           ('ring_settle', 'Spirit Ward formation'), ('ground_hold', 'Spirit Ward held'), ('orb_form', 'Light Orb forming'),
           ('link_flow', 'circle link')]
ORGANIC_BASE = 30
for _i, (_fam, _use) in enumerate(ORGANIC):
    PATTERNS[ORGANIC_BASE + 2 * _i] = (f'strand_shared_organic_{_fam}_turbulent', f'{_use}, saidin (organic)')
    PATTERNS[ORGANIC_BASE + 2 * _i + 1] = (f'strand_shared_organic_{_fam}_harmonious', f'{_use}, saidar (organic)')
# M4.8: the silk sets (AssetPipeline ADR-161: the same families, slower layered flow, 12 filaments per strand, deeper volume);
# the organic ones stay for the F4 A/B. Mirrored by CoopStrandFx.SP_SILK.
SILK_BASE = 60
for _i, (_fam, _use) in enumerate(ORGANIC):
    PATTERNS[SILK_BASE + 2 * _i] = (f'strand_shared_silk_{_fam}_turbulent', f'{_use}, saidin (silk)')
    PATTERNS[SILK_BASE + 2 * _i + 1] = (f'strand_shared_silk_{_fam}_harmonious', f'{_use}, saidar (silk)')


class StrandError(RuntimeError):
    pass


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def family(set_id: str) -> str:
    """Effect family of a set id: the id without its trailing version token (_v001)."""
    head, sep, tail = set_id.rpartition('_v')
    return head if sep and tail.isdigit() else set_id


def validate(d: dict) -> list[str]:
    """Contract checks (stdlib re-implementation; the renderer trusts nothing it did not check)."""
    errs: list[str] = []
    if d.get('schema') != SET_SCHEMA:
        return [f'schema {d.get("schema")!r}, expected {SET_SCHEMA}']
    for key in ('set_id', 'version', 'frame', 'timing', 'sampling', 'material', 'strands', 'licensing'):
        if key not in d:
            errs.append(f'missing {key!r}')
    if errs:
        return errs
    if d['frame'].get('units') != 'cm' or d['frame'].get('forward') != '+X' or d['frame'].get('up') != '+Z':
        errs.append('frame must be +X forward, +Z up, centimetres')
    if d['licensing'].get('contains_game_content', True) is not False:
        errs.append('licensing.contains_game_content must be false')
    f = d.get('filaments')
    if f is not None:
        for k, (lo, hi) in {'count': (1, 16), 'spread_cm': (0, 20), 'width_ratio': (0.05, 1), 'opacity_ratio': (0, 1)}.items():
            if not (isinstance(f.get(k), (int, float)) and lo <= f[k] <= hi):
                errs.append(f'filaments.{k} out of range')
        for k in FIL_KEYS:
            if not isinstance(f.get(k), (int, float)) or not math.isfinite(f[k]):
                errs.append(f'filaments.{k} missing or not finite')
    t, smp = d['timing'], d['sampling']
    K, S, P = int(t.get('keys', 0)), int(smp.get('strands', 0)), int(smp.get('points', 0))
    dur, rate = float(t.get('duration_s', 0)), float(t.get('key_rate_hz', 0))
    if not (dur > 0 and rate > 0) or K != int(round(dur * rate)) + (0 if t.get('loop') else 1):
        errs.append('keys do not match duration x key rate')
    if not (1 <= S <= 64 and 2 <= P <= 64) or len(d['strands']) != S:
        errs.append('strand/point counts out of range or inconsistent')
    for st in d['strands']:
        if len(st.get('keys', [])) != K:
            errs.append(f'{st.get("id")}: {len(st.get("keys", []))} keys, expected {K}')
            break
        col = st.get('color_linear', [])
        if len(col) != 3 or not all(0 <= c <= 4 for c in col):
            errs.append(f'{st.get("id")}: bad colour')
        for key in st['keys']:
            if len(key['p']) != P or len(key['w']) != P:
                errs.append(f'{st["id"]}: point count')
                break
            if not all(math.isfinite(v) and abs(v) < 1e5 for q in key['p'] for v in q) or not all(0 < w < 100 for w in key['w']):
                errs.append(f'{st["id"]}: point or width out of range')
                break
            if not (0 <= key['t'] <= key['h'] + 1e-6 <= 1 + 1e-6 and 0 <= key['o'] <= 1):
                errs.append(f'{st["id"]}: window/opacity out of range')
                break
    return errs


def material(d: dict) -> list[float]:
    m = d['material']
    return [float(m.get('core_width', 0.34)), float(m.get('glow', 0.4)), float(m.get('flow_speed', 1.5)),
            float(m.get('flow_frequency', 2.5)), float(m.get('flicker', 0.0)), float(m.get('head_glow', 0.0)),
            float(m.get('depth_fade_cm', 10.0)) / CM_PER_UU, float(m.get('intensity', 1.6))]


FIL_KEYS = ('count', 'spread_cm', 'twist_turns', 'twist_rate', 'wander', 'wander_freq', 'wander_rate', 'width_ratio', 'opacity_ratio')


def filaments(d: dict) -> list[float]:
    """The filaments/1 block as the renderer's 12 floats (spread in world units); none = the strand alone."""
    f = d.get('filaments')
    if not f:
        return [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0]
    v = [float(f[k]) for k in FIL_KEYS]
    v[1] /= CM_PER_UU
    return v + [0.0, 0.0, 0.0]


def pack(patterns: list[tuple[int, str, dict]]) -> bytes:
    """[(id, name, strand set)] -> the renderer file (layout: native/wotd3d11drv/WoTStrands.cpp PatternRecord)."""
    table, data = [], []
    for pid, name, d in patterns:
        K, S, P = d['timing']['keys'], d['sampling']['strands'], d['sampling']['points']
        points_off = len(data)
        for k in range(K):
            for st in d['strands']:
                key = st['keys'][k]
                for q, w in zip(key['p'], key['w']):
                    data.append((q[0] / CM_PER_UU, q[1] / CM_PER_UU, q[2] / CM_PER_UU, w / CM_PER_UU))
        key_off = len(data)
        for k in range(K):
            for st in d['strands']:
                key = st['keys'][k]
                data.append((key['o'], key['h'], min(key['t'], key['h']), 0.0))
        strand_off = len(data)
        for st in d['strands']:
            data.append((*st['color_linear'], st.get('phase', 0.0)))
        nm = name.encode('ascii', 'replace')[:31]
        table.append(struct.pack('<32s4I2fI8f3I', nm, pid, K, S, P, float(d['timing']['duration_s']),
                                 float(d['timing']['key_rate_hz']), 1 if d['timing'].get('loop') else 0,
                                 *material(d), points_off, key_off, strand_off) + struct.pack('<12f', *filaments(d)))
    out = bytearray(MAGIC + struct.pack('<2I', len(patterns), len(data)))
    for rec in table:
        assert len(rec) == 152
        out += rec
    for v in data:
        out += struct.pack('<4f', *v)
    return bytes(out)


def _find_sets_in_folder(folder: Path) -> dict[str, Path]:
    """family -> newest strand_set.json under a folder of exported sets (development source)."""
    found: dict[str, tuple[int, Path]] = {}
    for p in sorted(Path(folder).glob('*/strand_set.json')):
        d = json.loads(p.read_text(encoding='utf-8'))
        fam, ver = family(d.get('set_id', p.parent.name)), int(d.get('version', 0))
        if fam not in found or ver > found[fam][0]:
            found[fam] = (ver, p)
    return {k: v[1] for k, v in found.items()}


def convert(hd: Path, delivery: Path | list | None = None, source: Path | None = None) -> dict:
    """Write <hd>/WoTCoop.strands.bin (+ .json provenance) from pinned deliveries and/or a development folder.

    Several deliveries may be given (M4.6.1: the M4.6 sets plus the v002 gestures); a later one overrides a family
    of an earlier one, and a development folder overrides both (unpinned, for iteration only)."""
    files: dict[str, tuple[Path, str | None, dict]] = {}
    origins = []
    deliveries = [] if delivery is None else (list(delivery) if isinstance(delivery, (list, tuple)) else [delivery])
    for dv in deliveries:
        man = json.loads(Path(dv).read_text(encoding='utf-8'))
        if man.get('schema') != DELIVERY_SCHEMA:
            raise StrandError(f'{dv}: schema {man.get("schema")!r}, expected {DELIVERY_SCHEMA}')
        if man.get('contains_game_content', True) is not False:
            raise StrandError(f'{dv}: contains_game_content must be false')
        for s in man['sets']:
            files[family(s['set_id'])] = (Path(man['root']) / s['path'], s['sha256'], s)
        origins.append(f'delivery {Path(dv).as_posix()}')
    if source:
        for fam, p in _find_sets_in_folder(source).items():
            files[fam] = (p, None, {})
        origins.append(f'development folder {Path(source).as_posix()} (not a pinned delivery)')
    if not origins:
        raise StrandError('give a delivery manifest or a source folder')
    origin = ' + '.join(origins)
    patterns, prov = [], {'origin': origin, 'patterns': {}}
    for pid, (fam, use) in sorted(PATTERNS.items()):
        if fam not in files:
            raise StrandError(f'pattern {pid} ({fam}): no strand set')
        path, pinned, meta = files[fam]
        digest = sha256(path)
        if pinned and digest != pinned:
            raise StrandError(f'{path}: sha256 {digest} does not match the delivery ({pinned})')
        d = json.loads(path.read_text(encoding='utf-8'))
        errs = validate(d)
        if errs:
            raise StrandError(f'{path}: {errs[:4]}')
        patterns.append((pid, d['set_id'], d))
        prov['patterns'][str(pid)] = {'use': use, 'set_id': d['set_id'], 'version': d['version'], 'sha256': digest,
                                      'path': str(path), 'composition': d.get('composition'), 'style': d.get('style'),
                                      'keys': d['timing']['keys'], 'strands': d['sampling']['strands'], 'points': d['sampling']['points'],
                                      'licensing': d['licensing'].get('state'), 'review': (d.get('review') or {}).get('art_class'),
                                      'pinned': bool(pinned)}
    blob = pack(patterns)
    hd = Path(hd)
    hd.mkdir(parents=True, exist_ok=True)
    (hd / 'WoTCoop.strands.bin').write_bytes(blob)
    prov['file'] = {'name': 'WoTCoop.strands.bin', 'bytes': len(blob), 'sha256': hashlib.sha256(blob).hexdigest()}
    (hd / 'WoTCoop.strands.json').write_text(json.dumps(prov, indent=1), encoding='utf-8')
    return prov
