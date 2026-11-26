"""Baked HD texture cache for WoTD3D11Drv (Milestone 3.3, Track A3).

For every override ``<name>.png`` in a folder (normally the working copy's ``HDTextures``) this
writes ``<name>.dds`` with the complete mip chain, so the renderer no longer decodes the PNG and
builds mips at load time:

* colour (albedo) maps: BC7 (mode 6 only, see below) or RGBA8; mips with the renderer's
  gamma-correct 2x2 box filter (sRGB approximated by gamma 2.2, threshold rounding);
* normal maps (named by ``Normal=`` in a ``*.material.ini``): BC5 (x, y; the shader rebuilds z)
  or RGBA8; mips averaged linearly and renormalised, exactly like the renderer;
* roughness maps (``Roughness=``): BC4 (red channel) or RGBA8, linear mips.

The DDS records the PNG's size and last-write time (``Reserved1``: "WOTC", version 1, size,
FILETIME). The renderer uses a cache file only when both still match, so editing the PNG makes
the stale cache harmless. Formats are standard DXGI block formats (D3D11 feature level 10+
decodes them in hardware); the renderer also checks support at run time.

BC7 encoder: mode 6 only (one subset, RGBA 7-bit endpoints + p-bit, 4-bit indices): principal
axis fit, p-bit selection and one least-squares refinement. Simpler than a full BC7 search
(which also tries partitions) and lower quality on multi-coloured blocks; the measured error is
reported per file. Original code (stdlib + numpy + Pillow); no third-party encoder binaries.
"""

from __future__ import annotations

import configparser
import json
import os
import struct
from pathlib import Path

import numpy as np

DXGI_R8G8B8A8_UNORM = 28
DXGI_BC4_UNORM = 80
DXGI_BC5_UNORM = 83
DXGI_BC7_UNORM = 98
WOTC_MAGIC = 0x43544F57
FORMATS = {"rgba8": DXGI_R8G8B8A8_UNORM, "bc4": DXGI_BC4_UNORM, "bc5": DXGI_BC5_UNORM, "bc7": DXGI_BC7_UNORM}
BC7_WEIGHTS = np.array([0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64], np.int32)

# -- mips (mirror of WoTTextureJobs.cpp) ---------------------------------------------------------

_TO_LIN = np.power(np.arange(256, dtype=np.float32) / np.float32(255.0), np.float32(2.2)).astype(np.float32)
_THR = np.empty(256, np.float32)
_THR[0] = -1.0
_THR[1:] = np.power((np.arange(1, 256, dtype=np.float32) - np.float32(0.5)) / np.float32(255.0), np.float32(2.2))


def _quad(a: np.ndarray):
    """The four 2x2 samples of each output pixel (edge clamped for 1-wide images)."""
    h, w = a.shape[:2]
    y0 = np.minimum(2 * np.arange(max(h // 2, 1)), h - 1)
    y1 = np.minimum(y0 + 1, h - 1)
    x0 = np.minimum(2 * np.arange(max(w // 2, 1)), w - 1)
    x1 = np.minimum(x0 + 1, w - 1)
    return a[y0][:, x0], a[y0][:, x1], a[y1][:, x0], a[y1][:, x1]


def mip_gamma(rgba: np.ndarray) -> np.ndarray:
    p = _quad(rgba)
    out = np.empty(p[0].shape, np.uint8)
    for c in range(3):
        acc = ((_TO_LIN[p[0][..., c]] + _TO_LIN[p[1][..., c]]) + _TO_LIN[p[2][..., c]]) + _TO_LIN[p[3][..., c]]
        acc = (acc / np.float32(4.0)).astype(np.float32)
        out[..., c] = (np.searchsorted(_THR, acc, side="right") - 1).astype(np.uint8)
    alpha = (p[0][..., 3].astype(np.float32) + p[1][..., 3] + p[2][..., 3] + p[3][..., 3]) / np.float32(4.0)
    out[..., 3] = np.clip((alpha + np.float32(0.5)).astype(np.int32), 0, 255)
    return out


def mip_linear(rgba: np.ndarray, normal: bool) -> np.ndarray:
    p = _quad(rgba)
    acc = (p[0].astype(np.float32) + p[1] + p[2] + p[3]) / np.float32(4.0)
    if normal:
        v = acc[..., :3] / np.float32(127.5) - np.float32(1.0)
        l2 = (v * v).sum(-1, keepdims=True)
        inv = np.where(l2 > 1e-8, 1.0 / np.sqrt(np.maximum(l2, 1e-30)), 0.0).astype(np.float32)
        acc[..., :3] = (v * inv + np.float32(1.0)) * np.float32(127.5)
    return np.clip((acc + np.float32(0.5)).astype(np.int32), 0, 255).astype(np.uint8)


def mip_chain(rgba: np.ndarray, kind: str) -> list[np.ndarray]:
    chain = [rgba]
    while chain[-1].shape[0] > 1 or chain[-1].shape[1] > 1:
        chain.append(mip_gamma(chain[-1]) if kind == "albedo" else mip_linear(chain[-1], kind == "normal"))
    return chain


# -- block helpers ---------------------------------------------------------------------------------

def _blocks(img: np.ndarray) -> np.ndarray:
    """(h, w, c) -> (nblocks, 16, c), 4x4 blocks in raster order, edges replicated."""
    h, w = img.shape[:2]
    bh, bw = max((h + 3) // 4, 1), max((w + 3) // 4, 1)
    ys = np.minimum(np.arange(bh * 4), h - 1)
    xs = np.minimum(np.arange(bw * 4), w - 1)
    pad = img[ys][:, xs]
    c = img.shape[2]
    return pad.reshape(bh, 4, bw, 4, c).transpose(0, 2, 1, 3, 4).reshape(bh * bw, 16, c)


def _unblocks(blocks: np.ndarray, h: int, w: int) -> np.ndarray:
    bh, bw = max((h + 3) // 4, 1), max((w + 3) // 4, 1)
    c = blocks.shape[2]
    img = blocks.reshape(bh, bw, 4, 4, c).transpose(0, 2, 1, 3, 4).reshape(bh * 4, bw * 4, c)
    return img[:h, :w]


def _put(lo, hi, value, pos, bits):
    """OR `bits`-wide values into a 128-bit little-endian (lo, hi) pair at bit `pos`."""
    value = value.astype(np.uint64) & np.uint64((1 << bits) - 1)
    if pos >= 64:
        hi |= value << np.uint64(pos - 64)
    elif pos + bits <= 64:
        lo |= value << np.uint64(pos)
    else:
        lo |= value << np.uint64(pos)
        hi |= value >> np.uint64(64 - pos)


def _get(lo, hi, pos, bits):
    mask = np.uint64((1 << bits) - 1)
    if pos >= 64:
        return (hi >> np.uint64(pos - 64)) & mask
    if pos + bits <= 64:
        return (lo >> np.uint64(pos)) & mask
    return ((lo >> np.uint64(pos)) | (hi << np.uint64(64 - pos))) & mask


# -- BC7 mode 6 ------------------------------------------------------------------------------------

def _bc7_quantize(e: np.ndarray):
    """Endpoint (n, 4) float -> (q7 (n,4), pbit (n,)) minimising the endpoint's own error."""
    best_q, best_p, best_err = None, None, None
    for p in (0, 1):
        q = np.clip(np.rint((e - p) / 2.0), 0, 127)
        err = (((2 * q + p) - e) ** 2).sum(-1)
        if best_err is None:
            best_q, best_p, best_err = q, np.zeros(len(e), np.int64), err
        else:
            take = err < best_err
            best_q = np.where(take[:, None], q, best_q)
            best_p = np.where(take, 1, best_p)
            best_err = np.where(take, err, best_err)
    return best_q.astype(np.int32), best_p.astype(np.int32)


def _bc7_palette(q0, p0, q1, p1):
    e0 = (2 * q0 + p0[:, None]).astype(np.int32)
    e1 = (2 * q1 + p1[:, None]).astype(np.int32)
    w = BC7_WEIGHTS[None, :, None]
    return ((64 - w) * e0[:, None, :] + w * e1[:, None, :] + 32) >> 6   # (n, 16 weights, 4)


def _bc7_indices(px, pal):
    d = ((px[:, :, None, :].astype(np.int32) - pal[:, None, :, :]) ** 2).sum(-1)   # (n, 16 px, 16 w)
    idx = d.argmin(-1)
    err = np.take_along_axis(d, idx[..., None], -1)[..., 0].sum(-1)
    return idx.astype(np.int32), err


def encode_bc7(img: np.ndarray, chunk: int = 8192) -> bytes:
    blocks = _blocks(img)
    out = np.empty((len(blocks), 2), np.uint64)
    for s in range(0, len(blocks), chunk):
        px = blocks[s:s + chunk].astype(np.float64)
        n = len(px)
        mean = px.mean(1)
        cen = px - mean[:, None, :]
        cov = np.einsum("npi,npj->nij", cen, cen)
        axis = np.ones((n, 4)) / 2.0
        for _ in range(8):
            axis = np.einsum("nij,nj->ni", cov, axis)
            axis /= np.maximum(np.linalg.norm(axis, axis=1, keepdims=True), 1e-12)
        t = np.einsum("npi,ni->np", cen, axis)
        e0 = np.clip(mean + axis * t.min(1)[:, None], 0, 255)
        e1 = np.clip(mean + axis * t.max(1)[:, None], 0, 255)
        q0, p0 = _bc7_quantize(e0)
        q1, p1 = _bc7_quantize(e1)
        idx, err = _bc7_indices(px, _bc7_palette(q0, p0, q1, p1))
        # one least-squares refinement of the endpoints for the chosen weights
        w = BC7_WEIGHTS[idx] / 64.0                      # (n, 16)
        a = 1 - w
        aa, ab, bb = (a * a).sum(1), (a * w).sum(1), (w * w).sum(1)
        det = aa * bb - ab * ab
        ok = np.abs(det) > 1e-9
        safe = np.where(ok, det, 1.0)
        ax = np.einsum("np,npc->nc", a, px)
        bx = np.einsum("np,npc->nc", w, px)
        r0 = np.clip((bb[:, None] * ax - ab[:, None] * bx) / safe[:, None], 0, 255)
        r1 = np.clip((aa[:, None] * bx - ab[:, None] * ax) / safe[:, None], 0, 255)
        rq0, rp0 = _bc7_quantize(r0)
        rq1, rp1 = _bc7_quantize(r1)
        ridx, rerr = _bc7_indices(px, _bc7_palette(rq0, rp0, rq1, rp1))
        take = ok & (rerr < err)
        q0 = np.where(take[:, None], rq0, q0); q1 = np.where(take[:, None], rq1, q1)
        p0 = np.where(take, rp0, p0); p1 = np.where(take, rp1, p1)
        idx = np.where(take[:, None], ridx, idx)
        # anchor rule: the first index has an implicit 0 MSB
        swap = idx[:, 0] >= 8
        q0, q1 = np.where(swap[:, None], q1, q0), np.where(swap[:, None], q0, q1)
        p0, p1 = np.where(swap, p1, p0), np.where(swap, p0, p1)
        idx = np.where(swap[:, None], 15 - idx, idx)
        lo = np.zeros(n, np.uint64)
        hi = np.zeros(n, np.uint64)
        lo |= np.uint64(1 << 6)                           # mode 6
        pos = 7
        for c in range(4):
            _put(lo, hi, q0[:, c], pos, 7); pos += 7
            _put(lo, hi, q1[:, c], pos, 7); pos += 7
        _put(lo, hi, p0, pos, 1); pos += 1
        _put(lo, hi, p1, pos, 1); pos += 1
        _put(lo, hi, idx[:, 0], pos, 3); pos += 3
        for i in range(1, 16):
            _put(lo, hi, idx[:, i], pos, 4); pos += 4
        assert pos == 128
        out[s:s + n, 0] = lo
        out[s:s + n, 1] = hi
    return out.astype("<u8").tobytes()


def decode_bc7_mode6(data: bytes, h: int, w: int) -> np.ndarray:
    words = np.frombuffer(data, "<u8").reshape(-1, 2)
    lo, hi = words[:, 0].copy(), words[:, 1].copy()
    if not np.all((lo & np.uint64(0x7F)) == np.uint64(0x40)):
        raise ValueError("only BC7 mode 6 blocks are supported by this decoder")
    pos = 7
    q = np.zeros((len(lo), 2, 4), np.int32)
    for c in range(4):
        q[:, 0, c] = _get(lo, hi, pos, 7); pos += 7
        q[:, 1, c] = _get(lo, hi, pos, 7); pos += 7
    p0 = _get(lo, hi, pos, 1).astype(np.int32); pos += 1
    p1 = _get(lo, hi, pos, 1).astype(np.int32); pos += 1
    idx = np.zeros((len(lo), 16), np.int32)
    idx[:, 0] = _get(lo, hi, pos, 3); pos += 3
    for i in range(1, 16):
        idx[:, i] = _get(lo, hi, pos, 4); pos += 4
    pal = _bc7_palette(q[:, 0], p0, q[:, 1], p1)
    px = np.take_along_axis(pal, idx[..., None].repeat(4, -1), 1)
    return _unblocks(px.astype(np.uint8), h, w)


# -- BC4 / BC5 -------------------------------------------------------------------------------------

def _bc4_palette(r0, r1):
    i = np.arange(8)[None, :]
    a, b = r0[:, None].astype(np.int32), r1[:, None].astype(np.int32)
    interp8 = ((8 - i) * a + (i - 1) * b) // 7          # indices 2..7 -> (6a+b)/7 .. (a+6b)/7
    pal = np.where(i == 0, a, np.where(i == 1, b, interp8))
    return pal


def encode_bc4(channel: np.ndarray) -> bytes:
    """channel (h, w) uint8 -> BC4_UNORM blocks (8-value mode: r0 = max > r1 = min)."""
    blocks = _blocks(channel[..., None])[..., 0].astype(np.int32)   # (n, 16)
    hi_, lo_ = blocks.max(1), blocks.min(1)
    best = None
    # endpoints = the block's extremes, pulled in by up to 3 levels (the outermost palette
    # entries are often wasted on a single outlier); keep the lowest squared error
    for d0 in range(4):
        for d1 in range(4):
            r0 = np.maximum(hi_ - d0, lo_ + 1)
            r1 = np.minimum(lo_ + d1, r0 - 1)
            flat = hi_ == lo_
            r0 = np.where(flat, np.maximum(hi_, 1), r0)
            r1 = np.where(flat, r0 - 1, r1)
            pal = _bc4_palette(r0, r1)
            diff = np.abs(blocks[:, :, None] - pal[:, None, :])
            idx = diff.argmin(-1)
            err = (np.take_along_axis(diff, idx[..., None], -1)[..., 0] ** 2).sum(1)
            if best is None:
                best = [r0, r1, idx, err]
            else:
                take = err < best[3]
                best = [np.where(take, r0, best[0]), np.where(take, r1, best[1]),
                        np.where(take[:, None], idx, best[2]), np.where(take, err, best[3])]
    r0, r1, idx = best[0], best[1], best[2].astype(np.uint64)
    bits = np.zeros(len(blocks), np.uint64)
    for i in range(16):
        bits |= idx[:, i] << np.uint64(3 * i)
    out = np.zeros((len(blocks), 8), np.uint8)
    out[:, 0] = r0
    out[:, 1] = r1
    for k in range(6):
        out[:, 2 + k] = ((bits >> np.uint64(8 * k)) & np.uint64(0xFF)).astype(np.uint8)
    return out.tobytes()


def decode_bc4(data: bytes, h: int, w: int) -> np.ndarray:
    raw = np.frombuffer(data, np.uint8).reshape(-1, 8)
    r0, r1 = raw[:, 0].astype(np.int32), raw[:, 1].astype(np.int32)
    if np.any(r0 <= r1):
        raise ValueError("this decoder supports the 8-value BC4 mode only")
    bits = np.zeros(len(raw), np.uint64)
    for k in range(6):
        bits |= raw[:, 2 + k].astype(np.uint64) << np.uint64(8 * k)
    idx = np.stack([((bits >> np.uint64(3 * i)) & np.uint64(7)).astype(np.int64) for i in range(16)], 1)
    pal = _bc4_palette(r0, r1)
    px = np.take_along_axis(pal, idx, 1).astype(np.uint8)
    return _unblocks(px[..., None], h, w)[..., 0]


def encode_bc5(rgba: np.ndarray) -> bytes:
    a = np.frombuffer(encode_bc4(rgba[..., 0]), np.uint8).reshape(-1, 8)
    b = np.frombuffer(encode_bc4(rgba[..., 1]), np.uint8).reshape(-1, 8)
    return np.concatenate([a, b], 1).tobytes()


def decode_bc5(data: bytes, h: int, w: int) -> np.ndarray:
    raw = np.frombuffer(data, np.uint8).reshape(-1, 16)
    r = decode_bc4(raw[:, :8].tobytes(), h, w)
    g = decode_bc4(raw[:, 8:].tobytes(), h, w)
    return np.stack([r, g], -1)


# -- DDS -------------------------------------------------------------------------------------------

def filetime(path: Path) -> tuple[int, int]:
    """(size, FILETIME) as GetFileAttributesEx reports them on Windows."""
    st = os.stat(path)
    return st.st_size, st.st_mtime_ns // 100 + 116444736000000000


def _level_bytes(fmt: int, w: int, h: int) -> int:
    if fmt == DXGI_R8G8B8A8_UNORM:
        return w * h * 4
    bb = 8 if fmt == DXGI_BC4_UNORM else 16
    return max((w + 3) // 4, 1) * max((h + 3) // 4, 1) * bb


def write_dds(path: Path, levels: list[bytes], w: int, h: int, fmt: int, source: Path) -> None:
    size, ft = filetime(source)
    reserved = [WOTC_MAGIC, 1, size & 0xFFFFFFFF, size >> 32, ft & 0xFFFFFFFF, ft >> 32] + [0] * 5
    flags = 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000
    header = struct.pack("<4s7I11I", b"DDS ", 124, flags, h, w, len(levels[0]), 0, len(levels), *reserved)
    pixfmt = struct.pack("<8I", 32, 0x4, 0x30315844, 0, 0, 0, 0, 0)
    caps = struct.pack("<5I", 0x1000 | 0x400000 | 0x8, 0, 0, 0, 0)
    dx10 = struct.pack("<5I", fmt, 3, 0, 1, 0)
    tmp = path.with_suffix(".dds.tmp")
    with open(tmp, "wb") as f:
        f.write(header + pixfmt + caps + dx10)
        for lv in levels:
            f.write(lv)
    os.replace(tmp, path)


def read_dds(path: Path) -> dict:
    data = Path(path).read_bytes()
    magic, size, flags, h, w, _, _, mips = struct.unpack_from("<4s7I", data, 0)
    reserved = struct.unpack_from("<11I", data, 32)
    fourcc = struct.unpack_from("<I", data, 84)[0]
    if magic != b"DDS " or size != 124 or fourcc != 0x30315844:
        raise ValueError(f"{path}: not a DX10 DDS")
    fmt = struct.unpack_from("<5I", data, 128)[0]
    off = 148
    levels = []
    for i in range(mips):
        lw, lh = max(w >> i, 1), max(h >> i, 1)
        n = _level_bytes(fmt, lw, lh)
        levels.append(data[off:off + n])
        off += n
    if off != len(data):
        raise ValueError(f"{path}: size mismatch ({off} != {len(data)})")
    return {"width": w, "height": h, "format": fmt, "levels": levels, "reserved": reserved}


def decode_level(fmt: int, data: bytes, w: int, h: int) -> np.ndarray:
    if fmt == DXGI_R8G8B8A8_UNORM:
        return np.frombuffer(data, np.uint8).reshape(h, w, 4)
    if fmt == DXGI_BC7_UNORM:
        return decode_bc7_mode6(data, h, w)
    if fmt == DXGI_BC5_UNORM:
        return decode_bc5(data, h, w)
    if fmt == DXGI_BC4_UNORM:
        return decode_bc4(data, h, w)
    raise ValueError(f"format {fmt}")


def encode_level(fmt: int, img: np.ndarray) -> bytes:
    if fmt == DXGI_R8G8B8A8_UNORM:
        return np.ascontiguousarray(img).tobytes()
    if fmt == DXGI_BC7_UNORM:
        return encode_bc7(img)
    if fmt == DXGI_BC5_UNORM:
        return encode_bc5(img)
    if fmt == DXGI_BC4_UNORM:
        return encode_bc4(img[..., 0])
    raise ValueError(f"format {fmt}")


def psnr(a: np.ndarray, b: np.ndarray) -> float:
    mse = float(((a.astype(np.float64) - b.astype(np.float64)) ** 2).mean())
    return 99.0 if mse == 0 else 10 * np.log10(255.0 ** 2 / mse)


def bake(png: Path, kind: str, fmt_name: str) -> dict:
    """Write <png>.dds next to it; returns metrics (PSNR of mip 0 vs the RGBA8 mip)."""
    from PIL import Image
    import time
    t0 = time.perf_counter()
    rgba = np.asarray(Image.open(png).convert("RGBA"))
    h, w = rgba.shape[:2]
    if w & (w - 1) or h & (h - 1) or w > 4096 or h > 4096:
        raise ValueError(f"{png}: not a power-of-two size <= 4096")
    fmt = FORMATS[fmt_name]
    if fmt != DXGI_R8G8B8A8_UNORM and (w < 4 or h < 4):
        fmt = DXGI_R8G8B8A8_UNORM
    chain = mip_chain(rgba, kind)
    levels = [encode_level(fmt, lv) for lv in chain]
    dec0 = decode_level(fmt, levels[0], w, h)
    channels = {DXGI_BC5_UNORM: 2, DXGI_BC4_UNORM: 1}.get(fmt, 4)
    ref = chain[0][..., :channels] if channels > 1 else chain[0][..., 0]
    quality = psnr(ref, dec0 if channels != 1 else dec0)
    out = png.with_suffix(".dds")
    write_dds(out, levels, w, h, fmt, png)
    return {"png": str(png), "dds": str(out), "kind": kind, "format": {v: k for k, v in FORMATS.items()}[fmt],
            "size": [w, h], "mips": len(levels), "png_bytes": png.stat().st_size, "dds_bytes": out.stat().st_size,
            "mip0_psnr_db": round(quality, 2), "seconds": round(time.perf_counter() - t0, 2)}


def classify(folder: Path) -> dict[str, str]:
    """PNG file name (lower case) -> 'normal' | 'roughness' | 'albedo' from the descriptors."""
    kinds: dict[str, str] = {}
    for ini in folder.glob("*.material.ini"):
        cp = configparser.ConfigParser(inline_comment_prefixes=(";",), strict=False)
        cp.optionxform = str.lower
        text = ini.read_text(encoding="ascii", errors="replace")
        if not text.lstrip().startswith("["):
            text = "[Material]\n" + text
        cp.read_string(text)
        for section in cp.sections():
            for key, kind in (("normal", "normal"), ("roughness", "roughness")):
                if cp.has_option(section, key):
                    kinds[cp.get(section, key).strip().lower()] = kind
    return kinds


def bake_folder(folder: Path, albedo: str = "bc7", normal: str = "bc5", roughness: str = "bc4",
                only: list[str] | None = None) -> list[dict]:
    folder = Path(folder)
    kinds = classify(folder)
    report = []
    for png in sorted(folder.glob("*.png")):
        if only and png.name.lower() not in {o.lower() for o in only}:
            continue
        kind = kinds.get(png.name.lower(), "albedo")
        fmt = {"albedo": albedo, "normal": normal, "roughness": roughness}[kind]
        report.append(bake(png, kind, fmt))
    return report


def main(argv=None) -> int:
    import argparse
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("folder", type=Path)
    p.add_argument("--albedo", choices=["bc7", "rgba8"], default="bc7")
    p.add_argument("--normal", choices=["bc5", "rgba8"], default="bc5")
    p.add_argument("--roughness", choices=["bc4", "rgba8"], default="bc4")
    p.add_argument("--only", nargs="*")
    p.add_argument("--report", type=Path)
    a = p.parse_args(argv)
    rep = bake_folder(a.folder, a.albedo, a.normal, a.roughness, a.only)
    text = json.dumps(rep, indent=2)
    if a.report:
        a.report.write_text(text, encoding="utf-8")
    print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
