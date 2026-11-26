"""PBR map derivation and checks for one material (Milestone 2, Track C3 prototype).

Local, deterministic, no AI model: from a base colour image it derives height, normal,
roughness, metallic and ambient occlusion maps, makes the set seamlessly tileable and measures
alignment/tiling. It is the baseline that AI tools (PBRify, PBRFusion4, see
docs/research/AI_MATERIAL_PIPELINE.md) must beat, and the validation half of the pipeline either
way. Map names follow the shared AssetPipeline convention (_BC sRGB, _N, _R, _M, _H, _AO linear).

`procedural_flagstones` makes an ORIGINAL technical test albedo (Voronoi flagstones); it is a
fixture for the pipeline, never game art. Game-derived inputs stay in the private cache and are
evaluated with metrics only (project rule: no game content to external AI services).
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np

LUMA = np.array([0.2126, 0.7152, 0.0722])


def _blur(a: np.ndarray, radius: int) -> np.ndarray:
    """Wrap-around box blur (separable, repeated 3x ~ Gaussian); keeps tiling intact."""
    out = a.astype(np.float64)
    if radius < 1:
        return out
    k = 2 * radius + 1
    for _ in range(3):
        for axis in (0, 1):
            acc = np.zeros_like(out)
            for s in range(-radius, radius + 1):
                acc += np.roll(out, s, axis=axis)
            out = acc / k
    return out


def to_linear(srgb: np.ndarray) -> np.ndarray:
    s = srgb / 255.0
    return np.where(s <= 0.04045, s / 12.92, ((s + 0.055) / 1.055) ** 2.4)


def procedural_flagstones(size: int = 1024, seed: int = 7, cells: int = 9) -> np.ndarray:
    """Original test albedo: irregular dark blue-grey flagstones with darker joints (uint8 RGB)."""
    rng = np.random.default_rng(seed)
    pts = rng.random((cells * cells, 2)) * size
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float64)
    d1 = np.full((size, size), np.inf)
    d2 = np.full((size, size), np.inf)
    owner = np.zeros((size, size), dtype=np.int32)
    for i, (px, py) in enumerate(pts):
        for ox in (-size, 0, size):          # wrap-around distances: tileable by construction
            for oy in (-size, 0, size):
                d = np.hypot(xx - px - ox, yy - py - oy)
                closer = d < d1
                d2 = np.where(closer, d1, np.minimum(d2, d))
                owner = np.where(closer, i, owner)
                d1 = np.where(closer, d, d1)
    edge = d2 - d1                            # distance to the cell border
    joint = np.clip(edge / 6.0, 0, 1)         # 0 in the joint, 1 on the stone
    tone = rng.random(cells * cells)[owner]   # per-stone tone
    grain = _blur(rng.random((size, size)), 2) - 0.5
    mottle = _blur(rng.random((size, size)), 24) - 0.5
    base = np.stack([0.30, 0.32, 0.36]) * (0.75 + 0.35 * tone)[..., None]
    base = base * (1 + 0.9 * grain[..., None] + 1.2 * mottle[..., None])
    base = base * (0.35 + 0.65 * joint[..., None])
    return (np.clip(base, 0, 1) * 255).astype(np.uint8)


def make_tileable(img: np.ndarray, band: float = 0.25) -> np.ndarray:
    """Remove seams by cross-fading with a half-period-offset copy near the borders."""
    h, w = img.shape[:2]
    f = img.astype(np.float64)
    shifted = np.roll(np.roll(f, h // 2, axis=0), w // 2, axis=1)
    ramp = lambda n: np.clip(np.minimum(np.arange(n), n - 1 - np.arange(n)) / (band * n), 0, 1)  # noqa: E731
    m = np.outer(ramp(h), ramp(w))
    if f.ndim == 3:
        m = m[..., None]
    return np.clip(f * m + shifted * (1 - m), 0, 255).astype(img.dtype)


def height_from_albedo(rgb: np.ndarray) -> np.ndarray:
    """Relative height 0..1: dark joints/cracks low, stone faces high, fine grain as detail."""
    lum = (to_linear(rgb.astype(np.float64)) @ LUMA)
    broad = _blur(lum, 6)
    detail = lum - _blur(lum, 2)
    h = 0.8 * broad + 0.2 * (detail + broad.mean())
    h -= h.min()
    return h / max(h.max(), 1e-9)


def normal_from_height(h: np.ndarray, strength: float = 6.0, convention: str = "dx") -> np.ndarray:
    """Tangent-space normal map (uint8 RGB). 'dx' = DirectX (green down), 'gl' = OpenGL."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    n = np.stack([-dx, dy if convention == "dx" else -dy, np.ones_like(h)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return ((n * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)


def roughness_from(rgb: np.ndarray, h: np.ndarray) -> np.ndarray:
    """Stone is rough; worn high spots a little smoother, joints/cavities rougher (uint8)."""
    cav = np.clip(_blur(h, 4) - h, 0, None)
    lum = to_linear(rgb.astype(np.float64)) @ LUMA
    r = 0.78 - 0.18 * (h - h.mean()) + 1.5 * cav + 0.1 * (lum.mean() - lum)
    return (np.clip(r, 0.35, 1.0) * 255).astype(np.uint8)


def ao_from_height(h: np.ndarray) -> np.ndarray:
    cav = np.clip(_blur(h, 8) - h, 0, None)
    return (np.clip(1.0 - 2.5 * cav, 0, 1) * 255).astype(np.uint8)


def seam_score(img: np.ndarray) -> float:
    """Wrap-edge discontinuity relative to the image's own neighbour differences (1.0 = seamless)."""
    f = img.astype(np.float64)
    inner = np.abs(np.diff(f, axis=1)).mean() + np.abs(np.diff(f, axis=0)).mean()
    edges = np.abs(f[:, 0] - f[:, -1]).mean() + np.abs(f[0, :] - f[-1, :]).mean()
    return float(edges / max(inner, 1e-9))


def alignment_score(rgb: np.ndarray, h: np.ndarray) -> float:
    """Correlation between albedo luminance edges and height edges (1.0 = identical structure)."""
    lum = rgb.astype(np.float64) @ LUMA
    def grad(a):
        return np.hypot(np.roll(a, -1, 1) - np.roll(a, 1, 1), np.roll(a, -1, 0) - np.roll(a, 1, 0)).ravel()
    return float(np.corrcoef(grad(_blur(lum, 1)), grad(_blur(h, 1)))[0, 1])


def derive_set(rgb: np.ndarray, tileable: bool = True) -> dict[str, np.ndarray]:
    base = make_tileable(rgb) if tileable else rgb
    h = height_from_albedo(base)
    return {
        "BC": base,
        "H": (h * 65535).astype(np.uint16),
        "N": normal_from_height(h, convention="dx"),
        "R": roughness_from(base, h),
        "M": np.zeros(h.shape, dtype=np.uint8),   # dielectric stone: metallic 0
        "AO": ao_from_height(h),
    }


def write_set(maps: dict[str, np.ndarray], out: Path, name: str) -> dict:
    from PIL import Image

    out.mkdir(parents=True, exist_ok=True)
    files = {}
    for key, arr in maps.items():
        p = out / f"{name}_{key}.png"
        if arr.dtype == np.uint16:
            Image.fromarray(arr.astype(np.uint16)).save(p)   # 16-bit height
        else:
            Image.fromarray(arr).save(p)
        files[key] = p.name
    h = maps["H"].astype(np.float64) / 65535
    report = {
        "name": name,
        "size": list(maps["BC"].shape[:2]),
        "files": files,
        "seam_score_bc": round(seam_score(maps["BC"]), 3),
        "seam_score_n": round(seam_score(maps["N"]), 3),
        "alignment_bc_height": round(alignment_score(maps["BC"], h), 3),
        "normal_convention": "DirectX (green down)",
        "colour_spaces": {"BC": "sRGB", "N": "linear", "R": "linear", "M": "linear", "H": "linear 16-bit", "AO": "linear"},
    }
    (out / f"{name}_report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    return report
