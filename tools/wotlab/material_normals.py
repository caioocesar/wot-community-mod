"""Tangent-space normal-map utilities (Milestone 3.2).

Internal convention ("uv space"): a normal (x, y, z) with x along +u (image columns, to the
right) and y along +v (image rows, DOWN), z out of the surface. This is the DirectX file
convention; OpenGL files (Poly Haven ``nor_gl``, Blender) store y pointing UP, i.e. -v.
WoTD3D11Drv decodes both (descriptor ``NormalConvention``) and builds the per-facet tangent
frame as TU = dP/du, TV = dP/dv, so a file decoded to uv space is lit correctly on every
BSP orientation, including mirrored axes.
"""
from __future__ import annotations

import numpy as np
from PIL import Image, ImageDraw

CONVENTIONS = ('gl', 'dx')


def _check(convention):
    if convention not in CONVENTIONS:
        raise ValueError(f'convention must be one of {CONVENTIONS}')


def height_to_normal(height, strength=1.0, wrap=True):
    """uv-space unit normals of a height field (higher = towards the viewer).

    `strength` multiplies the slopes (height units per pixel). Periodic differences when
    `wrap`, so a tiling height map gives a tiling normal map."""
    h = np.asarray(height, dtype=np.float64)
    if wrap:
        dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
        dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    else:
        dy, dx = np.gradient(h)
    n = np.stack([-dx * strength, -dy * strength, np.ones_like(h)], -1)
    return (n / np.linalg.norm(n, axis=-1, keepdims=True)).astype(np.float32)


def to_file(n_uv, convention='gl'):
    """uv-space normals -> file-convention normals (still floats in [-1, 1])."""
    _check(convention)
    out = np.array(n_uv, dtype=np.float32, copy=True)
    if convention == 'gl':
        out[..., 1] *= -1
    return out


def from_file(n_file, convention='gl'):
    return to_file(n_file, convention)   # the y flip is its own inverse


def encode(n_file):
    """Float normals in [-1, 1] -> uint8 RGB."""
    return np.clip(np.round((np.asarray(n_file) * 0.5 + 0.5) * 255), 0, 255).astype(np.uint8)


def decode(rgb):
    """uint8 RGB(A) -> float normals in [-1, 1], renormalised."""
    n = np.asarray(rgb, dtype=np.float32)[..., :3] / 127.5 - 1.0
    return n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)


def rotate(n_uv, k):
    """Rotate a uv-space normal PATCH by k * 90 degrees counter-clockwise (as displayed, same
    as np.rot90) and rotate its vectors with it, so lighting stays consistent with the
    rotated relief: (x, y) -> (y, -x) per quarter turn (y points down)."""
    k %= 4
    out = np.rot90(np.asarray(n_uv), k).copy()
    for _ in range(k):
        x, y = out[..., 0].copy(), out[..., 1].copy()
        out[..., 0], out[..., 1] = y, -x
    return out


def flip_u(n_uv):
    """Mirror a uv-space patch left-right (x negates)."""
    out = np.asarray(n_uv)[:, ::-1].copy()
    out[..., 0] *= -1
    return out


def blend_rnm(base, detail):
    """Reoriented normal mapping: `detail` applied in the frame of `base` (both uv space)."""
    t = np.asarray(base, np.float32) + np.array([0, 0, 1], np.float32)
    u = np.asarray(detail, np.float32) * np.array([-1, -1, 1], np.float32)
    r = t * np.sum(t * u, -1, keepdims=True) / np.maximum(t[..., 2:3], 1e-6) - u
    return (r / np.maximum(np.linalg.norm(r, axis=-1, keepdims=True), 1e-6)).astype(np.float32)


def scale_strength(n_uv, factor):
    """Scale the tilt of unit normals (factor 0 = flat)."""
    n = np.array(n_uv, dtype=np.float32, copy=True)
    n[..., :2] *= factor
    return n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)


def dome_height(size=512, per_side=8, radius=0.38):
    """Diagnostic relief: a grid of hemispherical domes (our own synthetic content)."""
    c = (np.arange(size) + 0.5) / size * per_side
    f = c - np.floor(c) - 0.5
    d2 = f[None, :] ** 2 + f[:, None] ** 2
    return np.sqrt(np.clip(radius ** 2 - d2, 0, None)) / radius


def diagnostic_albedo(size=512, per_side=8):
    """Neutral grey with an arrow along +u and a dot towards +v in every cell, so texture
    orientation (and mirroring) is readable in a screenshot."""
    im = Image.new('RGB', (size, size), (150, 150, 150))
    dr = ImageDraw.Draw(im)
    cell = size / per_side
    for j in range(per_side):
        for i in range(per_side):
            x0, y0 = i * cell, j * cell
            cy = y0 + 0.12 * cell
            dr.line([(x0 + 0.15 * cell, cy), (x0 + 0.8 * cell, cy)], fill=(40, 40, 40), width=max(1, int(cell * 0.04)))
            dr.polygon([(x0 + 0.85 * cell, cy), (x0 + 0.72 * cell, cy - 0.06 * cell), (x0 + 0.72 * cell, cy + 0.06 * cell)], fill=(40, 40, 40))
            r = 0.05 * cell
            dr.ellipse([x0 + 0.1 * cell - r, y0 + 0.85 * cell - r, x0 + 0.1 * cell + r, y0 + 0.85 * cell + r], fill=(200, 60, 40))
    return im


def lambert(n_uv, light_uv):
    """CPU reference of the shader's diffuse term in uv space (light vector towards the light)."""
    l = np.asarray(light_uv, np.float32)
    l = l / np.linalg.norm(l)
    return np.clip(np.sum(np.asarray(n_uv) * l, -1), 0, None)
