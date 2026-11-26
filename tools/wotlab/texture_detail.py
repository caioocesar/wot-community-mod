"""Local structure-preserving material experiments; never an automatic art approval.

Pillow and numpy are existing optional dependencies (see ADR-014). No cloud calls.
The periodic filters avoid introducing a blend band or mirrored architectural features.
"""
from __future__ import annotations

import numpy as np
from PIL import Image


def periodic_lowpass(data, radius):
    """Gaussian low-pass on a torus; accepts HxW or HxWxC arrays."""
    a = np.asarray(data, dtype=np.float32)
    fy = np.fft.fftfreq(a.shape[0])[:, None]
    fx = np.fft.rfftfreq(a.shape[1])[None, :]
    kernel = np.exp(-2 * np.pi**2 * radius**2 * (fx*fx + fy*fy))
    if a.ndim == 3:
        kernel = kernel[..., None]
    return np.fft.irfft2(np.fft.rfft2(a, axes=(0, 1)) * kernel,
                         s=a.shape[:2], axes=(0, 1)).astype(np.float32)


def reconstruct(source, size=2048, seed=20261014, strength=4.0):
    """Method C: periodic multiscale mineral grain, masked away from source joints.

    This is procedural reconstruction, not recovered physical detail. Original colour,
    cracks and joints remain in the base. No stone boundaries are generated.
    """
    if size < max(source.size) or strength < 0 or strength > 16:
        raise ValueError('size must not shrink the source; strength must be in [0,16]')
    base = np.asarray(source.convert('RGB').resize((size, size), Image.Resampling.LANCZOS),
                      dtype=np.float32)
    grey = base.mean(2)
    # Joint/edge suppression from source-scale derivatives, rather than invented seams.
    smooth = periodic_lowpass(grey, size / source.width * 0.65)
    edge = np.hypot(np.roll(smooth, 1, 0)-np.roll(smooth, -1, 0),
                    np.roll(smooth, 1, 1)-np.roll(smooth, -1, 1))
    joint_level = min(float(np.percentile(grey, 18)), float(np.median(grey))-12)
    mask = np.clip((grey - joint_level) / 24, 0, 1)
    mask *= np.exp(-edge / 4)
    rng = np.random.default_rng(seed)
    noise = rng.standard_normal(grey.shape).astype(np.float32)
    # Band-limited grains: exclude both subpixel noise and low-frequency fake geometry.
    detail = periodic_lowpass(noise, 0.7) - periodic_lowpass(noise, 3.0)
    detail /= max(float(detail.std()), 1e-6)
    detail = np.clip(detail, -2.5, 2.5) * mask
    detail -= periodic_lowpass(detail, size / source.width * 2)
    return Image.fromarray(np.rint(np.clip(base + strength*detail[..., None], 0, 255)).astype('uint8'))


def metrics(source, candidate):
    from .retex import identity
    a = np.asarray(candidate.convert('RGB'), dtype=np.float32)
    small = candidate.resize(source.size, Image.Resampling.LANCZOS)
    b = np.asarray(small, dtype=np.float32)
    original = np.asarray(source.convert('RGB'), dtype=np.float32)
    gx = np.diff(original.mean(2), axis=1).ravel()
    gy = np.diff(b.mean(2), axis=1).ravel()
    correlation = float(np.corrcoef(gx, gy)[0, 1]) if gx.std() and gy.std() else 0.0
    edge_o = np.diff(original.mean(2),axis=0).ravel()
    edge_c = np.diff(b.mean(2),axis=0).ravel()
    correlation_y = float(np.corrcoef(edge_o,edge_c)[0,1]) if edge_o.std() and edge_c.std() else 0.0
    return {**identity(source, candidate), 'source_scale_mae': float(np.abs(original-b).mean()),
            'source_edge_correlation_x': correlation,
            'source_edge_correlation_y': correlation_y,
            'edge_jump_x': float(np.abs(a[:, 0]-a[:, -1]).mean()),
            'edge_jump_y': float(np.abs(a[0]-a[-1]).mean()),
            'interior_jump_x': float(np.abs(np.diff(a, axis=1)).mean()),
            'interior_jump_y': float(np.abs(np.diff(a, axis=0)).mean()),
            'visual_tiling_review': 'PENDING', 'art_approval': 'OWNER_ONLY'}


def repeat_sheet(image, count, tile_size=256):
    tile = image.resize((tile_size, tile_size), Image.Resampling.LANCZOS)
    sheet = Image.new('RGB', (count*tile_size, count*tile_size))
    for y in range(count):
        for x in range(count):
            sheet.paste(tile, (x*tile_size, y*tile_size))
    return sheet


def lock_low_frequencies(source, candidate, radius=12):
    """Correct broad colour/layout drift while retaining the candidate's resolved detail.

    Not a style approval: joints altered by a model still need visual rejection.
    """
    base = np.asarray(source.convert('RGB').resize(candidate.size, Image.Resampling.LANCZOS),
                      dtype=np.float32)
    generated = np.asarray(candidate.convert('RGB'), dtype=np.float32)
    correction = periodic_lowpass(base-generated, radius)
    return Image.fromarray(np.rint(np.clip(generated+correction,0,255)).astype('uint8'))
