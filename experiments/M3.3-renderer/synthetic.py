"""Synthetic, original technical fixtures for the M3.3 material stress test (not art).

Tileable 2048x2048 maps generated from noise and cell patterns: a few distinct bases are
written once to <cache>/scratch/m33/stress and baked to DDS
(BC5 normal maps, BC7 albedo); each stress material then copies one base under its own name,
so every material is a separate file and a separate GPU texture.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from wotlab import material_normals as mn
from wotlab import texcache

STRESS = (CACHE_DIR / 'scratch/m33/stress')


def _cells(size, count, seed):
    """Tileable Voronoi distance field (wrap-around), 0 at the cell centres."""
    rng = np.random.default_rng(seed)
    pts = rng.random((count, 2)) * size
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    best = np.full((size, size), 1e9, np.float32)
    second = np.full((size, size), 1e9, np.float32)
    for px, py in pts:
        dx = np.abs(x - px); dx = np.minimum(dx, size - dx)
        dy = np.abs(y - py); dy = np.minimum(dy, size - dy)
        d = np.sqrt(dx * dx + dy * dy)
        second = np.where(d < best, best, np.minimum(second, d))
        best = np.minimum(best, d)
    return best, second


def _noise(size, seed, octaves=5):
    rng = np.random.default_rng(seed)
    out = np.zeros((size, size), np.float32)
    amp = 1.0
    for o in range(octaves):
        n = 4 * 2 ** o
        g = rng.random((n, n)).astype(np.float32)
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((size, size), Image.Resampling.BICUBIC)
        out += amp * (np.asarray(img, np.float32) / 255.0 - 0.5)
        amp *= 0.5
    return out


def bases(count=4, size=2048):
    STRESS.mkdir(parents=True, exist_ok=True)
    made = []
    for k in range(count):
        n_png = STRESS / f'base{k}_n.png'
        a_png = STRESS / f'base{k}_a.png'
        if not n_png.exists() or not a_png.exists():
            small = size // 4
            best, second = _cells(small, 24 + 8 * k, seed=100 + k)
            edge = np.clip((second - best) / 6.0, 0, 1)                       # 0 at cell borders
            height = edge ** 0.5 + 0.15 * _noise(small, 200 + k)
            height = np.asarray(Image.fromarray(height.astype(np.float32)).resize((size, size), Image.Resampling.BICUBIC))
            height = height + 0.04 * _noise(size, 300 + k, 6)
            n = mn.height_to_normal(height * 6.0)
            Image.fromarray(mn.encode(mn.to_file(n, 'gl'))).save(n_png)
            tone = 0.42 + 0.08 * k + 0.25 * (height - height.mean())
            rgb = np.stack([tone * 0.95, tone * 0.97, tone * 1.02], -1)
            Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8)).save(a_png)
        made.append((n_png, a_png))
    return made


def bake():
    rep = []
    for n_png, a_png in bases():
        rep.append(texcache.bake(n_png, 'normal', 'bc5'))
        rep.append(texcache.bake(a_png, 'albedo', 'bc7'))
    (STRESS / 'bake.json').write_text(json.dumps(rep, indent=1), encoding='utf-8')
    return rep


if __name__ == '__main__':
    print(json.dumps(bake(), indent=1))
    sys.exit(0)
