"""Same-size, in-place texture replacement inside a package of the working copy.

A UE1 Texture export is: tagged properties, then the mip array — per mip (FileVersion >= 63)
an int32 skip offset, a compact-index byte count, the P8 pixel bytes, USize, VSize (int32),
UBits, VBits (byte). Its Palette export is: properties, compact-index colour count, then
count x (R, G, B, A). Replacing pixels and palette with data of identical length keeps every
offset, name and the package GUID unchanged, so the package stays structurally valid.
"""

from __future__ import annotations

import io
import shutil
import struct
from dataclasses import dataclass
from pathlib import Path

from wotaudit.upkg import Package, PackageError, read_compact_index

from .workcopy import WorkCopy


@dataclass
class MipInfo:
    data_offset: int  # absolute file offset of the pixel bytes
    size: int
    usize: int
    vsize: int


@dataclass
class TextureLayout:
    name: str
    usize: int
    vsize: int
    fmt: int
    mips: list[MipInfo]
    palette_path: str | None
    palette_offset: int | None  # absolute offset of the first colour
    palette_count: int


def _find_export(pkg: Package, path: str):
    for e in pkg.exports:
        if pkg.ref_path(e.index) == path:
            return e
    raise PackageError(f"{path} not found in {pkg.path.name}")


def texture_layout(pkg: Package, path: str) -> TextureLayout:
    """Locate the mip and palette bytes of the texture at dotted path (without package name)."""
    exp = _find_export(pkg, path)
    if pkg.export_class_name(exp) != "Texture":
        raise PackageError(f"{path} is a {pkg.export_class_name(exp)}, not a plain Texture")
    props, stream = pkg.read_properties(exp)
    count = read_compact_index(stream)
    mips = []
    for _ in range(count):
        if pkg.header.file_version >= 63:
            stream.read(4)  # absolute offset just past this mip's data
        size = read_compact_index(stream)
        data_offset = exp.serial_offset + stream.tell()
        stream.seek(size, io.SEEK_CUR)
        usize, vsize = struct.unpack("<ii", stream.read(8))
        stream.read(2)  # UBits, VBits
        if usize * vsize != size:
            raise PackageError(f"{path}: mip {usize}x{vsize} has {size} bytes (not P8?)")
        mips.append(MipInfo(data_offset, size, usize, vsize))
    pal_path = props.get("Palette")
    pal_offset, pal_count = None, 0
    if isinstance(pal_path, str):
        pal = _find_export(pkg, pal_path)
        _, ps = pkg.read_properties(pal)
        pal_count = read_compact_index(ps)
        pal_offset = pal.serial_offset + ps.tell()
    return TextureLayout(path, props.get("USize", 0), props.get("VSize", 0), props.get("Format", 0),
                         mips, pal_path if isinstance(pal_path, str) else None, pal_offset, pal_count)


def quantize_mips(image_path: Path, layout: TextureLayout) -> tuple[list[bytes], bytes]:
    """Resize an image to every mip size and quantize all mips to one shared 256-colour palette."""
    from PIL import Image  # local import: Pillow is only needed for this tool

    src = Image.open(image_path).convert("RGB")
    top = src.resize((layout.usize, layout.vsize), Image.LANCZOS)
    paletted = top.quantize(colors=layout.palette_count or 256, method=Image.Quantize.MEDIANCUT)
    mips = []
    for mip in layout.mips:
        level = top.resize((mip.usize, mip.vsize), Image.LANCZOS).quantize(palette=paletted, dither=Image.Dither.NONE)
        mips.append(level.tobytes())
    rgb = paletted.getpalette()[: 3 * (layout.palette_count or 256)]
    rgb += [0] * (3 * (layout.palette_count or 256) - len(rgb))
    palette = b"".join(bytes((rgb[i], rgb[i + 1], rgb[i + 2], 0)) for i in range(0, len(rgb), 3))
    return mips, palette


def swap_texture(wc: WorkCopy, package_rel: str, texture_path: str, image: Path, backup_dir: Path) -> dict:
    """Overwrite one texture's mips and palette in a working-copy package; returns a report."""
    target = wc.path(*Path(package_rel).parts)
    pkg = Package(target)
    layout = texture_layout(pkg, texture_path)
    if layout.fmt != 0 or layout.palette_offset is None:
        raise PackageError(f"{texture_path}: only P8 textures with a palette are supported")
    mips, palette = quantize_mips(image, layout)
    for mip, data in zip(layout.mips, mips):
        if len(data) != mip.size:
            raise PackageError("size mismatch while quantizing")
    if len(palette) != 4 * layout.palette_count:
        raise PackageError("palette size mismatch")
    backup_dir.mkdir(parents=True, exist_ok=True)
    backup = backup_dir / target.name
    if not backup.exists():
        shutil.copy2(target, backup)
    with open(target, "r+b") as f:
        for mip, data in zip(layout.mips, mips):
            f.seek(mip.data_offset)
            f.write(data)
        f.seek(layout.palette_offset)
        f.write(palette)
    check = texture_layout(Package(target), texture_path)  # re-parse: structure must be unchanged
    return {"package": package_rel, "texture": texture_path, "size": f"{layout.usize}x{layout.vsize}",
            "mips": len(layout.mips), "palette": layout.palette_path, "colours": layout.palette_count,
            "bytes_written": sum(len(m) for m in mips) + len(palette), "reparsed_ok": check.mips == layout.mips,
            "backup": str(backup)}


def restore(wc: WorkCopy, package_rel: str, backup_dir: Path) -> None:
    target = wc.path(*Path(package_rel).parts)
    shutil.copy2(backup_dir / target.name, target)


MIP_PROBE_COLOURS = [(255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 255, 0), (255, 0, 255),
                     (0, 255, 255), (255, 255, 255), (128, 128, 128)]


def paint_mip_probe(wc: WorkCopy, package_rel: str, texture_path: str) -> list[str]:
    """Fill every mip level with its own solid colour (only for OUR test packages).

    Shows which mip a renderer actually samples: mip0 red, mip1 green, mip2 blue, mip3 yellow,
    mip4 magenta, mip5 cyan, mip6 white, then grey.
    """
    target = wc.path(*Path(package_rel).parts)
    pkg = Package(target)
    if not target.name.lower().startswith("wotmod"):
        raise PackageError("mip probes are only written into our own WoTMod* packages")
    layout = texture_layout(pkg, texture_path)
    palette = bytearray(4 * layout.palette_count)
    for i, (r, g, b) in enumerate(MIP_PROBE_COLOURS):
        palette[4 * (i + 1): 4 * (i + 2)] = bytes((r, g, b, 0))
    legend = []
    with open(target, "r+b") as f:
        for level, mip in enumerate(layout.mips):
            index = min(level, len(MIP_PROBE_COLOURS) - 1) + 1
            f.seek(mip.data_offset)
            f.write(bytes([index]) * mip.size)
            legend.append(f"mip{level} {mip.usize}x{mip.vsize} -> rgb{MIP_PROBE_COLOURS[index - 1]}")
        f.seek(layout.palette_offset)
        f.write(bytes(palette))
    return legend


def read_texture(package: Path, texture_path: str, mip: int = 0):
    """Decode one mip of a P8 texture to an RGB Pillow image (local analysis only; the result
    is derived from game content and must stay out of the repository)."""
    from PIL import Image

    pkg = Package(Path(package))
    lay = texture_layout(pkg, texture_path)
    m = lay.mips[mip]
    data = pkg.path.read_bytes()
    pixels = data[m.data_offset:m.data_offset + m.size]
    pal = data[lay.palette_offset:lay.palette_offset + 4 * lay.palette_count]
    img = Image.frombytes("P", (m.usize, m.vsize), pixels)
    img.putpalette([c for i in range(lay.palette_count) for c in pal[4 * i:4 * i + 3]])
    return img.convert("RGB")
