"""Stage A of M3.1: structural guidance for one tiling paving material (never an art approval).

Separates what defines the material's identity (stone placement, joint network, the broad
border strip, per-stone colour) from what may be reconstructed (surface grain, wear, cracks).
Everything is periodic: the texture tiles, so filters wrap and stones crossing the texture
border keep one label. Inputs are local images; no network access, no cloud service.

Dependencies: numpy, Pillow, scipy.ndimage, skimage.segmentation (ADR-022).
"""
from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np
from PIL import Image
from scipy import ndimage as ndi


def luminance(rgb):
    a = np.asarray(rgb, dtype=np.float32)
    return a[..., 0] * 0.299 + a[..., 1] * 0.587 + a[..., 2] * 0.114


def periodic_resize(data, size, resample=Image.Resampling.LANCZOS):
    """Resize a periodic HxW or HxWxC float/uint8 array without border artefacts."""
    a = np.asarray(data, dtype=np.float32)
    h, w = a.shape[:2]
    pad = max(4, h // 8)
    big = np.pad(a, ((pad, pad), (pad, pad)) + ((0, 0),) * (a.ndim - 2), mode='wrap')
    scale = size / h
    out_pad = int(round(pad * scale))
    target = (int(round(big.shape[1] * scale)), int(round(big.shape[0] * scale)))
    if a.ndim == 2:
        res = np.asarray(Image.fromarray(big, mode='F').resize(target, resample), dtype=np.float32)
    else:
        res = np.stack([np.asarray(Image.fromarray(np.ascontiguousarray(big[..., c]), mode='F')
                                   .resize(target, resample), dtype=np.float32)
                        for c in range(a.shape[2])], axis=-1)
    return res[out_pad:out_pad + size, out_pad:out_pad + size]


def hessian_eigen(lum, sigma):
    """Periodic Hessian eigenvalues (l1 >= l2), scale-normalised by sigma^2."""
    hxx = ndi.gaussian_filter(lum, sigma, order=(0, 2), mode='wrap')
    hyy = ndi.gaussian_filter(lum, sigma, order=(2, 0), mode='wrap')
    hxy = ndi.gaussian_filter(lum, sigma, order=(1, 1), mode='wrap')
    tr = (hxx + hyy) / 2
    d = np.sqrt(((hxx - hyy) / 2) ** 2 + hxy ** 2)
    return (tr + d) * sigma * sigma, (tr - d) * sigma * sigma


def line_network(lum, sigma, polarity):
    """Ridge (bright line, polarity=+1) or valley (dark line, -1) strength, >= 0."""
    l1, l2 = hessian_eigen(lum, sigma)
    return np.maximum(-l2, 0) if polarity > 0 else np.maximum(l1, 0)


def joint_polarity(lum, sigma, field_mask=None, quantile=75):
    """Which line polarity forms the connected joint network. Returns (+1|-1, evidence)."""
    m = np.ones(lum.shape, bool) if field_mask is None else field_mask
    evidence = {}
    for pol, name in ((1, 'light'), (-1, 'dark')):
        net = line_network(lum, sigma, pol)
        lines = net > np.percentile(net[m], quantile)
        lab, _ = ndi.label(np.tile(lines & m, (3, 3)))
        h, w = lum.shape
        centre = lab[h:2 * h, w:2 * w]
        _, counts = np.unique(centre[centre > 0], return_counts=True)
        evidence[name] = {'largest_component_fraction': float(counts.max() / max(1, (lines & m).sum()))
                          if counts.size else 0.0,
                          'mean_luminance_on_lines': float(lum[lines & m].mean()),
                          'mean_luminance_off_lines': float(lum[~lines & m].mean())}
    pol = 1 if evidence['light']['largest_component_fraction'] >= evidence['dark']['largest_component_fraction'] else -1
    return pol, evidence


def detect_strip(lum, axis=0, threshold=0.8, min_width_fraction=0.08):
    """Find a broad band running fully along `axis` (0: vertical band = columns).

    Persistent edges (the signed gradient keeps its sign along the whole band) bound it.
    Returns (start, end) indices in the source, end exclusive and possibly > size (wrap),
    and the per-index persistence profile. None when no band is found.
    """
    a = lum if axis == 0 else lum.T
    g = ndi.gaussian_filter(a, 1.0, order=(0, 1), mode='wrap')
    # An architectural band edge keeps its sign over the WHOLE length: score each quarter
    # separately and keep the weakest (random joint alignments fail in some quarter).
    blocks = np.array_split(g, 4, axis=0)
    means = np.stack([b.mean(0) for b in blocks])
    same_sign = np.all(means > 0, 0) | np.all(means < 0, 0)
    persistence = np.min(np.abs(means) / (np.stack([np.abs(b).mean(0) for b in blocks]) + 1e-6), 0)
    persistence = np.where(same_sign, persistence, 0.0)
    n = a.shape[1]
    strong = np.flatnonzero(persistence > threshold)
    if strong.size < 2:
        return None, persistence
    # Cluster persistent edge columns (cyclic), then take the widest gap-free span between
    # the first and last clusters whose interior has its own (strip) statistics.
    clusters = []
    for c in sorted(strong):
        if clusters and (c - clusters[-1][-1]) <= 3:
            clusters[-1].append(c)
        else:
            clusters.append([c])
    if len(clusters) > 1 and (clusters[0][0] + n - clusters[-1][-1]) <= 3:
        clusters[0] = [c - n for c in clusters[-1]] + clusters[0]
        clusters.pop()
    if len(clusters) < 2:
        return None, persistence
    best = None
    for i in range(len(clusters)):
        for j in range(i + 1, len(clusters)):
            start, end = clusters[i][0], clusters[j][-1] + 1
            width = end - start
            if width < min_width_fraction * n or width > 0.5 * n:
                continue
            score = sum(persistence[c % n] for c in clusters[i] + clusters[j]) / width ** 0.25
            if best is None or score > best[0]:
                best = (score, start, end)
    if best is None:
        return None, persistence
    return (int(best[1]), int(best[2])), persistence


def _periodic_labels(cells_tiled, h, w):
    """Labels of the centre tile of a 3x3 periodic tiling, unified across texture borders."""
    lab = cells_tiled
    centre = lab[h:2 * h, w:2 * w]
    parent = {}

    def find(x):
        while parent.setdefault(x, x) != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for dy, dx in ((0, w), (h, 0), (0, -w), (-h, 0)):
        other = lab[h + dy:2 * h + dy, w + dx:2 * w + dx]
        both = (centre > 0) & (other > 0)
        centre_ids = set(np.unique(centre).tolist())
        for a, b in set(zip(centre[both].tolist(), other[both].tolist())):
            if b in centre_ids and a != b:
                ra, rb = find(a), find(b)
                if ra != rb:
                    parent[max(ra, rb)] = min(ra, rb)
    out = np.zeros_like(centre)
    ids = {}
    for v in np.unique(centre[centre > 0]).tolist():
        root = find(v)
        ids.setdefault(root, len(ids) + 1)
        out[centre == v] = ids[root]
    return out


def segment_basins(lum, field_mask, polarity, fine, coarse, depth):
    """Periodic marker watershed: stones are basins, the joint network forms the ridges.

    lum is flooded from h-minima (depth `depth` luminance levels) of a coarse smoothing
    (sigma `coarse` px); boundaries follow the fine smoothing (sigma `fine` px). For a
    dark joint network (polarity -1) the luminance is inverted. 0 outside field_mask.
    """
    from skimage.segmentation import watershed
    from skimage.morphology import h_minima
    h, w = lum.shape
    elev = lum if polarity > 0 else -lum
    fine_l = np.tile(ndi.gaussian_filter(elev, fine, mode='wrap'), (3, 3))
    coarse_l = np.tile(ndi.gaussian_filter(elev, coarse, mode='wrap'), (3, 3))
    mask = np.tile(field_mask, (3, 3))
    markers, _ = ndi.label(h_minima(coarse_l, depth) & mask)
    labels = _periodic_labels(watershed(fine_l, markers, mask=mask), h, w)
    out = np.zeros_like(labels)
    for i, v in enumerate(np.unique(labels[labels > 0]).tolist(), 1):
        out[labels == v] = i
    return out


def periodic_edt(inside):
    """Euclidean distance to the nearest False pixel on a torus."""
    h, w = inside.shape
    p = max(h, w) // 4
    big = np.pad(inside, p, mode='wrap')
    return ndi.distance_transform_edt(big)[p:p + h, p:p + w].astype(np.float32)


@dataclass
class Structure:
    size: int
    polarity: int                 # +1: the joint network is lighter than the stones
    joint: np.ndarray             # 0..1 soft joint (mortar) mask at `size`
    labels: np.ndarray            # stone id at `size` (0 = joint or strip)
    strip: np.ndarray             # 0..1 broad border strip mask (feathered)
    strip_span: tuple | None      # strip columns in source texels (end exclusive, may wrap)
    interior: np.ndarray          # 0 at a stone's boundary .. 1 at its core
    edge_band: np.ndarray         # 1 within a few source texels of a stone boundary
    distance: np.ndarray          # distance to the stone boundary, in `size` pixels
    low: np.ndarray               # source low frequencies (HxWx3) at `size`
    source_up: np.ndarray         # periodic Lanczos upscale of the source (HxWx3)
    stats: dict = field(default_factory=dict)


def analyse(source, size=2048, work=512, joint_sigma_texels=0.75, low_sigma_texels=1.5,
            strip=None, fine_texels=0.75, coarse_texels=2.0, basin_depth=14.0, joint_reach_texels=3.0):
    """Structural guidance for a square tiling source texture (RGB PIL image or array).

    Scales are in SOURCE texels. `joint_sigma_texels` decides the joint polarity; stones are
    watershed basins (`fine_texels`, `coarse_texels`, `basin_depth`, see segment_basins);
    `low_sigma_texels` splits LOW (placement, joints) from HIGH (grain, wear) frequencies;
    `strip` overrides the detected (start, end) source-column span; False disables it.
    """
    src = np.asarray(source.convert('RGB') if hasattr(source, 'convert') else source, dtype=np.float32)
    n = src.shape[0]
    if src.shape[0] != src.shape[1] or size < n or work < n:
        raise ValueError('square source, and size/work must not shrink it')
    lum_src = luminance(src)
    if strip is None:
        span, persistence = detect_strip(lum_src)
    else:
        span, persistence = (strip or None), None
    k = work / n
    lum = periodic_resize(lum_src, work)
    col = (np.arange(work) + 0.5) / k  # source column of each work column
    strip_work = np.zeros(work, np.float32)
    if span:
        start, end = span
        c = col[None, :]
        inside = ((c - start) % n) < (end - start)
        strip_work = np.broadcast_to(inside, (work, work)).astype(np.float32)[0]
    strip_mask_work = np.broadcast_to(strip_work[None, :], (work, work)) > 0.5
    field_mask = ~strip_mask_work
    pol, evidence = joint_polarity(lum, joint_sigma_texels * k * 2, field_mask)
    labels_work = segment_basins(lum, field_mask, pol, fine_texels * k, coarse_texels * k, basin_depth)
    # Measured joint (mortar) mask: pixels near a cell boundary that are lighter (polarity)
    # than their own cell's median, scaled by that cell's spread.
    fine_l = ndi.gaussian_filter(lum, fine_texels * k, mode='wrap')
    ids = np.arange(int(labels_work.max()) + 1)
    med = np.asarray(ndi.median(fine_l, labels_work, index=ids), np.float32)
    spread = np.asarray(ndi.standard_deviation(fine_l, labels_work, index=ids), np.float32)
    med[0], spread[0] = fine_l.mean(), fine_l.std()
    bnd = np.zeros(labels_work.shape, bool)
    for axis in (0, 1):
        bnd |= labels_work != np.roll(labels_work, 1, axis)
    near = np.clip(1 - periodic_edt(~bnd) / (joint_reach_texels * k), 0, 1)
    excess = pol * (fine_l - med[labels_work]) / np.maximum(spread[labels_work], 4)
    joint_work = np.clip(excess / 1.2, 0, 1) * near * field_mask
    # Up to the delivery size.
    up = size / work
    joint = np.clip(periodic_resize(joint_work, size, Image.Resampling.BICUBIC), 0, 1)
    labels = np.asarray(Image.fromarray(labels_work.astype(np.int32)).resize((size, size), Image.Resampling.NEAREST))
    strip_line = np.zeros(size, np.float32)
    if span:
        xs_src = (np.arange(size) + 0.5) * n / size
        strip_line = (((xs_src - span[0]) % n) < (span[1] - span[0])).astype(np.float32)
    feather = ndi.gaussian_filter1d(np.clip(strip_line, 0, 1), 0.5 * size / n, mode='wrap')
    strip_mask = np.broadcast_to(feather[None, :], (size, size)).astype(np.float32)
    stone = (labels > 0) & (joint < 0.5) & (strip_mask < 0.5)
    # Distance to the stone boundary (another label, the joint or the strip).
    boundary = np.zeros_like(stone)
    for axis in (0, 1):
        for shift in (1, -1):
            boundary |= labels != np.roll(labels, shift, axis)
    inside = stone & ~boundary
    distance = periodic_edt(inside)
    radius = np.zeros(int(labels.max()) + 1, np.float32)
    if labels.max():
        radius = ndi.maximum(distance, labels, index=np.arange(int(labels.max()) + 1)).astype(np.float32)
        radius[0] = 1
    interior = np.where(stone, distance / np.maximum(radius[labels], 1e-3), 0).astype(np.float32)
    edge_band = (stone & (distance < 1.25 * size / n)).astype(np.float32)
    source_up = periodic_resize(src, size)
    low = np.stack([ndi.gaussian_filter(source_up[..., c], low_sigma_texels * size / n, mode='wrap')
                    for c in range(3)], -1)
    areas = np.bincount(labels_work.ravel())[1:]
    stats = {'source_size': n, 'size': size, 'work': work,
             'joint_polarity': 'light' if pol > 0 else 'dark', 'polarity_evidence': evidence,
             'strip_span_source_columns': list(span) if span else None,
             'stones': int(labels_work.max()),
             'stone_area_source_texels_percentiles': (np.percentile(areas, [10, 50, 90]) / k / k).round(1).tolist()
             if areas.size else [],
             'joint_fraction': float((joint > 0.5).mean()), 'strip_fraction': float((strip_mask > 0.5).mean()),
             'stone_fraction': float(stone.mean())}
    if labels_work.max():
        ys, xs = np.indices(labels_work.shape)
        ext = []
        for i in range(1, int(labels_work.max()) + 1):
            m = labels_work == i
            # Periodic extent: unwrap by centring on the circular mean.
            def span_of(v):
                ang = v[m] * 2 * np.pi / work
                c = np.angle(np.exp(1j * ang).mean()) * work / (2 * np.pi)
                d = (v[m] - c + work / 2) % work - work / 2
                return d.max() - d.min() + 1
            ext.append((span_of(xs), span_of(ys)))
        ext = np.array(ext) / k
        stats['stone_width_height_median_texels'] = np.median(ext, 0).round(1).tolist()
        stats['stones_wider_than_tall_fraction'] = float((ext[:, 0] > ext[:, 1]).mean())
    return Structure(size, pol, joint.astype(np.float32), labels.astype(np.int32), strip_mask,
                     tuple(span) if span else None, interior, edge_band, distance, low, source_up, stats)


def stone_colour_reference(structure, image=None):
    """Per-stone mean RGB of `image` (default: the upscaled source); index 0 = joints/strip."""
    img = structure.source_up if image is None else np.asarray(image, dtype=np.float32)
    n = int(structure.labels.max()) + 1
    stone = structure.interior > 0
    lab = np.where(stone, structure.labels, 0)
    out = np.zeros((n, 3), np.float32)
    for c in range(3):
        out[:, c] = ndi.mean(img[..., c], lab, index=np.arange(n))
    return np.nan_to_num(out)


def preview(structure, seed=7):
    """False-colour structure view (own visualisation, not the texture): random colour per
    stone, white joints, blue strip, darker towards stone boundaries."""
    rng = np.random.default_rng(seed)
    pal = rng.uniform(60, 230, (int(structure.labels.max()) + 1, 3)).astype(np.float32)
    img = pal[structure.labels] * (0.55 + 0.45 * structure.interior[..., None])
    img = np.where((structure.labels == 0)[..., None], 40, img)
    img = img * (1 - structure.joint[..., None]) + 245 * structure.joint[..., None]
    img = img * (1 - structure.strip[..., None]) + np.array([40, 70, 200], np.float32) * structure.strip[..., None]
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
