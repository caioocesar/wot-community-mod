"""Scan-guided, structure-preserving material reconstruction (Milestone 3.2, Track B).

The ORIGINAL texture keeps its composition: stone regions, mortar network and border strip
come from `material_structure.analyse` and every region keeps its own mean colour and its
low-frequency painting. A CC0 scanned material (albedo + height + normal) supplies the
surface detail at medium and high frequencies:

* every stone samples the scan through its own frame (centre, rotation, random offset), so no
  two stones show the same patch and nothing tiles inside the texture;
* mortar and strip sample the scan through one periodic global frame (integer scale, so the
  2048 output still tiles);
* height = structure (stone bevels chipped by the scan's own relief, recessed mortar, strip
  profile) + band-passed scan height; normals = height-derived normals blended (RNM) with the
  scan's normal map rotated with each stone, so albedo and normal features coincide;
* colour stays per region: `material_detail.match_colour` restores each stone's mean.

All arrays are HxW(xC) float32 at the structure size. uv-space normals (see material_normals).
"""
from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from . import material_normals as mn
from .material_detail import match_colour, periodic_blur
from .material_structure import luminance


@dataclass
class Scan:
    name: str
    albedo: np.ndarray        # HxWx3, 0..255
    height: np.ndarray        # HxW, 0..1
    normal: np.ndarray        # HxWx3 uv space
    rough: np.ndarray | None = None
    size_mm: float = 2000.0


def load_polyhaven(directory, asset, res='2k', size_mm=2000.0):
    d = Path(directory)
    alb = np.asarray(Image.open(d / f'{asset}_diff_{res}.png').convert('RGB'), np.float32)
    h = np.asarray(Image.open(d / f'{asset}_disp_{res}.png'), np.float32)
    h = (h - h.min()) / max(float(h.max() - h.min()), 1e-6)
    n = mn.from_file(mn.decode(np.asarray(Image.open(d / f'{asset}_nor_gl_{res}.png').convert('RGB'))), 'gl')
    r = d / f'{asset}_rough_{res}.png'
    rough = np.asarray(Image.open(r).convert('L'), np.float32) / 255 if r.exists() else None
    return Scan(asset, alb, h.astype(np.float32), n.astype(np.float32), rough, size_mm)


def band(a, lo, hi):
    """Periodic difference of Gaussians: features between ~lo and ~hi pixels."""
    return periodic_blur(a, lo / 2.5) - periodic_blur(a, hi / 2.5)


def sample(img, qy, qx):
    """Bilinear periodic sampling of an HxW(xC) array at float coordinates."""
    img = np.asarray(img, np.float32)
    if img.ndim == 2:
        return ndi.map_coordinates(img, [qy, qx], order=1, mode='grid-wrap').astype(np.float32)
    return np.stack([sample(img[..., c], qy, qx) for c in range(img.shape[2])], -1)


def rotate_vectors(n, angle):
    """Rotate the xy part of uv-space vectors by `angle` (radians, per pixel or scalar) in the
    image plane (x right, y down; positive = clockwise as displayed)."""
    c, s = np.cos(angle), np.sin(angle)
    out = np.array(n, dtype=np.float32, copy=True)
    out[..., 0] = c * n[..., 0] - s * n[..., 1]
    out[..., 1] = s * n[..., 0] + c * n[..., 1]
    return out


@dataclass
class Frames:
    """Per-pixel scan coordinates (qy, qx) and the rotation that maps scan vectors to output."""
    qy: np.ndarray
    qx: np.ndarray
    angle: np.ndarray
    stone_ids: np.ndarray
    info: dict = field(default_factory=dict)


def periodic_centres(labels):
    """Circular-mean centre (y, x) of every label on the torus."""
    n = labels.shape[0]
    count = int(labels.max()) + 1
    ys, xs = np.indices(labels.shape)
    out = np.zeros((count, 2), np.float64)
    for axis, v in enumerate((ys, xs)):
        ang = v * 2 * np.pi / n
        cs = ndi.sum(np.cos(ang), labels, index=np.arange(count))
        sn = ndi.sum(np.sin(ang), labels, index=np.arange(count))
        out[:, axis] = (np.arctan2(sn, cs) % (2 * np.pi)) * n / (2 * np.pi)
    return out


def build_frames(st, scan_size, scale=2, seed=1, jitter_deg=12.0):
    """Stones: own frame (random offset, quarter turn + jitter). Elsewhere: one periodic frame
    with an integer `scale` (scan pixels per output pixel) so the output keeps tiling."""
    rng = np.random.default_rng(seed)
    n = st.size
    labels = np.where(st.interior > 0, st.labels, 0)
    count = int(st.labels.max()) + 1
    centres = periodic_centres(st.labels)
    rot = rng.integers(0, 4, count) * (np.pi / 2) + np.radians(rng.uniform(-jitter_deg, jitter_deg, count))
    off = rng.uniform(0, scan_size, (count, 2))
    rot[0], off[0] = 0.0, (0.0, 0.0)
    ys, xs = np.indices((n, n), dtype=np.float64)
    g_off = rng.uniform(0, scan_size, 2)
    qy = ys * scale + g_off[0]
    qx = xs * scale + g_off[1]
    angle = np.zeros((n, n), np.float32)
    stone = labels > 0
    lab = labels[stone]
    dy = (ys[stone] - centres[lab, 0] + n / 2) % n - n / 2
    dx = (xs[stone] - centres[lab, 1] + n / 2) % n - n / 2
    a = rot[lab]
    # output offset d -> scan offset R(-a) d * scale; a scan direction appears rotated by +a
    c, s = np.cos(-a), np.sin(-a)
    qx[stone] = (c * dx - s * dy) * scale + off[lab, 1]
    qy[stone] = (s * dx + c * dy) * scale + off[lab, 0]
    angle[stone] = a
    return Frames(qy % scan_size, qx % scan_size, angle, labels,
                  {'stones': int(count - 1), 'scale': scale, 'seed': seed, 'jitter_deg': jitter_deg})


def sample_scan(scan, fr):
    """Scan maps in output space: albedo, height, normal (rotated into output space)."""
    alb = sample(scan.albedo, fr.qy, fr.qx)
    h = sample(scan.height, fr.qy, fr.qx)
    nrm = sample(scan.normal, fr.qy, fr.qx)
    nrm = rotate_vectors(nrm, fr.angle)
    nrm /= np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-6)
    rough = sample(scan.rough, fr.qy, fr.qx) if scan.rough is not None else None
    return alb, h, nrm, rough


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / max(e1 - e0, 1e-6), 0, 1)
    return t * t * (3 - 2 * t)


def strip_profile(st):
    """Strip height per column from the source's column structure: grooves (persistently dark
    columns) low, curb body high (0..1). Zero outside the strip."""
    if not st.strip_span:
        return np.zeros(st.size, np.float32)
    cols = luminance(st.source_up).mean(0)
    inside = st.strip[0] > 0.5
    body = np.median(cols[inside])
    groove = np.clip((0.8 * body - cols) / (0.35 * body), 0, 1) * inside
    prof = np.where(inside, 1.0 - 0.85 * groove, 0.0)
    return ndi.gaussian_filter1d(prof, 2.0, mode='wrap').astype(np.float32)


@dataclass
class Params:
    name: str
    # albedo bands (pixels at 2048; one source texel = 8 px)
    keep_orig_high: float = 1.0     # original detail < 6 px
    keep_orig_mid: float = 1.0      # original detail 6..48 px
    scan_high: float = 0.5          # scan detail < 6 px, in units of the stone's original contrast
    scan_mid: float = 0.4           # scan detail 6..48 px
    scan_chroma: float = 0.0        # share of the scan's own colour variation
    cavity: float = 0.0             # darkening from the final height's cavities
    mortar_grain: float = 0.3
    strip_detail: float = 0.4
    # relief (height in output pixels)
    bevel_px: float = 10.0
    stone_rise: float = 5.0
    chip: float = 0.0               # edge erosion from the scan's relief (0..1)
    scan_relief: float = 2.0        # band-passed scan height added on stones
    stone_tilt: float = 0.0         # random per-stone height offset (pixels)
    mortar_depth: float = 0.0       # mortar below the stone base
    strip_depth: float = 4.0
    scan_normal: float = 0.6        # RNM share of the scan's own normal map
    normal_strength: float = 1.0
    second: dict | None = None      # optional second scan: {'erosion': 0..1}


def _scan_band_norm(a, lo, hi, mask):
    b = band(a, lo, hi)
    sd = float(b[mask].std()) if mask.any() else float(b.std())
    return b / max(sd, 1e-6)


def reconstruct(st, base, scan, p, second=None, seed=1):
    """Returns dict(albedo uint8 HxWx3, normal uv-space float, height float, roughness float,
    report). `base` is a seam-free upscale of the source (HxWx3, 0..255)."""
    n = st.size
    texel = n / st.stats['source_size']
    fr = build_frames(st, scan.albedo.shape[0], seed=seed)
    s_alb, s_h, s_n, s_r = sample_scan(scan, fr)
    stone = st.interior > 0
    strip = st.strip > 0.5
    joint = ~stone & ~strip
    base = np.asarray(base, np.float32)

    # ---------------------------------------------------------------- relief
    s_relief = band(s_h, 2, 64)
    s_relief /= max(float(s_relief[stone].std()), 1e-6)
    d = st.distance.astype(np.float32)
    if p.chip > 0:
        # Chipped edges: where the scan surface is low near a boundary, the edge breaks earlier.
        ero = np.clip(-band(s_h, 6, 80) / max(float(band(s_h, 6, 80)[stone].std()), 1e-6), 0, 3)
        if second is not None and p.second:
            fr2 = build_frames(st, second.albedo.shape[0], seed=seed + 101)
            h2 = sample(second.height, fr2.qy, fr2.qx)
            b2 = band(h2, 6, 80)
            ero = ero + p.second.get('erosion', 0.5) * np.clip(-b2 / max(float(b2[stone].std()), 1e-6), 0, 3)
        d = np.where(stone, d - p.chip * ero * p.bevel_px * 0.6, d)
    rng = np.random.default_rng(seed + 7)
    tilt = rng.uniform(-1, 1, int(st.labels.max()) + 1).astype(np.float32) * p.stone_tilt
    tilt[0] = 0
    h_stone = p.stone_rise * smoothstep(0, p.bevel_px, d) + tilt[st.labels] * smoothstep(0, p.bevel_px, d)
    h_stone = h_stone + p.scan_relief * s_relief * smoothstep(0, p.bevel_px * 0.5, d)
    prof = strip_profile(st)[None, :]
    h_strip = p.strip_depth * (prof - 1.0) + 0.6 * p.scan_relief * s_relief * prof
    grain = band(s_h, 1, 10)
    grain /= max(float(grain.std()), 1e-6)
    h_joint = -p.mortar_depth + 0.4 * grain
    h = np.where(stone, h_stone, np.where(strip, h_strip, h_joint)).astype(np.float32)
    h = periodic_blur(h, 0.6)
    n_struct = mn.height_to_normal(h, strength=1.0)
    n_scan = mn.scale_strength(s_n, p.scan_normal)
    region_scan = (stone | strip).astype(np.float32)[..., None]
    n_scan = n_scan * region_scan + np.array([0, 0, 1], np.float32) * (1 - region_scan)
    normal = mn.blend_rnm(n_struct, n_scan)
    normal = mn.scale_strength(normal, p.normal_strength)

    # ---------------------------------------------------------------- albedo
    lum_b = luminance(base)
    low = periodic_blur(base, 48 / 2.5)
    o_mid = band(base, 6, 48)
    o_high = base - periodic_blur(base, 6 / 2.5)
    # target contrast: the original stone detail (relative to the local mean)
    rel = band(lum_b, 2, 48) / np.maximum(luminance(low), 1.0)
    contrast = float(rel[stone].std())
    s_lum = luminance(s_alb)
    sh = _scan_band_norm(s_lum, 1, 6, stone)
    sm = _scan_band_norm(s_lum, 6, 48, stone)
    per_stone = rng.uniform(0.8, 1.2, int(st.labels.max()) + 1).astype(np.float32)[st.labels]
    detail = contrast * per_stone * (p.scan_high * sh + p.scan_mid * sm)
    detail = np.where(stone, detail, 0)
    mortar_detail = contrast * p.mortar_grain * _scan_band_norm(s_lum, 1, 8, joint)
    strip_detail = contrast * p.strip_detail * (0.6 * sh + 0.8 * sm)
    detail = detail + np.where(joint, mortar_detail, 0) + np.where(strip, strip_detail, 0)
    # Original bands are only reduced inside stones: the mortar lines and the strip's grooves
    # live in the mid band and define the composition.
    soft_stone = periodic_blur(stone.astype(np.float32), 1.0)[..., None]
    k_mid = soft_stone * p.keep_orig_mid + (1 - soft_stone)
    k_high = soft_stone * p.keep_orig_high + (1 - soft_stone)
    out = low * (1 + detail[..., None]) + k_mid * o_mid + k_high * o_high
    if p.scan_chroma > 0:
        ratio = s_alb / np.maximum(s_lum[..., None], 1.0)
        ratio = ratio / np.maximum(ratio.mean(axis=(0, 1), keepdims=True), 1e-6)
        out = out * (1 + p.scan_chroma * (ratio - 1) * (stone | strip)[..., None])
    if p.cavity > 0:
        cav = np.clip(periodic_blur(h, 3 * texel / 2.5) - h, 0, None)
        cav /= max(float(np.percentile(cav, 99)), 1e-6)
        out = out * (1 - p.cavity * np.clip(cav, 0, 1) * (stone | strip))[..., None]   # mortar keeps its light identity
    out = np.clip(out, 0, 255)
    out = match_colour(out, st, reference=base, mean_strength=1.0, std_floor=1.0)
    out = np.clip(out, 0, 255)

    rough = None
    if s_r is not None:
        rough = np.clip(np.where(joint, 0.92, s_r) * 0.85 + 0.12, 0.6, 0.98).astype(np.float32)
    report = {'frames': fr.info, 'stone_detail_contrast_source': contrast, 'params': p.__dict__,
              'height_range_px': [float(h.min()), float(h.max())]}
    return {'albedo': out.astype(np.uint8), 'normal': normal, 'height': h, 'roughness': rough,
            'report': report, 'frames': fr}


def alignment_score(albedo, height, mask):
    """Signed correlation between albedo luminance and height in the 2..24 px band inside
    `mask`: positive when raised relief is lighter and cavities darker, i.e. albedo and
    normal/height features coincide; ~0 would mean unrelated detail."""
    a = band(luminance(np.asarray(albedo, np.float32)), 2, 24)[mask]
    b = band(np.asarray(height, np.float32), 2, 24)[mask]
    return float(np.corrcoef(a, b)[0, 1])
