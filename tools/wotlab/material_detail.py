"""Stages B-E of M3.1: region-aware detail, integration, colour and seam handling.

Works on a `material_structure.Structure`. All fields are periodic (FFT filters, wrapped
coordinates), so the result tiles without a blend band, mirroring or duplicated joints.
Detail is always confined by the structure: stone interiors receive material detail,
joints keep their source geometry, the border strip keeps its geometry and receives only
fine grain. Nothing here approves art; the owner reviews in-game captures.
"""
from __future__ import annotations

import numpy as np
from scipy import ndimage as ndi

from .material_structure import luminance


def _fft_filter(noise, transfer):
    return np.fft.irfft2(np.fft.rfft2(noise) * transfer, s=noise.shape).astype(np.float32)


def _freq(n):
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.rfftfreq(n)[None, :]
    return fx, fy


def band_noise(rng, n, low_px, high_px, angle=0.0, stretch=1.0):
    """Periodic band-limited noise between wavelengths high_px..low_px (pixels), optionally
    anisotropic (elongated along `angle` by `stretch`), normalised to unit std."""
    fx, fy = _freq(n)
    c, s = np.cos(angle), np.sin(angle)
    u = fx * c + fy * s           # frequency along the grain direction
    v = -fx * s + fy * c
    r2 = (u * stretch) ** 2 + v ** 2
    transfer = np.exp(-2 * np.pi ** 2 * (high_px / 2.5) ** 2 * r2) - np.exp(-2 * np.pi ** 2 * (low_px / 2.5) ** 2 * r2)
    out = _fft_filter(rng.standard_normal((n, n)).astype(np.float32), transfer)
    return out / max(float(out.std()), 1e-6)


def periodic_blur(a, sigma):
    a = np.asarray(a, dtype=np.float32)
    if a.ndim == 3:
        return np.stack([ndi.gaussian_filter(a[..., c], sigma, mode='wrap') for c in range(a.shape[2])], -1)
    return ndi.gaussian_filter(a, sigma, mode='wrap')


def region_masks(st):
    """Soft region weights at the structure size: stone core, stone edge band, joint, strip."""
    texel = st.size / st.stats['source_size']
    stone = (st.interior > 0).astype(np.float32)
    stone = periodic_blur(stone, 0.35 * texel) * (1 - st.strip)
    joint = np.clip(st.joint, 0, 1) * (1 - st.strip)
    edge = np.clip(1 - st.distance / (1.5 * texel), 0, 1) * stone
    core = np.clip(stone - edge, 0, 1)
    return {'stone': stone, 'core': core, 'edge': edge, 'joint': joint, 'strip': st.strip.astype(np.float32)}


def procedural_layers(st, seed=20261015, crack_density=1.0):
    """Structure-aware periodic detail layers (luminance-relative, roughly unit amplitude).

    grain:  multi-octave mineral grain, each stone with its own bedding orientation,
            stretch and contrast (no repeating stamp, no square grid);
    pits:   sparse dark pores, denser near worn edges;
    cracks: hairline cracks walking inside single stones, never across joints;
    wear:   chipped/rounded edges along stone boundaries (signed: chips dark, rims light);
    grime:  dirt held in joints, stone margins and broad low-frequency blotches.
    """
    n = st.size
    texel = n / st.stats['source_size']
    rng = np.random.default_rng(seed)
    labels = st.labels
    count = int(labels.max()) + 1
    # Grain: K orientations, selected per stone; joints/strip use an isotropic field.
    angles = np.linspace(0, np.pi, 6, endpoint=False)
    # Mineral wavelengths 2.5..~24 px at 2048 (no sub-2-px speckle, which reads as noise).
    fields = [0.65 * band_noise(rng, n, 3.0 * texel, 0.6 * texel, a, 2.2) + 0.35 * band_noise(rng, n, 0.75 * texel, 2.5, a, 1.6)
              for a in angles]
    iso = 0.65 * band_noise(rng, n, 2.5 * texel, 0.5 * texel) + 0.35 * band_noise(rng, n, 0.6 * texel, 2.5)
    choice = rng.integers(0, len(angles), count)
    contrast = rng.uniform(0.7, 1.3, count).astype(np.float32)
    grain = iso.copy()
    stone = labels > 0
    for k in range(len(angles)):
        sel = stone & (choice[labels] == k)
        grain[sel] = fields[k][sel]
    grain *= np.where(stone, contrast[labels], 1.0)
    # Soften the switch between orientations at stone boundaries (joints hide it anyway).
    grain = 0.75 * grain + 0.25 * periodic_blur(grain, 1.0)
    # Pits.
    edge_near = np.clip(1 - st.distance / (2.0 * texel), 0, 1)
    density = (0.6 + 1.4 * edge_near) * stone
    pits = np.zeros((n, n), np.float32)
    npits = int(n * n / (34 * texel) ** 2 * 60)
    ys = rng.integers(0, n, npits * 3)
    xs = rng.integers(0, n, npits * 3)
    keep = rng.random(npits * 3) < density[ys, xs] / 2.0
    ys, xs = ys[keep][:npits], xs[keep][:npits]
    radius = rng.uniform(0.8, 3.2, ys.size)
    depth = rng.uniform(0.4, 1.0, ys.size)
    for r_lo, r_hi in ((0.8, 1.6), (1.6, 2.4), (2.4, 3.3)):
        sel = (radius >= r_lo) & (radius < r_hi)
        canvas = np.zeros((n, n), np.float32)
        np.add.at(canvas, (ys[sel], xs[sel]), depth[sel])
        pits += periodic_blur(canvas, (r_lo + r_hi) / 2) * (2 * np.pi * ((r_lo + r_hi) / 2) ** 2)
    pits = np.clip(pits, 0, 1.5)
    # Cracks: random walks from interior points, stopped before the stone boundary.
    cracks = np.zeros((n, n), np.float32)
    areas = np.bincount(labels.ravel(), minlength=count).astype(np.float32)
    for lab in range(1, count):
        expected = crack_density * areas[lab] / (40 * texel) ** 2
        for _ in range(rng.poisson(expected)):
            cand = np.flatnonzero((labels.ravel() == lab) & (st.interior.ravel() > 0.35))
            if cand.size == 0:
                break
            p = np.array(np.unravel_index(rng.choice(cand), (n, n)), dtype=np.float32)
            heading = rng.uniform(0, 2 * np.pi)
            length = rng.uniform(1.5, 6.0) * texel
            strength = rng.uniform(0.5, 1.0)
            steps = int(length / 0.7)
            for i in range(steps):
                heading += rng.normal(0, 0.18)
                p = (p + 0.7 * np.array([np.sin(heading), np.cos(heading)])) % n
                y, x = int(p[0]), int(p[1])
                if labels[y, x] != lab or st.interior[y, x] < 0.08:
                    break
                taper = min(1.0, (steps - i) / (0.25 * steps + 1), (i + 1) / 3)
                cracks[y, x] = max(cracks[y, x], strength * taper)
                if rng.random() < 0.015:   # rare short branch
                    heading += rng.choice([-1, 1]) * rng.uniform(0.5, 1.0)
    cracks = np.clip(periodic_blur(cracks, 0.6) * 2.2, 0, 1)
    # Edge wear: noisy chips (dark) and rounded worn rims (light) along stone boundaries.
    wear_noise = band_noise(rng, n, 1.2 * texel, 2.0)
    band = np.clip(1 - st.distance / (1.1 * texel), 0, 1) * stone
    chips = np.clip(wear_noise - 0.7, 0, 1.5) * band
    rims = np.clip(-wear_noise - 0.2, 0, 1.0) * band * 0.6
    wear = rims - chips
    # Grime: joints + stone margins + broad blotches.
    blotch = band_noise(rng, n, 24 * texel, 4 * texel)
    grime = np.clip(0.55 * np.clip(st.joint, 0, 1) + 0.35 * band + 0.25 * (blotch + 1), 0, 2)
    return {'grain': grain.astype(np.float32), 'pits': pits.astype(np.float32),
            'cracks': cracks.astype(np.float32), 'wear': wear.astype(np.float32),
            'grime': grime.astype(np.float32)}


def reconstruct_edges(img, st, strength=1.0, width=0.07, chip=0.12, seed=20261015):
    """Structure-guided edge reconstruction: the source's stone/mortar transitions are
    ~1 source texel wide (soft when magnified). Keep each boundary where the measured joint
    membership crosses 0.5 but replace the soft ramp by a narrow one (`width` in membership
    units), perturbed by band-limited noise (`chip`) so edges look worn, not vector-cut.
    The colour step comes from the local mortar colour and the stone's own mean colour."""
    img = np.asarray(img, np.float32)
    n = st.size
    texel = n / st.stats['source_size']
    rng = np.random.default_rng(seed)
    soft = np.clip(st.joint, 0, 1) * (1 - st.strip)
    noise = 0.6 * band_noise(rng, n, 1.0 * texel, 2.0) + 0.4 * band_noise(rng, n, 3 * texel, 0.8 * texel)
    t = np.clip((soft + chip * noise - 0.5) / (2 * width) + 0.5, 0, 1)
    crisp = t * t * (3 - 2 * t)
    near = np.clip(1 - st.distance / (2.0 * texel), 0, 1) * (st.labels > 0) + (soft > 0.05)
    near = np.clip(near, 0, 1) * (1 - st.strip)
    # Local mortar colour (weighted average of confident joint pixels) and stone colours.
    wj = (soft > 0.6).astype(np.float32)
    mortar = periodic_blur(img * wj[..., None], 2.5 * texel) / np.maximum(periodic_blur(wj, 2.5 * texel), 1e-3)[..., None]
    lab = np.where(st.interior > 0.25, st.labels, 0)
    stone_mean = np.zeros((int(st.labels.max()) + 1, 3), np.float32)
    for c in range(3):
        stone_mean[:, c] = np.nan_to_num(np.asarray(ndi.mean(img[..., c], lab, np.arange(stone_mean.shape[0]))))
    stone_col = stone_mean[st.labels]
    stone_col = np.where((st.labels > 0)[..., None], stone_col, mortar)
    delta = mortar - stone_col
    return img + (strength * (crisp - soft) * near)[..., None] * delta


def frequency_split(img, sigma):
    low = periodic_blur(img, sigma)
    return low, np.asarray(img, np.float32) - low


def integrate(base, st, ai=None, layers=None, p=None):
    """Combine the structural base with generated detail inside the structure.

    base: HxWx3 structural base (source-guided upscale). ai: optional HxWx3 diffusion
    result from the same base. p: weights (see CANDIDATES in the experiment). Returns RGB
    float array (not clipped to the palette), without colour correction (stage D).
    """
    p = p or {}
    m = region_masks(st)
    texel = st.size / st.stats['source_size']
    base = np.asarray(base, np.float32)
    out = base.copy()
    if ai is not None:
        ai = np.asarray(ai, np.float32)
        # Stones may take AI content up to `ai_stone_sigma` texels; joints/strip only grain.
        w_stone = p.get('ai_stone', 1.0) * (m['core'] + p.get('ai_edge', 0.6) * m['edge'])
        w_joint = p.get('ai_joint', 0.0) * m['joint']
        w_strip = p.get('ai_strip', 0.3) * m['strip']
        _, ai_hi = frequency_split(ai, p.get('ai_stone_sigma', 1.0) * texel)
        _, base_hi = frequency_split(base, p.get('ai_stone_sigma', 1.0) * texel)
        _, ai_fine = frequency_split(ai, p.get('ai_fine_sigma', 0.5) * texel)
        _, base_fine = frequency_split(base, p.get('ai_fine_sigma', 0.5) * texel)
        d = w_stone[..., None] * (ai_hi - base_hi) + (w_joint + w_strip)[..., None] * (ai_fine - base_fine)
        # Mostly luminance detail: the model's crystal hues (pink/green) are not source colours.
        dl = luminance(d)[..., None]
        out = out + dl + p.get('ai_chroma', 1.0) * (d - dl)
    if layers is not None:
        # Multiplicative (albedo-relative) modulation; amplitudes are fractions, e.g. 0.06.
        rel = (p.get('grain', 0.0) * (m['stone'] + 0.35 * m['joint'] + p.get('strip_grain', 0.5) * m['strip'])
               * layers['grain'])
        rel -= p.get('pits', 0.0) * layers['pits'] * m['stone']
        rel -= p.get('cracks', 0.0) * layers['cracks'] * m['stone']
        rel += p.get('wear', 0.0) * layers['wear']
        out = out * np.clip(1 + rel, 0.2, 2.0)[..., None]
        grime = np.clip(p.get('grime', 0.0) * layers['grime'], 0, 0.6)[..., None]
        tint = np.array([1.0, 0.96, 0.9], np.float32)   # dirt is darker and slightly brown
        out = out * (1 - grime) + out * grime * 0.82 * tint
    return out


def match_colour(img, st, reference=None, mean_strength=1.0, std_floor=1.0, feather_texels=0.5):
    """Stage D: per-region colour identity. Each stone, the joint network and the strip get
    the reference (source) mean colour; local contrast is kept unless it fell below
    `std_floor` x the reference spread (then raised), never flattened toward it.
    The per-region offset field is feathered so no hard step appears at boundaries.
    """
    img = np.asarray(img, np.float32)
    ref = st.source_up if reference is None else np.asarray(reference, np.float32)
    texel = st.size / st.stats['source_size']
    regions = np.where(st.interior > 0, st.labels, 0)
    jmask = (st.joint > 0.5) & (st.strip < 0.5)
    count = int(regions.max()) + 1
    regions = np.where(jmask, count, regions)
    regions = np.where(st.strip > 0.5, count + 1, regions)
    idx = np.arange(count + 2)
    out = img.copy()
    offset = np.zeros_like(img)
    for c in range(3):
        cur = np.nan_to_num(np.asarray(ndi.mean(img[..., c], regions, idx), np.float32))
        want = np.nan_to_num(np.asarray(ndi.mean(ref[..., c], regions, idx), np.float32))
        offset[..., c] = (want - cur)[regions] * mean_strength
    offset = periodic_blur(offset, feather_texels * texel)
    out = img + offset
    # Contrast floor per region (luminance), applied to the deviation from the region mean.
    lum, lref = luminance(out), luminance(ref)
    sd = np.nan_to_num(np.asarray(ndi.standard_deviation(lum, regions, idx), np.float32))
    sdr = np.nan_to_num(np.asarray(ndi.standard_deviation(lref, regions, idx), np.float32))
    gain = np.where(sd < std_floor * sdr, std_floor * sdr / np.maximum(sd, 1e-3), 1.0).astype(np.float32)
    gain = np.clip(gain, 1.0, 1.6)
    mean_l = np.nan_to_num(np.asarray(ndi.mean(lum, regions, idx), np.float32))
    g = periodic_blur(gain[regions], feather_texels * texel)
    ml = periodic_blur(mean_l[regions], feather_texels * texel)
    out = out + ((g - 1) * (lum - ml))[..., None]
    return out


def global_tone_match(img, reference, strength=1.0):
    """Match the luminance distribution (quantile mapping) and mean chroma to `reference`."""
    img = np.asarray(img, np.float32)
    ref = np.asarray(reference, np.float32)
    lum, lref = luminance(img), luminance(ref)
    q = np.linspace(0, 100, 101)
    mapped = np.interp(lum, np.percentile(lum, q), np.percentile(lref, q))
    out = img + (strength * (mapped - lum))[..., None]
    chroma = out - luminance(out)[..., None]
    chroma_ref = ref - lref[..., None]
    out = out + strength * (chroma_ref.mean((0, 1)) - chroma.mean((0, 1)))
    return out


def seam_report(img, texel):
    """Seam visibility at the wrap: gradient energy across the border vs. across interior
    lines at the same spacing, both measured at source-texel scale and at full scale."""
    a = luminance(np.asarray(img, np.float32))
    n = a.shape[0]
    out = {}
    for name, sig in (('full', 0.0), ('texel', 0.5 * texel)):
        b = ndi.gaussian_filter(a, sig, mode='wrap') if sig else a
        dx = np.abs(b - np.roll(b, 1, 1)).mean(0)     # per column: jump from previous column
        dy = np.abs(b - np.roll(b, 1, 0)).mean(1)
        out[f'border_jump_x_{name}'] = float(dx[0])
        out[f'border_jump_y_{name}'] = float(dy[0])
        out[f'interior_jump_x_p95_{name}'] = float(np.percentile(dx[1:], 95))
        out[f'interior_jump_y_p95_{name}'] = float(np.percentile(dy[1:], 95))
        out[f'interior_jump_x_median_{name}'] = float(np.median(dx[1:]))
        out[f'interior_jump_y_median_{name}'] = float(np.median(dy[1:]))
    out['note'] = 'border column/row jump vs. the distribution over all interior columns/rows'
    return out


def support_maps(st, albedo, seed=20261015, micro=0.35):
    """Optional height/normal/roughness/AO from STRUCTURE (stone domes, recessed joints,
    strip grooves) plus a small high-frequency term; painted shadows are not read as depth.
    Returns uint8-ready arrays: height (0..1), normal (RGB 0..1), roughness, ao."""
    n = st.size
    texel = n / st.stats['source_size']
    rng = np.random.default_rng(seed)
    count = int(st.labels.max()) + 1
    lift = rng.uniform(-0.08, 0.08, count).astype(np.float32)
    stone = st.interior > 0
    dome = np.where(stone, 0.55 + 0.35 * np.sqrt(np.clip(st.interior, 0, 1)) + lift[st.labels], 0.0)
    joint = np.clip(st.joint, 0, 1)
    h = np.where(stone, dome, 0.3) * (1 - 0.6 * joint)
    # Strip: curb body high, persistent dark columns (grooves) low; from column structure only.
    if st.strip_span:
        lum_cols = luminance(st.source_up).mean(0)
        strip_cols = st.strip[0] > 0.5
        body = np.median(lum_cols[strip_cols])
        groove = np.clip((0.75 * body - lum_cols) / (0.35 * body), 0, 1) * strip_cols
        prof = np.where(strip_cols, 0.75 - 0.6 * groove, 0)
        h = h * (1 - st.strip) + st.strip * prof[None, :]
    h = periodic_blur(h, 0.6 * texel)
    _, hi = frequency_split(luminance(albedo), 0.75 * texel)
    h = h + micro * np.clip(hi / 40.0, -1, 1) * 0.1
    h = (h - h.min()) / max(float(h.max() - h.min()), 1e-6)
    gy, gx = np.gradient(np.pad(h, 1, mode='wrap'))
    gx, gy = gx[1:-1, 1:-1], gy[1:-1, 1:-1]
    strength = 6.0 * texel / 8
    nx, ny, nz = -gx * strength * 8, -gy * strength * 8, np.ones_like(h)
    norm = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    normal = np.stack([nx / norm, ny / norm, nz / norm], -1) * 0.5 + 0.5   # OpenGL-style +Y
    ao = 1 - np.clip((periodic_blur(h, 2 * texel) - h) * 2.5, 0, 0.6)
    rough = np.clip(0.82 + 0.1 * joint - 0.12 * np.clip(st.edge_band, 0, 1) + 0.04 * np.clip(hi / 30.0, -1, 1), 0.55, 0.98)
    return {'height': h.astype(np.float32), 'normal': normal.astype(np.float32),
            'roughness': rough.astype(np.float32), 'ao': ao.astype(np.float32)}
