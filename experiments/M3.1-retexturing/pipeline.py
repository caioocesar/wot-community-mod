"""M3.1 multi-stage reconstruction of MordethT.SurfaceFloor.StonStre4801c1 (private, local).

Stage A structure (wotlab.material_structure) -> periodic learned base -> region-masked
local diffusion -> region-aware integration with procedural detail -> per-region colour
-> seam checks and tiling sheets. Run with PYTHONPATH=tools. All outputs stay in the
private cache; the ComfyUI endpoint is hard-coded to loopback (no upload anywhere).

    python pipeline.py structure --out <private>/m3_1
    python pipeline.py base      --out ... --comfy <cache>/comfy-isolated
    python pipeline.py diffuse   --out ... --comfy ... --candidate C2   (and C3)
    python pipeline.py build     --out ...                              (C1, C2, C3)
"""
from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.append(str(Path(__file__).resolve().parents[1] / 'M3-retexturing'))
from workflow import safe_dir, save_json, digest  # noqa: E402  (M3 output guard)

from wotlab import material_structure as ms  # noqa: E402
from wotlab import material_detail as md  # noqa: E402
from wotlab.texture_detail import metrics, repeat_sheet  # noqa: E402

SIZE = 2048
SEED = 20261015
LAYER_SEED = {'C1': 1, 'C2': 2, 'C3': 3}
PROMPT_BASE = ('Top-down flat albedo texture of old weathered paving stones in a ruined dark fantasy city. '
               'Irregular dark grey-brown stones laid in horizontal runs, set in pale worn lime mortar. '
               'Keep every stone, joint and border exactly where it is. ')
PROMPTS = {
    # C2 uses the 'C3-d078' run below (prompt and strength kept for reproduction).
    'C2': PROMPT_BASE + ('Richly detailed rough cleft stone: crystalline mineral grain, mottled darker and lighter '
                         'mineral inclusions, pitting, erosion, worn chipped edges, dirt in the mortar. Matte, even '
                         'light, no cast shadows, no highlights, no moss, no text, no new stones.'),
    'C3': PROMPT_BASE + ('Crisp high-resolution photo texture of rough weathered granite: sharp gritty granular '
                         'mineral grain with light and dark crystals, fine pits, hairline cracks, eroded chipped '
                         'stone edges, sandy pale mortar. Matte, even light, no cast shadows, no highlights, no moss, '
                         'no text, no new stones.'),
    # Rejected after engine review (too soft, adds little): denoise 0.55 balanced prompt.
    'C2-d055': PROMPT_BASE + ('Natural eroded granite surface with fine mineral grain, small pits, hairline cracks, '
                              'slightly chipped rounded edges and grime in the joints. Matte, even light, no shadows, '
                              'no highlights, no moss, no text, no new stones.'),
}
# Region-aware diffusion strength (fraction of the KSampler denoise) per Stage A region.
DIFFUSION = {
    'C2': {'denoise': 0.78, 'core': 1.0, 'edge': 0.8, 'joint': 0.3, 'strip': 0.5, 'steps': 12},
    'C3': {'denoise': 0.95, 'core': 1.0, 'edge': 0.75, 'joint': 0.25, 'strip': 0.5, 'steps': 12},
    'C2-d055': {'denoise': 0.55, 'core': 1.0, 'edge': 0.75, 'joint': 0.25, 'strip': 0.45, 'steps': 12},
}
# Stage C/D parameters. C1 has no diffusion (learned restoration + procedural detail only).
CANDIDATES = {
    'C1': {'ai': None, 'ai_stone_sigma': 0.0, 'grain': 0.04, 'strip_grain': 0.6, 'pits': 0.10, 'cracks': 0.08,
           'wear': 0.04, 'grime': 0.15, 'crack_density': 0.5, 'colour_strength': 1.0, 'std_floor': 1.0,
           'lock_texels': 0.75, 'lock_structure_texels': 0.75, 'grit': 0.35},
    'C2': {'ai': 'C2', 'ai_stone': 1.0, 'ai_edge': 0.8, 'ai_joint': 0.2, 'ai_strip': 0.6, 'ai_chroma': 0.35,
           'ai_stone_sigma': 2.0, 'ai_fine_sigma': 0.6, 'grain': 0.02, 'strip_grain': 0.5, 'pits': 0.14,
           'cracks': 0.16, 'wear': 0.09, 'grime': 0.45, 'crack_density': 1.0, 'colour_strength': 1.0,
           'std_floor': 1.0, 'lock_texels': 2.0, 'lock_structure_texels': 1.0},
    'C3': {'ai': 'C3', 'ai_stone': 1.0, 'ai_edge': 0.9, 'ai_joint': 0.2, 'ai_strip': 0.7, 'ai_chroma': 0.3,
           'ai_stone_sigma': 3.0, 'ai_fine_sigma': 0.75, 'grain': 0.02, 'strip_grain': 0.5, 'pits': 0.16,
           'cracks': 0.22, 'wear': 0.10, 'grime': 0.5, 'crack_density': 1.5, 'colour_strength': 0.9,
           'std_floor': 1.1, 'lock_texels': 3.0, 'lock_structure_texels': 1.0},
}


def load_rgb(path):
    return np.asarray(Image.open(path).convert('RGB'), dtype=np.float32)


def save_rgb(arr, path):
    Image.fromarray(np.clip(np.rint(arr), 0, 255).astype(np.uint8)).save(path)


def structure(out):
    src = Image.open(out / 'source.png').convert('RGB')
    t = time.time()
    st = ms.analyse(src, SIZE)
    np.savez_compressed(out / 'structure.npz', joint=st.joint, labels=st.labels, strip=st.strip,
                        interior=st.interior, edge_band=st.edge_band, distance=st.distance)
    stats = {**st.stats, 'seconds': round(time.time() - t, 2), 'parameters': {
        'joint_sigma_texels': 0.75, 'fine_texels': 0.75, 'coarse_texels': 2.0, 'basin_depth': 14.0,
        'joint_reach_texels': 3.0, 'low_sigma_texels': 1.5, 'strip_threshold': 0.8}}
    save_json(out / 'structure.json', stats)
    ms.preview(st).save(out / 'structure-preview.png')
    print(json.dumps({k: v for k, v in stats.items() if k != 'polarity_evidence'}, indent=1))
    return st


def load_structure(out):
    src = Image.open(out / 'source.png').convert('RGB')
    return ms.analyse(src, SIZE)


# ---------------------------------------------------------------- local ComfyUI (loopback)

def api(path, payload=None):
    req = urllib.request.Request('http://127.0.0.1:8189' + path,
                                 data=None if payload is None else json.dumps(payload).encode(),
                                 headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=60) as response:
        return json.load(response)


def run_graph(graph, out, name, comfy):
    save_json(out / f'{name}-graph.json', graph)
    sub = api('/prompt', {'prompt': graph, 'client_id': 'wot-m31-local'})
    pid = sub['prompt_id']
    t = time.time()
    while True:
        time.sleep(2)
        h = api('/history/' + pid)
        entry = h.get(pid)
        if entry and entry.get('status', {}).get('completed') is not None:
            if entry['status'].get('completed') or entry['status'].get('status_str') in ('success', 'error'):
                break
        if time.time() - t > 1800:
            raise RuntimeError('generation timed out')
    save_json(out / f'{name}-history.json', h)
    if entry['status'].get('status_str') != 'success':
        raise RuntimeError(f'{name}: generation failed, see history JSON')
    item = entry['outputs']['save']['images'][0]
    img = load_rgb(comfy / 'out' / item['subfolder'] / item['filename'])
    return img, round(time.time() - t, 1)


def base(out, comfy):
    """Periodic learned restoration: Real-ESRGAN x4plus on a wrap-padded source, centre crop
    (no image-border artefacts), periodic Lanczos to 2048, low frequencies locked to the source."""
    src = load_rgb(out / 'source.png')
    pad = 32
    padded = np.pad(src, ((pad, pad), (pad, pad), (0, 0)), mode='wrap')
    save_rgb(padded, comfy / 'in' / 'm31-source-wrap.png')
    graph = {
        'load': {'class_type': 'LoadImage', 'inputs': {'image': 'm31-source-wrap.png'}},
        'model': {'class_type': 'UpscaleModelLoader', 'inputs': {'model_name': 'RealESRGAN_x4plus.pth'}},
        'up': {'class_type': 'ImageUpscaleWithModel', 'inputs': {'upscale_model': ['model', 0], 'image': ['load', 0]}},
        'save': {'class_type': 'SaveImage', 'inputs': {'filename_prefix': 'm31-esrgan', 'images': ['up', 0]}}}
    img, secs = run_graph(graph, out, 'base-esrgan', comfy)
    crop = img[pad * 4:pad * 4 + 1024, pad * 4:pad * 4 + 1024]
    save_rgb(crop, out / 'base-esrgan-1024.png')
    up = ms.periodic_resize(crop, SIZE)
    st = load_structure(out)
    # Lock everything coarser than ~0.75 source texel to the source (colour/layout drift fix).
    texel = SIZE / 256
    low_src, _ = md.frequency_split(st.source_up, 0.75 * texel)
    low_up, hi_up = md.frequency_split(up, 0.75 * texel)
    based = low_src + hi_up
    save_rgb(based, out / 'base.png')
    save_json(out / 'base.json', {'esrgan_seconds': secs, 'pad': pad, 'lock_sigma_texels': 0.75,
                                  'sha256': digest(out / 'base.png'),
                                  'metrics': metrics(Image.open(out / 'source.png'), Image.open(out / 'base.png')),
                                  'seam': md.seam_report(based, texel)})
    print('base written', secs, 's')


def diffusion_mask(st, cfg):
    m = md.region_masks(st)
    mask = (cfg['core'] * m['core'] + cfg['edge'] * m['edge'] + cfg['joint'] * m['joint']
            + cfg['strip'] * m['strip'])
    return np.clip(md.periodic_blur(mask, 2.0), 0, 1)


def quadrant_weights(n, width):
    """Partition of unity over the four half-period offsets; each weight is 0 at its own
    pass's image border, with short transitions (`width` px) at the quarter lines."""
    t = np.arange(n, dtype=np.float32)
    d0 = np.minimum(t, n - t)                 # distance to the border of the unshifted pass
    d1 = n / 2 - d0                           # distance to the border of the half-shifted pass
    w0 = np.clip(0.5 + (d0 - d1) / (2 * width), 0, 1)
    w0 = w0 * w0 * (3 - 2 * w0)               # smoothstep
    return w0, 1 - w0


def diffuse(out, comfy, cand):
    cfg = DIFFUSION[cand]
    st = load_structure(out)
    base_img = load_rgb(out / 'base.png')
    mask = diffusion_mask(st, cfg)
    passes = {}
    n = SIZE
    for oy in (0, n // 2):
        for ox in (0, n // 2):
            tag = f'{cand}-o{ox}-{oy}'
            save_rgb(np.roll(base_img, (oy, ox), (0, 1)), comfy / 'in' / f'm31-{tag}.png')
            m8 = np.rint(np.roll(mask, (oy, ox), (0, 1)) * 255).astype(np.uint8)
            Image.fromarray(np.stack([m8] * 3, -1)).save(comfy / 'in' / f'm31-{tag}-mask.png')
            graph = {
                'load': {'class_type': 'LoadImage', 'inputs': {'image': f'm31-{tag}.png'}},
                'mask': {'class_type': 'LoadImageMask', 'inputs': {'image': f'm31-{tag}-mask.png', 'channel': 'red'}},
                'unet': {'class_type': 'UNETLoader', 'inputs': {'unet_name': 'flux-2-klein-4b.safetensors', 'weight_dtype': 'default'}},
                'diff': {'class_type': 'DifferentialDiffusion', 'inputs': {'model': ['unet', 0]}},
                'clip': {'class_type': 'CLIPLoader', 'inputs': {'clip_name': 'qwen_3_4b.safetensors', 'type': 'flux2', 'device': 'default'}},
                'vae': {'class_type': 'VAELoader', 'inputs': {'vae_name': 'flux2-vae.safetensors'}},
                'small': {'class_type': 'ImageScale', 'inputs': {'image': ['load', 0], 'upscale_method': 'lanczos',
                                                                  'width': 1024, 'height': 1024, 'crop': 'disabled'}},
                'ref': {'class_type': 'VAEEncode', 'inputs': {'pixels': ['small', 0], 'vae': ['vae', 0]}},
                'init': {'class_type': 'VAEEncode', 'inputs': {'pixels': ['load', 0], 'vae': ['vae', 0]}},
                'masked': {'class_type': 'SetLatentNoiseMask', 'inputs': {'samples': ['init', 0], 'mask': ['mask', 0]}},
                'text': {'class_type': 'CLIPTextEncode', 'inputs': {'clip': ['clip', 0], 'text': PROMPTS[cand]}},
                'zero': {'class_type': 'ConditioningZeroOut', 'inputs': {'conditioning': ['text', 0]}},
                'pos': {'class_type': 'ReferenceLatent', 'inputs': {'conditioning': ['text', 0], 'latent': ['ref', 0]}},
                'neg': {'class_type': 'ReferenceLatent', 'inputs': {'conditioning': ['zero', 0], 'latent': ['ref', 0]}},
                'sampler': {'class_type': 'KSampler', 'inputs': {'model': ['diff', 0], 'positive': ['pos', 0], 'negative': ['neg', 0],
                            'latent_image': ['masked', 0], 'seed': SEED, 'steps': cfg['steps'], 'cfg': 1.0,
                            'sampler_name': 'euler', 'scheduler': 'simple', 'denoise': cfg['denoise']}},
                'decode': {'class_type': 'VAEDecode', 'inputs': {'samples': ['sampler', 0], 'vae': ['vae', 0]}},
                'save': {'class_type': 'SaveImage', 'inputs': {'filename_prefix': f'm31-{tag}', 'images': ['decode', 0]}}}
            img, secs = run_graph(graph, out, tag, comfy)
            if img.shape[:2] != (n, n):
                raise RuntimeError(f'{tag}: unexpected size {img.shape}')
            passes[(ox, oy)] = (np.roll(img, (-oy, -ox), (0, 1)), secs)
            print(tag, secs, 's', flush=True)
    wy0, wy1 = quadrant_weights(n, 96)
    wx0, wx1 = wy0, wy1
    wx = {0: wx0, n // 2: wx1}
    wy = {0: wy0, n // 2: wy1}
    lows, highs, wsum2 = 0, 0, 0
    texel = n / 256
    for (ox, oy), (img, _) in passes.items():
        w = (wy[oy][:, None] * wx[ox][None, :])[..., None]
        lo, hi = md.frequency_split(img, 1.0 * texel)
        lows = lows + w * lo
        highs = highs + w * hi
        wsum2 = wsum2 + w * w
    # Keep detail amplitude constant in the cross-fade bands (uncorrelated detail adds in quadrature).
    combined = lows + highs / np.sqrt(np.maximum(wsum2, 0.25))
    save_rgb(combined, out / f'diffusion-{cand}.png')
    save_json(out / f'diffusion-{cand}.json', {'config': cfg, 'prompt': PROMPTS[cand], 'seed': SEED,
              'pass_seconds': {f'{k[0]}-{k[1]}': v[1] for k, v in passes.items()},
              'transition_px': 96, 'sha256': digest(out / f'diffusion-{cand}.png')})


def build(out, names):
    st = load_structure(out)
    src = Image.open(out / 'source.png').convert('RGB')
    base_img = load_rgb(out / 'base.png')
    texel = SIZE / 256
    report = {}
    for name in names:
        p = CANDIDATES[name]
        ai = load_rgb(out / f'diffusion-{p["ai"]}.png') if p['ai'] else None
        img = md.integrate(base_img, st, ai, None, p)
        if p.get('grit'):
            # Restore part of the source's own texel-level crispness that the learned
            # restoration smoothed away: soft-edged source texels, fine band only.
            near = np.asarray(Image.fromarray(np.asarray(src, np.uint8)).resize((SIZE, SIZE), Image.Resampling.NEAREST),
                              np.float32)
            soft_px = md.periodic_blur(near, 0.45 * texel)
            _, sp_hi = md.frequency_split(soft_px, 0.75 * texel)
            _, im_hi = md.frequency_split(img, 0.75 * texel)
            img = img + p['grit'] * (sp_hi - im_hi)
        # Stage C lock: coarse content comes from the source. Stones may keep reconstruction
        # up to `lock_texels`; joints and the strip only up to `lock_structure_texels`.
        m = md.region_masks(st)
        keep = np.clip(m['joint'] + m['strip'] + 0.35 * m['edge'], 0, 1)[..., None]
        locked = {}
        for t in {p['lock_texels'], p['lock_structure_texels']}:
            low_src, _ = md.frequency_split(st.source_up, t * texel)
            _, hi_img = md.frequency_split(img, t * texel)
            locked[t] = low_src + hi_img
        img = keep * locked[p['lock_structure_texels']] + (1 - keep) * locked[p['lock_texels']]
        # Edge reconstruction at the measured boundaries (sharper, irregular stone outlines).
        if p.get('edges', 0):
            img = md.reconstruct_edges(img, st, p['edges'], p.get('edge_width', 0.07), p.get('edge_chip', 0.12),
                                       SEED + LAYER_SEED[name])
        # Procedural, structure-aware layers after the lock so broad grime is not removed.
        layers = md.procedural_layers(st, SEED + LAYER_SEED[name], p['crack_density'])
        img = md.integrate(img, st, None, layers, p)
        img = md.match_colour(img, st, mean_strength=p['colour_strength'], std_floor=p['std_floor'])
        img = np.clip(img, 0, 255)
        path = out / f'{name}.png'
        save_rgb(img, path)
        sheets(out, name, path)
        report[name] = {'sha256': digest(path), 'params': p, 'metrics': metrics(src, Image.open(path)),
                        'seam': md.seam_report(img, texel), 'region_stats': region_stats(img, st)}
        print(name, json.dumps({k: round(v, 3) for k, v in report[name]['metrics'].items() if isinstance(v, float)}))
    report['_source_region_stats'] = region_stats(st.source_up, st)
    prev = json.loads((out / 'candidates.json').read_text()) if (out / 'candidates.json').exists() else {}
    prev.update(report)
    save_json(out / 'candidates.json', prev)


def maps(out, names):
    """Optional supporting maps from structure (not from painted shading); renderer-unused."""
    st = load_structure(out)
    for name in names:
        albedo = load_rgb(out / f'{name}.png')
        m = md.support_maps(st, albedo, SEED)
        Image.fromarray(np.clip(m['height'] * 65535, 0, 65535).astype(np.uint16)).save(out / f'{name}-height.png')
        for k in ('normal', 'roughness', 'ao'):
            Image.fromarray(np.clip(np.rint(m[k] * 255), 0, 255).astype(np.uint8)).save(out / f'{name}-{k}.png')
        save_json(out / f'{name}-maps.json', {
            'height_range': [float(m['height'].min()), float(m['height'].max())],
            'roughness_mean': float(m['roughness'].mean()), 'ao_mean': float(m['ao'].mean()),
            'metallic': 'not produced: ordinary stone is dielectric',
            'derivation': 'stone domes from Stage A interior distance, recessed joints, strip grooves from '
                          'persistent dark columns, plus a small high-pass term; painted shadows not used as depth',
            'renderer_use': 'none (WoTD3D11Drv consumes base colour only)'})
        print(name, 'maps written')


def region_stats(img, st):
    m = md.region_masks(st)
    lum = ms.luminance(img)
    _, hi = md.frequency_split(lum, 0.5 * SIZE / 256)
    out = {}
    for k in ('core', 'edge', 'joint', 'strip'):
        w = m[k] > 0.5
        out[k] = {'mean_rgb': np.asarray(img, np.float32)[w].mean(0).round(2).tolist(),
                  'lum_mean': round(float(lum[w].mean()), 2),
                  'fine_detail_std': round(float(hi[w].std()), 2)}
    return out


def sheets(out, name, path):
    img = Image.open(path).convert('RGB')
    for n in (2, 4):
        repeat_sheet(img, n, 512 if n == 2 else 256).save(out / f'{name}-{n}x{n}.png')
    Image.fromarray(np.roll(np.asarray(img), (SIZE // 2, SIZE // 2), (0, 1))).resize((1024, 1024)).save(out / f'{name}-offset.png')
    img.crop((768, 768, 1280, 1280)).save(out / f'{name}-crop512.png')


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('action', choices=['structure', 'base', 'diffuse', 'build', 'maps'])
    ap.add_argument('--out', type=Path, required=True)
    ap.add_argument('--comfy', type=Path)
    ap.add_argument('--candidate', nargs='+', default=['C1', 'C2', 'C3'])
    a = ap.parse_args()
    o = safe_dir(a.out)
    if a.action == 'structure':
        structure(o)
    elif a.action == 'base':
        base(o, safe_dir(a.comfy))
    elif a.action == 'diffuse':
        for c in a.candidate:
            diffuse(o, safe_dir(a.comfy), c)
    elif a.action == 'maps':
        maps(o, a.candidate)
    else:
        build(o, a.candidate)
