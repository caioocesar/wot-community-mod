"""M4.9 prototype: an original night sky and mountain range for Arena_05, as WoTD3D11Drv HD overrides.

Original procedural work (no game texture read, copied or used as input): periodic noise built in the frequency domain, so both
images tile seamlessly at the originals' UV scale.

    NatureT.Sky.SkyMod442.png   2048 x 2048, tiles both ways: overcast night - three cloud layers, moonlit edges, a few stars
    ScottT.mountain2.png        2048 x 2048 RGBA, tiles horizontally: two ranges (the far one lighter and bluer - atmospheric
                                perspective), snow on the high slopes, transparent above the ridge (the original is masked)

    python -m wotlab.skyremaster <out_dir> [--sky-only|--mountains-only]
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np


def periodic_noise(n: int, beta: float, seed: int, shape: tuple[int, int] | None = None, stretch_y: float = 1.0) -> np.ndarray:
    """Tileable fractal noise (power spectrum 1/f^beta), normalised to 0..1. stretch_y > 1 elongates features vertically."""
    h, w = shape or (n, n)
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(h)[:, None] * stretch_y
    fx = np.fft.fftfreq(w)[None, :]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    amp = f ** (-beta / 2.0)
    amp[0, 0] = 0.0
    spec = amp * np.exp(1j * rng.uniform(0, 2 * np.pi, (h, w)))
    img = np.real(np.fft.ifft2(spec))
    img -= img.min()
    return img / max(img.max(), 1e-9)


def periodic_noise_1d(n: int, beta: float, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    f = np.abs(np.fft.fftfreq(n))
    f[0] = 1.0
    amp = f ** (-beta / 2.0)
    amp[0] = 0.0
    x = np.real(np.fft.ifft(amp * np.exp(1j * rng.uniform(0, 2 * np.pi, n))))
    x -= x.min()
    return x / max(x.max(), 1e-9)


def lowpass(img: np.ndarray, sigma_px: float) -> np.ndarray:
    """Periodic gaussian blur (frequency domain): keeps the image tileable."""
    h, w = img.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    g = np.exp(-2 * (np.pi * sigma_px) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(img) * g))


def smooth(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def sky(n: int = 2048, seed: int = 4901) -> np.ndarray:
    big = periodic_noise(n, 4.0, seed)            # cloud masses
    mid = periodic_noise(n, 3.2, seed + 1)        # their billows
    fine = periodic_noise(n, 3.0, seed + 2)       # soft wisps (no grain)
    dens = 0.58 * big + 0.30 * mid + 0.12 * fine
    cover = smooth(0.40, 0.60, dens)
    thick = smooth(0.50, 0.80, dens)
    # moonlight from the upper left: the lit side of each billow (the top 2-10 % of the slope towards the light)
    gy, gx = np.gradient(lowpass(big, 6.0))        # only the large masses catch the light: no grain
    g = -(gx * 0.8 + gy * 0.6)
    rim = lowpass(smooth(np.percentile(g, 75), np.percentile(g, 98.5), g) * cover * (1.0 - 0.5 * thick), 5.0) * 0.9   # a silver lining
    gap = np.array([0.012, 0.018, 0.040])          # deep night between the clouds
    dark = np.array([0.075, 0.085, 0.115])         # the cloud's underside
    lit = np.array([0.34, 0.36, 0.44])
    edge = np.array([0.95, 0.97, 1.0])
    c = gap[None, None, :] * (1 - cover[..., None])
    body = dark[None, None, :] + (lit - dark)[None, None, :] * (0.25 + 0.5 * mid[..., None]) * (1 - 0.5 * thick[..., None])
    c += body * cover[..., None]
    c = c * (1 - rim[..., None]) + edge[None, None, :] * rim[..., None]
    # a few stars in the clear gaps
    rng = np.random.default_rng(seed + 9)
    k = int(n * n * 0.00012)
    ys, xs = rng.integers(0, n, k), rng.integers(0, n, k)
    b = rng.uniform(0.25, 0.9, k) * (1 - cover[ys, xs]) ** 4
    for dy, dx, wt in ((0, 0, 1.0), (0, 1, 0.3), (1, 0, 0.3), (0, -1, 0.3), (-1, 0, 0.3)):
        np.add.at(c, ((ys + dy) % n, (xs + dx) % n), (b * wt)[:, None] * np.array([0.85, 0.88, 1.0]))
    return (np.clip(c, 0, 1) ** (1 / 2.2) * 255 + 0.5).astype(np.uint8)


def mountains(n: int = 2048, seed: int = 4911) -> np.ndarray:
    h = w = n
    y = np.arange(h)[:, None] / h                  # 0 top .. 1 bottom
    rgba = np.zeros((h, w, 4))
    layers = (
        # ridge base, ridge height, colour (lit, shadow), haze, seed offset - the crests in the band the original's mask uses
        # (transparent above 44 % of the height, the crest between 44 and 56 %, opaque below: the panorama polygons' UV mapping)
        (0.535, 0.10, np.array([0.20, 0.23, 0.30]), np.array([0.08, 0.10, 0.15]), 0.50, 1),     # far range: lighter, bluer
        (0.60, 0.075, np.array([0.13, 0.135, 0.15]), np.array([0.025, 0.028, 0.035]), 0.15, 2),     # near range: darker, more relief
    )
    for base, height, lit, shadow, haze, off in layers:
        # a jagged crest: ridged noise (sharp peaks, rounded valleys) at three scales over a slow trend, many peaks per tile
        prof = 0.25 * periodic_noise_1d(w, 3.8, seed + off)
        for k, (beta, amp) in enumerate(((4.0, 0.55), (3.0, 0.22), (2.2, 0.06))):   # a few large masses, then their shoulders
            r = periodic_noise_1d(w, beta, seed + 40 + 7 * k + off)
            prof = prof + amp * (1.0 - np.abs(2.0 * r - 1.0)) ** 1.4
        prof = (prof - prof.min()) / max(prof.max() - prof.min(), 1e-9)
        ridge = base - height * prof
        depth = np.clip((y - ridge[None, :]) / height, 0, 1)        # 0 at the crest .. 1 at the foot
        below = smooth(0.0, 1.5 / h, y - ridge[None, :])
        # relief: gullies elongated down the slope plus the mass of the range; lit from the upper left
        gully = periodic_noise(n, 3.8, seed + 20 + off, stretch_y=0.75)
        # the shading's own crest is smoothed (a 1D periodic blur): the faces of a peak are lit or shadowed as a whole, with no
        # column-wide streaks where the silhouette turns
        f = np.fft.fftfreq(w)
        ridge_s = np.real(np.fft.ifft(np.fft.fft(ridge) * np.exp(-2 * (np.pi * 18.0) ** 2 * f * f)))
        depth_s = np.clip((y - ridge_s[None, :]) / height, 0, 1)
        relief = 0.35 * gully + 0.65 * periodic_noise(n, 4.2, seed + 30 + off) - 0.6 * depth_s   # broad slopes first
        gy, gx = np.gradient(lowpass(relief, 2.5))
        shade = np.clip(0.5 + (-gx * 0.75 - gy * 0.35) * n * 0.55, 0, 1)
        col = shadow[None, None, :] + (lit - shadow)[None, None, :] * shade[..., None]
        snow = smooth(0.70, 0.90, 1 - depth) * smooth(0.55, 0.72, gully * 0.6 + shade * 0.4)   # the summits and the gullies' ribs
        col = col * (1 - snow[..., None]) + np.array([0.40, 0.42, 0.48])[None, None, :] * (0.45 + 0.55 * shade[..., None]) * snow[..., None]
        fog = np.array([0.09, 0.10, 0.14])
        hz = haze * (0.55 + 0.45 * depth[..., None])
        col = col * (1 - hz) + fog[None, None, :] * hz
        a = below[..., None]
        rgba[..., :3] = rgba[..., :3] * (1 - a) + col * a
        rgba[..., 3:] = np.maximum(rgba[..., 3:], a)
    out = np.empty((h, w, 4), np.uint8)
    out[..., :3] = (np.clip(rgba[..., :3], 0, 1) ** (1 / 2.2) * 255 + 0.5).astype(np.uint8)
    out[..., 3] = (np.clip(rgba[..., 3], 0, 1) * 255 + 0.5).astype(np.uint8)
    return out


def main(argv=None) -> int:
    from PIL import Image
    ap = argparse.ArgumentParser()
    ap.add_argument('out', type=Path)
    ap.add_argument('--sky-only', action='store_true')
    ap.add_argument('--mountains-only', action='store_true')
    a = ap.parse_args(argv)
    a.out.mkdir(parents=True, exist_ok=True)
    if not a.mountains_only:
        Image.fromarray(sky()).save(a.out / 'NatureT.Sky.SkyMod442.png')
        print(a.out / 'NatureT.Sky.SkyMod442.png')
    if not a.sky_only:
        Image.fromarray(mountains(), 'RGBA').save(a.out / 'ScottT.mountain2.png')
        print(a.out / 'ScottT.mountain2.png')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
