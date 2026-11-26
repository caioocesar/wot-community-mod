"""Quick single-pass variant study on one 1024 crop (stone field) before full 2048 runs.

Each variant = a base preparation + denoise + prompt, one local FLUX.2 klein img2img pass
(no offsets; crops are not tiling textures). Outputs private crops for engine panel review.
Run with PYTHONPATH=tools, ComfyUI on loopback:8189.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import pipeline as pl
from wotlab import material_detail as md
from wotlab import material_structure as ms

CROP = (512, 1024, 1024, 2048)   # y0, y1, x0, x1 at 2048 (stone field, right of the strip)
CRISP = ('Crisp high-resolution photo texture of rough weathered granite paving stones, sharp gritty '
         'granular mineral grain with light and dark crystals, fine pits and hairline cracks, worn chipped '
         'stone edges, sandy pale mortar between the stones. Flat even light, matte, no shadows, no moss.')


def bases(out):
    st = pl.load_structure(out)
    base = pl.load_rgb(out / 'base.png')
    src = pl.load_rgb(out / 'source.png')
    rng = np.random.default_rng(pl.SEED)
    texel = pl.SIZE / 256
    near = np.asarray(Image.fromarray(src.astype(np.uint8)).resize((pl.SIZE, pl.SIZE), Image.Resampling.NEAREST), np.float32)
    soft_pixel = md.periodic_blur(near, 0.45 * texel)                 # crisp source texels, no blocks
    lum_noise = md.band_noise(rng, pl.SIZE, 6.0, 1.2)[..., None]      # 1-6 px grit
    out_bases = {
        'esrgan': base,
        'esrgan-grit': base * (1 + 0.10 * lum_noise),
        'softpixel': soft_pixel,
        'softpixel-grit': soft_pixel * (1 + 0.08 * lum_noise),
        'mix': 0.5 * base + 0.5 * soft_pixel,
    }
    return st, out_bases


def run(out, comfy, specs):
    st, bs = bases(out)
    y0, y1, x0, x1 = CROP
    for name, base_name, denoise, prompt in specs:
        crop = np.clip(bs[base_name][y0:y1, x0:x1], 0, 255)
        pl.save_rgb(crop, comfy / 'in' / f'm31v-{name}.png')
        g = {
            'load': {'class_type': 'LoadImage', 'inputs': {'image': f'm31v-{name}.png'}},
            'unet': {'class_type': 'UNETLoader', 'inputs': {'unet_name': 'flux-2-klein-4b.safetensors', 'weight_dtype': 'default'}},
            'clip': {'class_type': 'CLIPLoader', 'inputs': {'clip_name': 'qwen_3_4b.safetensors', 'type': 'flux2', 'device': 'default'}},
            'vae': {'class_type': 'VAELoader', 'inputs': {'vae_name': 'flux2-vae.safetensors'}},
            'small': {'class_type': 'ImageScale', 'inputs': {'image': ['load', 0], 'upscale_method': 'lanczos', 'width': 512, 'height': 512, 'crop': 'disabled'}},
            'ref': {'class_type': 'VAEEncode', 'inputs': {'pixels': ['small', 0], 'vae': ['vae', 0]}},
            'init': {'class_type': 'VAEEncode', 'inputs': {'pixels': ['load', 0], 'vae': ['vae', 0]}},
            'text': {'class_type': 'CLIPTextEncode', 'inputs': {'clip': ['clip', 0], 'text': prompt}},
            'zero': {'class_type': 'ConditioningZeroOut', 'inputs': {'conditioning': ['text', 0]}},
            'pos': {'class_type': 'ReferenceLatent', 'inputs': {'conditioning': ['text', 0], 'latent': ['ref', 0]}},
            'neg': {'class_type': 'ReferenceLatent', 'inputs': {'conditioning': ['zero', 0], 'latent': ['ref', 0]}},
            'sampler': {'class_type': 'KSampler', 'inputs': {'model': ['unet', 0], 'positive': ['pos', 0], 'negative': ['neg', 0],
                        'latent_image': ['init', 0], 'seed': pl.SEED, 'steps': 12, 'cfg': 1.0, 'sampler_name': 'euler',
                        'scheduler': 'simple', 'denoise': denoise}},
            'decode': {'class_type': 'VAEDecode', 'inputs': {'samples': ['sampler', 0], 'vae': ['vae', 0]}},
            'save': {'class_type': 'SaveImage', 'inputs': {'filename_prefix': f'm31v-{name}', 'images': ['decode', 0]}}}
        img, secs = pl.run_graph(g, out / 'variants', f'v-{name}', comfy)
        pl.save_rgb(img, out / 'variants' / f'{name}.png')
        pl.save_rgb(crop, out / 'variants' / f'{name}-input.png')
        print(name, secs, 's', flush=True)


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--out', type=Path, required=True)
    ap.add_argument('--comfy', type=Path, required=True)
    a = ap.parse_args()
    o = pl.safe_dir(a.out)
    pl.safe_dir(o / 'variants')
    run(o, pl.safe_dir(a.comfy), [
        ('v1-esrgan-055', 'esrgan', 0.55, pl.PROMPTS['C2']),
        ('v2-esrgangrit-050', 'esrgan-grit', 0.50, CRISP),
        ('v3-softpixel-060', 'softpixel', 0.60, CRISP),
        ('v4-softpixelgrit-055', 'softpixel-grit', 0.55, CRISP),
        ('v5-mix-065', 'mix', 0.65, CRISP),
        ('v6-softpixel-075', 'softpixel', 0.75, CRISP),
    ])
