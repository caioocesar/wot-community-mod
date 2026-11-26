"""One Power visual identity: colour specification and original VFX textures (Milestone 3.3, C).

Source identity is a WHITE POINT, not a hue:
  * saidin  - warm white, black body ~4750 K (white core, a subtle golden undertone in the falloff)
  * saidar  - neutral white, black body ~6300 K (white core, no blue tint)
Element colours (Air, Water, Earth, Fire, Spirit) are secondary layers, desaturated and dim, so
the woven element never replaces the source identity (docs/research/ONE_POWER_VISUAL_IDENTITY.md).

Colour temperature -> sRGB uses the CIE 1931 2-degree colour matching functions (multi-lobe
Gaussian fit, Wyman, Sloan & Shirley 2013), Planck's law, the XYZ -> linear sRGB matrix, then
normalises the largest channel to 1 and applies the sRGB transfer curve.

The textures are generated here (original work; no game data): additive sprites on black, sized
for UE1 imports (24-bit BMP; the engine quantises them to 256 colours, gradients survive).
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np

SAIDIN_K = 4750.0
SAIDAR_K = 6300.0


def _cmf(lam):
    """CIE 1931 x, y, z bar (Wyman et al. 2013 piecewise Gaussian fit), lam in nm."""
    def g(x, mu, s1, s2):
        s = np.where(x < mu, s1, s2)
        return np.exp(-0.5 * ((x - mu) / s) ** 2)
    x = 1.056 * g(lam, 599.8, 37.9, 31.0) + 0.362 * g(lam, 442.0, 16.0, 26.7) - 0.065 * g(lam, 501.1, 20.4, 26.2)
    y = 0.821 * g(lam, 568.8, 46.9, 40.5) + 0.286 * g(lam, 530.9, 16.3, 31.1)
    z = 1.217 * g(lam, 437.0, 11.8, 36.0) + 0.681 * g(lam, 459.0, 26.0, 13.8)
    return x, y, z


def blackbody_xyz(kelvin: float) -> np.ndarray:
    lam = np.arange(380.0, 781.0, 1.0)
    m = lam * 1e-9
    h, c, k = 6.62607015e-34, 2.99792458e8, 1.380649e-23
    spd = (2 * h * c * c) / (m ** 5 * (np.exp(h * c / (m * k * kelvin)) - 1.0))
    x, y, z = _cmf(lam)
    xyz = np.array([(spd * x).sum(), (spd * y).sum(), (spd * z).sum()])
    return xyz / xyz[1]


def chromaticity(kelvin: float) -> tuple[float, float]:
    X, Y, Z = blackbody_xyz(kelvin)
    return X / (X + Y + Z), Y / (X + Y + Z)


_XYZ_TO_SRGB = np.array([[3.2406, -1.5372, -0.4986], [-0.9689, 1.8758, 0.0415], [0.0557, -0.2040, 1.0570]])


def srgb_encode(v):
    v = np.clip(v, 0, 1)
    return np.where(v <= 0.0031308, 12.92 * v, 1.055 * np.power(v, 1 / 2.4) - 0.055)


def white_point_rgb(kelvin: float) -> tuple[float, float, float]:
    """Black-body colour as linear sRGB, brightest channel = 1."""
    lin = _XYZ_TO_SRGB @ blackbody_xyz(kelvin)
    lin = np.clip(lin, 0, None)
    lin = lin / lin.max()
    return tuple(float(v) for v in lin)


def white_point_srgb8(kelvin: float) -> tuple[int, int, int]:
    return tuple(int(round(float(v) * 255)) for v in srgb_encode(np.array(white_point_rgb(kelvin))))


# Secondary element layers (dim, mostly desaturated). Air is deliberately near-colourless.
ELEMENTS = {
    'air': (0.86, 0.89, 0.92),     # pale grey with the faintest cool cast
    'water': (0.62, 0.80, 0.86),   # soft sea-green/blue, used dim
    'earth': (0.78, 0.66, 0.50),   # dust/amber
    'fire': (1.00, 0.55, 0.22),    # ember orange
    'spirit': (0.80, 0.76, 0.92),  # pale violet-silver
}


def ue_light(kelvin: float) -> tuple[int, int]:
    """(LightHue, LightSaturation) for an UE1 dynamic light of this white point (255 = white)."""
    r, g, b = white_point_rgb(kelvin)
    mx, mn = max(r, g, b), min(r, g, b)
    sat = 0.0 if mx == 0 else (mx - mn) / mx
    if mx == mn:
        hue = 0.0
    elif mx == r:
        hue = ((g - b) / (mx - mn)) % 6
    elif mx == g:
        hue = (b - r) / (mx - mn) + 2
    else:
        hue = (r - g) / (mx - mn) + 4
    return int(round(hue / 6 * 255)) % 256, int(round(255 * (1 - sat)))


# -- textures -------------------------------------------------------------------------------------

def _radial(size):
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2.0
    return np.hypot(x - c, y - c) / c


def glow(size: int, kelvin: float, core=0.18, halo=0.55, peak=1.0) -> np.ndarray:
    """Soft glow: a white core blending into the white point's colour in the falloff."""
    r = _radial(size)
    inten = peak * (np.exp(-(r / core) ** 2) * 0.75 + np.exp(-(r / halo) ** 2) * 0.35)
    inten *= np.clip(1.0 - r, 0, 1) ** 0.5
    tint = np.array(white_point_rgb(kelvin))
    white_mix = np.clip(np.exp(-(r / (core * 1.6)) ** 2), 0, 1)[..., None]
    col = white_mix * 1.0 + (1 - white_mix) * tint
    return _to8(col * inten[..., None])


def halo(width: int, height: int, kelvin: float, peak=0.55) -> np.ndarray:
    """Body halo: a soft vertical ellipse, white-ish inside, the white point's tint at the rim."""
    y, x = np.mgrid[0:height, 0:width].astype(np.float64)
    u = (x - (width - 1) / 2) / ((width - 1) / 2)
    v = (y - (height - 1) / 2) / ((height - 1) / 2)
    r = np.sqrt(u * u + v * v)
    inten = peak * np.exp(-(r / 0.55) ** 2) * np.clip(1 - r, 0, 1) ** 0.7
    tint = np.array(white_point_rgb(kelvin))
    white_mix = np.exp(-(r / 0.3) ** 2)[..., None]
    return _to8((white_mix + (1 - white_mix) * tint) * inten[..., None])


def mote(size: int, rgb, sharp=0.25, soft=0.6, peak=0.9) -> np.ndarray:
    r = _radial(size)
    inten = peak * (0.65 * np.exp(-(r / sharp) ** 2) + 0.35 * np.exp(-(r / soft) ** 2)) * np.clip(1 - r, 0, 1)
    return _to8(np.array(rgb)[None, None] * inten[..., None])


def filament(size: int, kelvin: float, seed: int, peak=1.0) -> np.ndarray:
    """A short, jagged arc of energy (one frame of the saidin crackle)."""
    rng = np.random.default_rng(seed)
    pts = [np.array([size * 0.5, size * 0.5])]
    ang = rng.uniform(0, 2 * math.pi)
    for _ in range(rng.integers(5, 9)):
        ang += rng.normal(0, 0.9)
        step = rng.uniform(size * 0.04, size * 0.085)
        pts.append(np.clip(pts[-1] + step * np.array([math.cos(ang), math.sin(ang)]), 2, size - 3))
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    core = np.zeros((size, size))
    glowd = np.zeros((size, size))
    for a, b in zip(pts[:-1], pts[1:]):
        ab = b - a
        t = np.clip(((x - a[0]) * ab[0] + (y - a[1]) * ab[1]) / max(ab @ ab, 1e-9), 0, 1)
        d = np.hypot(x - (a[0] + t * ab[0]), y - (a[1] + t * ab[1]))
        core = np.maximum(core, np.exp(-(d / 0.9) ** 2))
        glowd = np.maximum(glowd, np.exp(-(d / 3.4) ** 2))
    fall = np.clip(1 - _radial(size), 0, 1) ** 0.3
    tint = np.array(white_point_rgb(kelvin))
    # white-hot filament, the white point's (golden for saidin) tint only in its glow
    col = (core[..., None] * 0.95 + glowd[..., None] * 0.38 * tint) * fall[..., None] * peak
    return _to8(col)


def streak(size: int, rgb, seed: int, peak=0.5) -> np.ndarray:
    """A faint curved air streak (rotation-free sprite: the curve is symmetric about the centre)."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64) / (size - 1) * 2 - 1
    bend = rng.uniform(0.25, 0.45)
    d = np.abs(y - bend * (x ** 2 - 0.3))
    along = np.clip(1 - np.abs(x), 0, 1) ** 1.5
    inten = np.exp(-(d / 0.07) ** 2) * along * peak
    return _to8(np.array(rgb)[None, None] * inten[..., None])


def dust(size: int, seed: int, peak=0.55) -> np.ndarray:
    """Earth (Shockwave): a soft, lumpy dust puff in the dim amber of the element layer."""
    rng = np.random.default_rng(seed)
    r = _radial(size)
    lumps = np.zeros((size, size))
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    for _ in range(7):
        cx, cy = rng.uniform(0.3, 0.7, 2) * size
        s = rng.uniform(0.12, 0.25) * size
        lumps += np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (2 * s * s))
    inten = peak * np.clip(lumps / lumps.max(), 0, 1) * np.clip(1 - r, 0, 1) ** 1.2
    return _to8(np.array(ELEMENTS['earth'])[None, None] * inten[..., None])


def debris_modulated(size: int, seed: int) -> np.ndarray:
    """A dark stone fragment for STY_Modulated sprites: 128 grey (= no change) around a dark,
    irregular chip (the sprite darkens what lies behind it - debris reads in any light)."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    ang = np.arctan2(y - c, x - c)
    rad = np.hypot(x - c, y - c) / c
    k = rng.integers(5, 8)
    edge = 0.45 + 0.12 * np.sin(ang * k + rng.uniform(0, 6)) + 0.06 * np.sin(ang * (k + 3) + rng.uniform(0, 6))
    inside = np.clip((edge - rad) / 0.05, 0, 1)
    shade = 0.12 + 0.08 * (x - c) / c                      # a lit side
    rgb = np.stack([shade * 1.04, shade, shade * 0.94], -1)  # a faint warm stone cast inside only
    out = 0.5 * (1 - inside[..., None]) + rgb * inside[..., None]
    return (np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)


def water_mote(size: int, peak=0.8) -> np.ndarray:
    """Water (Bind): a soft elongated drop of pale sea-green with a whiter core."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    u, v = (x - c) / (size * 0.42), (y - c) / (size * 0.2)
    r = np.sqrt(u * u + v * v)
    inten = peak * np.exp(-(r / 0.55) ** 2) * np.clip(1 - r, 0, 1)
    core = np.exp(-(r / 0.25) ** 2)[..., None]
    tint = np.array(ELEMENTS['water'])
    return _to8((core + (1 - core) * tint) * inten[..., None])


def spark(size: int, kelvin: float, peak=1.0) -> np.ndarray:
    """A small four-rayed spark: white core, the white point's tint in the rays."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    dx, dy = np.abs(x - c) / c, np.abs(y - c) / c
    rays = np.exp(-(dy / 0.05) ** 2) * np.clip(1 - dx, 0, 1) ** 2 + np.exp(-(dx / 0.05) ** 2) * np.clip(1 - dy, 0, 1) ** 2
    core = np.exp(-((dx ** 2 + dy ** 2) / 0.02))
    tint = np.array(white_point_rgb(kelvin))
    col = core[..., None] * 1.0 + rays[..., None] * 0.6 * tint
    return _to8(col * peak)


def ring(size: int, rgb=(1.0, 1.0, 1.0), width=0.05, peak=0.9) -> np.ndarray:
    """A thin luminous ring (flash rings of activations and impacts)."""
    r = _radial(size)
    inten = peak * (np.exp(-((r - 0.82) / width) ** 2) + 0.25 * np.exp(-((r - 0.82) / (width * 4)) ** 2))
    inten *= np.clip((1.0 - r) / 0.08, 0, 1)          # exactly black at the sprite border
    return _to8(np.array(rgb)[None, None] * inten[..., None])


# Fire is the one element that must read as fire, so its colours are given in LINEAR light (the
# ELEMENTS table is sRGB-like and turns pale tan after encoding): deep orange body, yellow-white root.
FIRE_BODY_LIN = (1.0, 0.17, 0.018)
FIRE_CORE_LIN = (1.0, 0.80, 0.42)


def _smooth_noise(size: int, cells: int, rng) -> np.ndarray:
    """Bilinear value noise in 0..1 (cells x cells random lattice, smoothstep-interpolated)."""
    g = rng.uniform(0, 1, (cells + 1, cells + 1))
    t = np.linspace(0, cells, size, endpoint=False)
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a = g[i][:, i] * (1 - f)[None, :] + g[i][:, i + 1] * f[None, :]
    b2 = g[i + 1][:, i] * (1 - f)[None, :] + g[i + 1][:, i + 1] * f[None, :]
    return a * (1 - f)[:, None] + b2 * f[:, None]


def flame(size: int, seed: int, peak=1.0) -> np.ndarray:
    """Fire (Fire Stream, M4.1): a licking tongue of flame - narrow yellow-white root, deep orange
    body, the top torn into wisps by noise. Additive sprite, black border."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    u = (x - (size - 1) / 2) / (size / 2)            # -1..1 across
    v = 1.0 - y / (size - 1)                           # 0 bottom .. 1 top
    n = 0.6 * _smooth_noise(size, 4, rng) + 0.4 * _smooth_noise(size, 9, rng)
    sway = (n[:, size // 2][:, None] - 0.5) * 0.5 * v
    width = 0.50 * np.clip(1 - v, 0, 1) ** 0.6 * (0.6 + 0.4 * np.sin(np.clip(v, 0, 1) * math.pi * 0.9 + 0.3))
    d = np.abs(u - sway) / np.maximum(width, 1e-3)
    body = np.clip(1 - d, 0, 1) ** 1.2 * np.clip(v / 0.08, 0, 1) * np.clip((0.98 - v) / 0.1, 0, 1)
    body *= np.clip(1.25 - (1 - n) * v * 1.6, 0, 1)    # wisps: the noise eats the upper flame
    core = np.clip(1 - d * 1.7, 0, 1) * np.clip(1 - v / 0.55, 0, 1)
    col = core[..., None] * np.array(FIRE_CORE_LIN) + (1 - core[..., None]) * np.array(FIRE_BODY_LIN)
    edge = np.clip(np.minimum.reduce([x, y, size - 1 - x, size - 1 - y]) / 3.0, 0, 1)   # black border
    return _to8(col * (np.clip(body + 0.5 * core * np.clip(v / 0.05, 0, 1), 0, 1) * peak * edge)[..., None])


def ember(size: int, peak=0.9) -> np.ndarray:
    """A small glowing ember (sparks thrown off the Fire Stream)."""
    r = _radial(size)
    inten = peak * (0.7 * np.exp(-(r / 0.12) ** 2) + 0.3 * np.exp(-(r / 0.4) ** 2)) * np.clip(1 - r, 0, 1)
    core = np.exp(-(r / 0.1) ** 2)[..., None]
    return _to8((core * np.array(FIRE_CORE_LIN) + (1 - core) * np.array(FIRE_BODY_LIN)) * inten[..., None])


def smoke_modulated(size: int, seed: int) -> np.ndarray:
    """Dark scorch smoke for STY_Modulated sprites (128 grey = no change)."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    r = _radial(size)
    lumps = np.zeros((size, size))
    for _ in range(6):
        cx, cy = rng.uniform(0.3, 0.7, 2) * size
        s = rng.uniform(0.14, 0.26) * size
        lumps += np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (2 * s * s))
    dark = 0.55 * np.clip(lumps / lumps.max(), 0, 1) * np.clip(1 - r, 0, 1) ** 1.3
    out = 0.5 * (1 - dark)
    return (np.clip(np.stack([out, out, out], -1), 0, 1) * 255 + 0.5).astype(np.uint8)


def spirit_mote(size: int, peak=0.85) -> np.ndarray:
    """Spirit (Spirit Ward, M4.1): a soft star of pale silver light with a faint violet-silver rim."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    dx, dy = (x - c) / c, (y - c) / c
    r = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx)
    star = np.exp(-(r / (0.18 + 0.12 * np.cos(ang * 6) ** 8)) ** 2)
    halo = 0.35 * np.exp(-(r / 0.55) ** 2) * np.clip(1 - r, 0, 1)
    core = np.exp(-(r / 0.1) ** 2)[..., None]
    tint = np.array(ELEMENTS['spirit'])
    return _to8((core + (1 - core) * tint) * ((star + halo) * peak)[..., None])


def glyph(size: int, seed: int, peak=0.85) -> np.ndarray:
    """A woven knot (Spirit Ward perimeter, M4.1): two or three smooth interlaced loops of pale
    silver thread, the Spirit tint only in their glow. Abstract shapes, not lettering."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    core = np.zeros((size, size))
    for _ in range(int(rng.integers(2, 4))):
        a0, turn = rng.uniform(0, 2 * math.pi), rng.uniform(2.6, 4.2)
        rx, ry = size * rng.uniform(0.22, 0.32), size * rng.uniform(0.14, 0.3)
        wob = rng.uniform(0.15, 0.35)
        pts = [(c + rx * math.cos(a0 + t * turn) * (1 + wob * math.sin(3 * t * turn)),
                c + ry * math.sin(a0 + t * turn) * (1 + wob * math.cos(2 * t * turn))) for t in np.linspace(0, 1, 60)]
        for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
            abx, aby = bx - ax, by - ay
            t = np.clip(((x - ax) * abx + (y - ay) * aby) / max(abx * abx + aby * aby, 1e-9), 0, 1)
            d = np.hypot(x - (ax + t * abx), y - (ay + t * aby))
            core = np.maximum(core, np.exp(-(d / 1.1) ** 2))
    r = _radial(size)
    fade = np.clip((1 - r) / 0.15, 0, 1)
    halo = np.clip(blur_np(core, 2.5) * 1.6, 0, 1)
    tint = np.array(ELEMENTS['spirit'])
    col = core[..., None] * 1.0 + np.clip(halo - core, 0, 1)[..., None] * 0.45 * tint
    return _to8(col * (peak * fade)[..., None])


def _polyline_dist(x, y, pts):
    d = np.full(x.shape, 1e9)
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        abx, aby = bx - ax, by - ay
        t = np.clip(((x - ax) * abx + (y - ay) * aby) / max(abx * abx + aby * aby, 1e-9), 0, 1)
        d = np.minimum(d, np.hypot(x - (ax + t * abx), y - (ay + t * aby)))
    return d


def _splat_path(x, y, pts, bright, width):
    """Max of Gaussian splats along a dense point path (smooth lines with per-point brightness)."""
    out = np.zeros(x.shape)
    for (px, py), b in zip(pts, bright):
        if b <= 0:
            continue
        x0, x1 = int(max(px - 4 * width, 0)), int(min(px + 4 * width + 1, x.shape[1]))
        y0, y1 = int(max(py - 4 * width, 0)), int(min(py + 4 * width + 1, x.shape[0]))
        if x0 >= x1 or y0 >= y1:
            continue
        d2 = (x[y0:y1, x0:x1] - px) ** 2 + (y[y0:y1, x0:x1] - py) ** 2
        out[y0:y1, x0:x1] = np.maximum(out[y0:y1, x0:x1], b * np.exp(-d2 / (width * width)))
    return out


def orb_core(size: int, kelvin: float, seed: int, turbulent: bool, peak=1.0) -> np.ndarray:
    """Light Orb (M4.2): a white-hot heart inside a sphere of woven threads - great circles at many
    tilts, the near side brighter than the far side. Saidar: evenly spread, smooth, unbroken
    threads (a calm, ordered weave). Saidin: jittered radii, wavering and broken threads (a
    restless weave). The white point's tint shows only in the glow and the halo."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    r = _radial(size)
    heart = np.exp(-(r / 0.12) ** 2) + 0.35 * np.exp(-(r / 0.22) ** 2)
    halo = 0.38 * np.exp(-(r / 0.5) ** 2) * np.clip(1 - r, 0, 1) ** 0.6
    n = 9 if turbulent else 8
    golden = math.pi * (3 - math.sqrt(5))
    threads = np.zeros((size, size))
    for k in range(n):
        if turbulent:
            axis = rng.normal(size=3)
        else:   # Fibonacci-spread axes: evenly woven
            zz = 1 - (k + 0.5) / n
            rr = math.sqrt(1 - zz * zz)
            axis = np.array([rr * math.cos(golden * k), rr * math.sin(golden * k), zz])
        axis /= np.linalg.norm(axis)
        u = np.cross(axis, [0.0, 0.0, 1.0] if abs(axis[2]) < 0.9 else [1.0, 0.0, 0.0])
        u /= np.linalg.norm(u)
        v = np.cross(axis, u)
        rad = size * (0.30 + (rng.uniform(-0.05, 0.04) if turbulent else 0.0))
        ts = np.linspace(0, 2 * math.pi, 260, endpoint=False)
        wob = 1 + (0.06 * np.sin(ts * rng.integers(5, 9) + rng.uniform(0, 6)) + rng.normal(0, 0.006, ts.shape) if turbulent else 0)
        P = (np.outer(np.cos(ts), u) + np.outer(np.sin(ts), v)) * (rad * np.asarray(wob))[:, None] if turbulent else             (np.outer(np.cos(ts), u) + np.outer(np.sin(ts), v)) * rad
        depth = P[:, 2] / rad                      # +1 towards the viewer
        bright = 0.35 + 0.65 * np.clip((depth + 1) / 2, 0, 1) ** 1.3
        if turbulent:                              # broken: one or two gaps per thread
            for _ in range(int(rng.integers(1, 3))):
                g = rng.uniform(0, 2 * math.pi)
                bright = np.where(np.abs(((ts - g + math.pi) % (2 * math.pi)) - math.pi) < rng.uniform(0.35, 0.8), 0, bright)
        pts = list(zip(c + P[:, 0], c - P[:, 1]))
        threads = np.maximum(threads, _splat_path(x, y, pts, bright, 0.85 if turbulent else 0.95))
    glow_t = np.clip(blur_np(threads, 2.4) * 1.4, 0, 1)
    tint = np.array(white_point_rgb(kelvin))
    col = (heart[..., None] * 1.0 + threads[..., None] * 0.8
           + np.clip(glow_t - threads, 0, 1)[..., None] * 0.32 * tint + halo[..., None] * tint)
    return _to8(col * peak * np.clip(1 - r, 0, 1)[..., None] ** 0.35)


def globe(size: int, k_body: float, k_halo: float, radius=0.5, peak=1.0) -> np.ndarray:
    """Light Orb (M4.6): a simple floating globe of light - no threads, no rays. A glowing sphere is
    brightest through its middle (longest path through the light: sqrt(1 - x^2)), keeps a clean round
    limb (anti-aliased, so the silhouette reads at any distance) and a short soft halo that blooms only
    a little past the limb. White at the heart; the white point's tint grows towards the limb and in the
    halo (saidin warm with a restrained golden undertone, saidar neutral)."""
    r = _radial(size)
    x = r / radius
    inside = np.clip(1.0 - x * x, 0.0, 1.0)
    aa = 1.5 / (size * radius)                     # one and a half pixels of soft edge
    limb = np.clip((1.0 - x) / aa, 0.0, 1.0)
    body = (0.30 + 0.62 * np.sqrt(inside)) * limb
    heart = 0.20 * np.exp(-(r / (radius * 0.30)) ** 2)
    out = np.clip(r - radius, 0.0, None)
    halo = 0.30 * np.exp(-out / (radius * 0.26)) * (1.0 - limb) * np.clip(1.0 - r, 0.0, 1.0) ** 0.6
    tb = np.array(white_point_rgb(k_body))
    th = np.array(white_point_rgb(k_halo))
    mix = np.clip(x, 0, 1)[..., None] ** 2 * 0.65
    col = (body + heart)[..., None] * ((1 - mix) * 1.0 + mix * tb) + halo[..., None] * th
    return _to8(col * peak)


def smooth_thread(size: int, kelvin: float, seed: int, peak=0.9) -> np.ndarray:
    """Saidar thread (M4.2): a smooth, tapered arc of light (the calm counterpart of saidin's
    jagged filament); white core, the white point's tint only in the glow."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    rad = size * rng.uniform(0.28, 0.40)
    span = rng.uniform(1.2, 1.9)
    a0 = rng.uniform(0, 2 * math.pi)
    ts = np.linspace(-span / 2, span / 2, 120)
    px = rad * np.cos(a0 + ts)
    py = rad * np.sin(a0 + ts)
    px += c - rad * math.cos(a0)
    py += c - rad * math.sin(a0)
    taper = np.sin(np.linspace(0, math.pi, len(ts))) ** 0.9
    core = _splat_path(x, y, list(zip(px, py)), taper, 0.9)
    gl = _splat_path(x, y, list(zip(px, py)), taper, 3.4)
    tint = np.array(white_point_rgb(kelvin))
    r = _radial(size)
    return _to8((core[..., None] * 0.95 + gl[..., None] * 0.38 * tint) * peak * np.clip((1 - r) / 0.12, 0, 1)[..., None])


def mist_wisp(size: int, seed: int, peak=0.42) -> np.ndarray:
    """Night mist (M4.3 ambience): a soft, torn, horizontally stretched wisp of moonlit grey for
    additive sprites drifting low over the streets. Fractal noise inside an elliptical falloff."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    c = (size - 1) / 2
    u, v = (x - c) / c, (y - c) / c
    r = np.sqrt((u / 1.0) ** 2 + (v / 0.55) ** 2)
    noise = np.zeros((size, size))
    amp, tot = 1.0, 0.0
    for octave in range(4):
        cells = 3 * 2 ** octave
        lat = rng.random((cells + 1, cells + 1))
        gx, gy = x / (size - 1) * cells, y / (size - 1) * cells
        ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
        fx, fy = gx - ix, gy - iy
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        ix1, iy1 = np.minimum(ix + 1, cells), np.minimum(iy + 1, cells)
        n = (lat[iy, ix] * (1 - fx) + lat[iy, ix1] * fx) * (1 - fy) + (lat[iy1, ix] * (1 - fx) + lat[iy1, ix1] * fx) * fy
        noise += amp * n
        tot += amp
        amp *= 0.5
    noise /= tot
    body = np.clip(1 - r, 0, 1) ** 1.4
    m = np.clip((noise - 0.35) * 1.8, 0, 1) * body
    m = blur_np(m, 1.2)
    tint = np.array([0.80, 0.84, 0.90])
    return _to8(tint[None, None] * (m * peak)[..., None])


def ash_mote(size: int, peak=0.5) -> np.ndarray:
    """A faint drifting fleck of ash or dust (M4.3 ambience)."""
    r = _radial(size)
    inten = peak * np.exp(-(r / 0.35) ** 2) * np.clip(1 - r, 0, 1)
    return _to8(np.array([0.78, 0.76, 0.74])[None, None] * inten[..., None])


def blur_np(img: np.ndarray, sigma: float) -> np.ndarray:
    k = int(sigma * 3) * 2 + 1
    xs = np.arange(k) - k // 2
    w = np.exp(-xs ** 2 / (2 * sigma * sigma))
    w /= w.sum()
    out = np.apply_along_axis(lambda m: np.convolve(m, w, mode='same'), 0, img)
    return np.apply_along_axis(lambda m: np.convolve(m, w, mode='same'), 1, out)


def _to8(rgb_lin: np.ndarray) -> np.ndarray:
    return (np.clip(srgb_encode(np.clip(rgb_lin, 0, 1)), 0, 1) * 255 + 0.5).astype(np.uint8)


TEXTURES = {
    # name: (size, builder)
    'SaidinHalo': ((64, 128), lambda: halo(64, 128, SAIDIN_K)),
    'SaidarHalo': ((64, 128), lambda: halo(64, 128, SAIDAR_K, peak=0.5)),
    'SaidinGlow': (128, lambda: glow(128, SAIDIN_K)),
    'SaidarGlow': (128, lambda: glow(128, SAIDAR_K, core=0.22, halo=0.6)),
    'SaidarMote': (64, lambda: mote(64, white_point_rgb(SAIDAR_K))),
    'SaidinMote': (64, lambda: mote(64, white_point_rgb(SAIDIN_K), sharp=0.18, soft=0.45)),
    **{f'SaidinArc{i}': (64, (lambda i=i: filament(64, SAIDIN_K, seed=11 + i))) for i in range(8)},
    **{f'AirStreak{i}': (64, (lambda i=i: streak(64, ELEMENTS['air'], seed=31 + i, peak=0.42))) for i in range(4)},
    'AirMote': (64, lambda: mote(64, ELEMENTS['air'], sharp=0.3, soft=0.75, peak=0.35)),
    # Milestone 4: weave effects (element layers + source sparks)
    **{f'Dust{i}': (64, (lambda i=i: dust(64, seed=51 + i))) for i in range(3)},
    **{f'Debris{i}': (64, (lambda i=i: debris_modulated(64, seed=61 + i))) for i in range(3)},
    'WaterMote': (64, lambda: water_mote(64)),
    'SaidinSpark': (64, lambda: spark(64, SAIDIN_K)),
    'SaidarSpark': (64, lambda: spark(64, SAIDAR_K)),
    'AirRing': (128, lambda: ring(128, ELEMENTS['air'], peak=0.6)),
    'WhiteRing': (128, lambda: ring(128)),
    # Milestone 4.1: Fire Stream and Spirit Ward
    **{f'Flame{i}': (64, (lambda i=i: flame(64, seed=71 + i))) for i in range(4)},
    'Ember': (32, lambda: ember(32)),
    **{f'Smoke{i}': (64, (lambda i=i: smoke_modulated(64, seed=81 + i))) for i in range(2)},
    'SpiritMote': (64, lambda: spirit_mote(64)),
    **{f'Glyph{i}': (64, (lambda i=i: glyph(64, seed=91 + i))) for i in range(4)},
    'SpiritRing': (128, lambda: ring(128, ELEMENTS['spirit'], width=0.035, peak=0.8)),
    # Milestone 4.2: Light Orb (woven heart per source, saidar's smooth threads; saidin uses its arcs)
    'OrbSaidin': (128, lambda: orb_core(128, 5200.0, seed=101, turbulent=True)),
    'OrbSaidar': (128, lambda: orb_core(128, SAIDAR_K, seed=102, turbulent=False)),
    **{f'SaidarThread{i}': (64, (lambda i=i: smooth_thread(64, SAIDAR_K, seed=111 + i))) for i in range(4)},
    # Milestone 4.6: saidin's threads without the electric crackle (the new look's aura and hand motes)
    **{f'SaidinThread{i}': (64, (lambda i=i: smooth_thread(64, SAIDIN_K, seed=131 + i, peak=0.95))) for i in range(4)},
    # Milestone 4.6: the Light Orb as a clean globe (true-colour 512 px versions: HD_TEXTURES)
    'GlobeSaidin': (128, lambda: globe(128, 5400.0, 4300.0)),
    'GlobeSaidar': (128, lambda: globe(128, SAIDAR_K, 6500.0)),
    # Milestone 4.3: night ambience (low mist wisps, ash)
    **{f'MistWisp{i}': (128, (lambda i=i: mist_wisp(128, seed=121 + i))) for i in range(3)},
    'AshMote': (16, lambda: ash_mote(16)),
    # Milestone 4.8: a body unmade by Balefire glows incandescent before it is gone (worn as every skin of the mesh)
    'Incandescent': (64, lambda: incandescent(64)),
}


def incandescent(n: int, seed: int = 141) -> np.ndarray:
    """White-hot, a little warmer in soft drifting patches: the whole surface glowing, not a flat white."""
    rng = np.random.default_rng(seed)
    g = rng.random((8, 8))
    g = np.kron(g, np.ones((n // 8, n // 8)))
    for _ in range(3):      # soften the cells into patches (wraps: the texture tiles on any UV)
        g = (g + np.roll(g, 1, 0) + np.roll(g, -1, 0) + np.roll(g, 1, 1) + np.roll(g, -1, 1)) / 5.0
    g = (g - g.min()) / max(1e-6, g.max() - g.min())
    hot = np.array([255.0, 250.0, 236.0])
    warm = np.array([255.0, 214.0, 150.0])
    img = hot[None, None, :] * (1.0 - 0.55 * g[..., None]) + warm[None, None, :] * (0.55 * g[..., None])
    return np.clip(img, 0, 255).astype(np.uint8)


# M4.6: true-colour versions for WoTD3D11Drv (HDTextures/WoTCoop.Fx.<Name>.png): the game's import
# quantises every texture to 256 colours, which bands smooth gradients such as the globe's.
HD_TEXTURES = {
    'GlobeSaidin': lambda: globe(512, 5400.0, 4300.0),
    'GlobeSaidar': lambda: globe(512, SAIDAR_K, 6500.0),
}


def write_hd(out: Path) -> list[Path]:
    from PIL import Image
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    files = []
    for name, build in HD_TEXTURES.items():
        p = out / f'WoTCoop.Fx.{name}.png'
        Image.fromarray(build()).save(p)
        files.append(p)
    return files


def write_textures(out: Path, fmt: str = 'bmp') -> list[Path]:
    from PIL import Image
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    files = []
    for name, (size, build) in TEXTURES.items():
        img = build()
        w, h = (size, size) if isinstance(size, int) else size
        assert img.shape == (h, w, 3)
        p = out / f'wotcoop_fx_{name.lower()}.{fmt}'
        Image.fromarray(img).save(p)
        files.append(p)
    return files


if __name__ == '__main__':
    import json
    import sys
    for k in (SAIDIN_K, SAIDAR_K, 6500.0):
        print(k, white_point_srgb8(k), ue_light(k), chromaticity(k))
    if len(sys.argv) > 1:
        print(json.dumps([str(p) for p in write_textures(Path(sys.argv[1]))], indent=1))
