"""Retexturing pipeline helpers: candidate generation stand-ins, P8 conversion and fidelity metrics.

Everything runs locally. Inputs/outputs derived from game textures stay under
<cache>\\private\\ (never in the repository, never sent to a service).

Metrics answer "does an improved texture keep its look after the game's 8-bit palettisation?":
- `delta_e`: CIE76 colour difference per pixel between the 24-bit candidate and its P8 version
  (mean, 95th percentile). < 2 is barely visible, > 5 is clearly visible.
- `identity`: how far a candidate drifts from the original's overall look (mean Lab colour shift
  and a luminance/chroma histogram distance), to catch "generic" replacements.
"""

from __future__ import annotations

import numpy as np


def _srgb_to_lab(rgb: np.ndarray) -> np.ndarray:
    c = rgb.astype(np.float64) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    L = 116 * f[..., 1] - 16
    a = 500 * (f[..., 0] - f[..., 1])
    b = 200 * (f[..., 1] - f[..., 2])
    return np.stack([L, a, b], axis=-1)


def delta_e(img_a, img_b) -> dict:
    a = _srgb_to_lab(np.asarray(img_a.convert("RGB")))
    b = _srgb_to_lab(np.asarray(img_b.convert("RGB").resize(img_a.size)))
    d = np.sqrt(((a - b) ** 2).sum(axis=-1))
    return {"mean": round(float(d.mean()), 2), "p95": round(float(np.percentile(d, 95)), 2),
            "max": round(float(d.max()), 2)}


def identity(original, candidate) -> dict:
    """Global look comparison: mean Lab shift, and L/chroma histogram L1 distance (0..2)."""
    o = _srgb_to_lab(np.asarray(original.convert("RGB"))).reshape(-1, 3)
    c = _srgb_to_lab(np.asarray(candidate.convert("RGB"))).reshape(-1, 3)
    shift = float(np.sqrt(((o.mean(0) - c.mean(0)) ** 2).sum()))

    def hist(x, rng):
        h, _ = np.histogram(x, bins=32, range=rng)
        return h / max(h.sum(), 1)

    lum = float(np.abs(hist(o[:, 0], (0, 100)) - hist(c[:, 0], (0, 100))).sum())
    chroma = float(np.abs(hist(np.hypot(o[:, 1], o[:, 2]), (0, 60)) - hist(np.hypot(c[:, 1], c[:, 2]), (0, 60))).sum())
    return {"mean_lab_shift": round(shift, 2), "lum_hist_l1": round(lum, 3), "chroma_hist_l1": round(chroma, 3),
            "contrast_ratio": round(float(c[:, 0].std() / max(o[:, 0].std(), 1e-6)), 3)}


def palettize(img, colors: int = 256, dither: bool = False):
    """8-bit version as the game stores it (one palette per texture)."""
    from PIL import Image

    q = img.convert("RGB").quantize(colors=colors, method=Image.Quantize.MEDIANCUT,
                                    dither=Image.Dither.FLOYDSTEINBERG if dither else Image.Dither.NONE)
    return q.convert("RGB"), len(set(q.getdata()))


def upscale_candidate(img, factor: int = 4, sharpen: bool = True):
    """Technical stand-in for an improved texture (no new detail is invented): Lanczos upscale
    plus a mild unsharp mask. Real candidates come from artists/AI tools in a later milestone."""
    from PIL import Image, ImageFilter

    big = img.convert("RGB").resize((img.width * factor, img.height * factor), Image.LANCZOS)
    if sharpen:
        big = big.filter(ImageFilter.UnsharpMask(radius=2, percent=60, threshold=2))
    return big
