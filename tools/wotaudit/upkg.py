"""Read-only reader for Unreal Engine 1 package files (.u, .utx, .uax, .wot, .usa, ...).

Covers what the audit needs: header, name/import/export tables, object paths, tagged
properties of simple types, and TextBuffer contents. Files are only ever opened with
mode "rb"; nothing in this module writes.

Format reference: the public UE1 package layout (tag 0x9E2A83C1, compact indices,
FileVersion 61-69). The Wheel of Time 333 packages are FileVersion 68, licensee 0.
"""

from __future__ import annotations

import io
import struct
import uuid
from dataclasses import dataclass, field
from pathlib import Path
from typing import BinaryIO

PACKAGE_TAG = 0x9E2A83C1

RF_HAS_STACK = 0x02000000

PROPERTY_TYPES = {
    1: "Byte", 2: "Int", 3: "Bool", 4: "Float", 5: "Object", 6: "Name", 7: "String",
    8: "Class", 9: "Array", 10: "Struct", 11: "Vector", 12: "Rotator", 13: "Str",
    14: "Map", 15: "FixedArray",
}
_SIZE_CODES = {0: 1, 1: 2, 2: 4, 3: 12, 4: 16}


class PackageError(ValueError):
    """The file is not a UE1 package or a table is malformed."""


def read_compact_index(stream: BinaryIO) -> int:
    """Read a UE1 compact index (1-5 bytes, sign in bit 7 of the first byte)."""
    first = stream.read(1)
    if not first:
        raise PackageError("unexpected end of data in compact index")
    b0 = first[0]
    negative = bool(b0 & 0x80)
    value = b0 & 0x3F
    if b0 & 0x40:
        shift = 6
        for _ in range(4):
            nxt = stream.read(1)
            if not nxt:
                raise PackageError("unexpected end of data in compact index")
            b = nxt[0]
            value |= (b & 0x7F) << shift
            shift += 7
            if not b & 0x80:
                break
    return -value if negative else value


def encode_compact_index(value: int) -> bytes:
    """Inverse of read_compact_index (used by tests and fixture builders)."""
    negative = value < 0
    v = abs(value)
    out = bytearray()
    b0 = v & 0x3F
    if negative:
        b0 |= 0x80
    v >>= 6
    if v:
        b0 |= 0x40
    out.append(b0)
    while v:
        b = v & 0x7F
        v >>= 7
        if v:
            b |= 0x80
        out.append(b)
    return bytes(out)


def _u32(stream: BinaryIO) -> int:
    data = stream.read(4)
    if len(data) != 4:
        raise PackageError("unexpected end of data")
    return struct.unpack("<I", data)[0]


def _i32(stream: BinaryIO) -> int:
    data = stream.read(4)
    if len(data) != 4:
        raise PackageError("unexpected end of data")
    return struct.unpack("<i", data)[0]


@dataclass
class Header:
    file_version: int
    licensee_version: int
    package_flags: int
    name_count: int
    name_offset: int
    export_count: int
    export_offset: int
    import_count: int
    import_offset: int
    guid: str | None = None
    generations: list[tuple[int, int]] = field(default_factory=list)


@dataclass
class ImportEntry:
    class_package: str
    class_name: str
    outer: int
    name: str


@dataclass
class ExportEntry:
    index: int  # 1-based object reference value
    class_ref: int
    super_ref: int
    outer: int
    name: str
    flags: int
    serial_size: int
    serial_offset: int


class Package:
    """Parsed tables of one package. Object data is read lazily from the file."""

    def __init__(self, path: str | Path):
        self.path = Path(path)
        self.size = self.path.stat().st_size
        with open(self.path, "rb") as f:
            self.header = self._read_header(f)
            self.names = self._read_names(f)
            self.imports = self._read_imports(f)
            self.exports = self._read_exports(f)

    # -- tables ---------------------------------------------------------------
    def _read_header(self, f: BinaryIO) -> Header:
        if _u32(f) != PACKAGE_TAG:
            raise PackageError(f"{self.path.name}: not an Unreal package (bad tag)")
        version_word = _u32(f)
        h = Header(
            file_version=version_word & 0xFFFF,
            licensee_version=version_word >> 16,
            package_flags=_u32(f),
            name_count=_u32(f), name_offset=_u32(f),
            export_count=_u32(f), export_offset=_u32(f),
            import_count=_u32(f), import_offset=_u32(f),
        )
        if h.file_version >= 68:
            h.guid = str(uuid.UUID(bytes_le=f.read(16)))
            gen_count = _u32(f)
            if gen_count > 4096:
                raise PackageError("implausible generation count")
            h.generations = [(_u32(f), _u32(f)) for _ in range(gen_count)]
        for count, offset in ((h.name_count, h.name_offset), (h.export_count, h.export_offset),
                              (h.import_count, h.import_offset)):
            if offset > self.size or count > self.size:
                raise PackageError(f"{self.path.name}: table outside file")
        return h

    def _read_names(self, f: BinaryIO) -> list[str]:
        f.seek(self.header.name_offset)
        names = []
        for _ in range(self.header.name_count):
            if self.header.file_version >= 64:
                length = read_compact_index(f)
                raw = f.read(length)
            else:
                buf = bytearray()
                while (c := f.read(1)) not in (b"", b"\x00"):
                    buf += c
                raw = bytes(buf)
            names.append(raw.rstrip(b"\x00").decode("latin-1"))
            _u32(f)  # object flags of the name
        return names

    def _name(self, index: int) -> str:
        if not 0 <= index < len(self.names):
            raise PackageError(f"name index {index} out of range")
        return self.names[index]

    def _read_imports(self, f: BinaryIO) -> list[ImportEntry]:
        f.seek(self.header.import_offset)
        out = []
        for _ in range(self.header.import_count):
            cpkg = self._name(read_compact_index(f))
            cname = self._name(read_compact_index(f))
            outer = _i32(f)
            name = self._name(read_compact_index(f))
            out.append(ImportEntry(cpkg, cname, outer, name))
        return out

    def _read_exports(self, f: BinaryIO) -> list[ExportEntry]:
        f.seek(self.header.export_offset)
        out = []
        for i in range(self.header.export_count):
            class_ref = read_compact_index(f)
            super_ref = read_compact_index(f)
            outer = _i32(f)
            name = self._name(read_compact_index(f))
            flags = _u32(f)
            size = read_compact_index(f)
            offset = read_compact_index(f) if size > 0 else 0
            out.append(ExportEntry(i + 1, class_ref, super_ref, outer, name, flags, size, offset))
        return out

    # -- object references ------------------------------------------------------
    def ref_name(self, ref: int) -> str | None:
        if ref == 0:
            return None
        if ref < 0:
            return self.imports[-ref - 1].name
        return self.exports[ref - 1].name

    def ref_path(self, ref: int) -> str | None:
        """Dotted path of an object reference, e.g. ``WOT.AngrealProjectile``."""
        parts = []
        guard = 0
        while ref != 0 and guard < 64:
            if ref < 0:
                imp = self.imports[-ref - 1]
                parts.append(imp.name)
                ref = imp.outer
            else:
                exp = self.exports[ref - 1]
                parts.append(exp.name)
                ref = exp.outer
            guard += 1
        if not parts:
            return None
        return ".".join(reversed(parts))

    def export_class_name(self, exp: ExportEntry) -> str:
        """Class of an export; UE1 uses class ref 0 for UClass objects."""
        return self.ref_name(exp.class_ref) or "Class"

    @staticmethod
    def is_null_export(exp: ExportEntry) -> bool:
        """Empty export slot (name None, no data) — e.g. 294 of them in WoT's Angreal.u."""
        return exp.name == "None" and exp.serial_size == 0 and exp.class_ref == 0

    def live_exports(self) -> list[ExportEntry]:
        return [e for e in self.exports if not self.is_null_export(e)]

    def classes(self) -> list[dict]:
        """Classes defined in this package with their superclass path."""
        out = []
        for exp in self.live_exports():
            if exp.class_ref == 0:
                out.append({"name": exp.name, "super": self.ref_path(exp.super_ref)})
        return out

    def members(self, class_name: str) -> dict[str, list[str]]:
        """Functions, states and properties whose outer is the given class."""
        target = next((e for e in self.live_exports() if e.class_ref == 0 and e.name == class_name), None)
        result: dict[str, list[str]] = {"functions": [], "states": [], "properties": []}
        if target is None:
            return result
        for exp in self.exports:
            if exp.outer != target.index:
                continue
            kind = self.export_class_name(exp)
            if kind == "Function":
                result["functions"].append(exp.name)
            elif kind == "State":
                result["states"].append(exp.name)
            elif kind.endswith("Property"):
                result["properties"].append(exp.name)
        return result

    def export_class_counts(self) -> dict[str, int]:
        counts: dict[str, int] = {}
        for exp in self.live_exports():
            k = self.export_class_name(exp)
            counts[k] = counts.get(k, 0) + 1
        return dict(sorted(counts.items(), key=lambda kv: (-kv[1], kv[0])))

    def imported_packages(self) -> list[str]:
        """Top-level packages this package depends on (imports with no outer)."""
        return sorted({imp.name for imp in self.imports if imp.outer == 0 and imp.class_name == "Package"})

    # -- object data ----------------------------------------------------------
    def read_export_data(self, exp: ExportEntry) -> bytes:
        with open(self.path, "rb") as f:
            f.seek(exp.serial_offset)
            return f.read(exp.serial_size)

    def read_properties(self, exp: ExportEntry, max_props: int = 512) -> tuple[dict, io.BytesIO]:
        """Parse the tagged property block at the start of an export.

        Returns (properties, stream positioned after the terminating ``None``).
        Values of simple types are decoded; others are kept as raw bytes.
        """
        stream = io.BytesIO(self.read_export_data(exp))
        if exp.flags & RF_HAS_STACK:
            node = read_compact_index(stream)
            read_compact_index(stream)  # state node
            stream.read(8)  # probe mask
            stream.read(4)  # latent action
            if node != 0:
                read_compact_index(stream)  # offset
        props: dict = {}
        for _ in range(max_props):
            name = self._name(read_compact_index(stream))
            if name == "None":
                break
            info = stream.read(1)[0]
            ptype = info & 0x0F
            size_code = (info >> 4) & 0x07
            is_array = bool(info & 0x80)
            struct_name = None
            if ptype == 10:
                struct_name = self._name(read_compact_index(stream))
            if size_code in _SIZE_CODES:
                size = _SIZE_CODES[size_code]
            elif size_code == 5:
                size = stream.read(1)[0]
            elif size_code == 6:
                size = struct.unpack("<H", stream.read(2))[0]
            else:
                size = _u32(stream)
            array_index = 0
            if is_array and ptype != 3:
                b = stream.read(1)[0]
                if b & 0x80 == 0:
                    array_index = b
                elif b & 0xC0 == 0x80:
                    array_index = ((b & 0x7F) << 8) | stream.read(1)[0]
                else:
                    rest = stream.read(3)
                    array_index = ((b & 0x3F) << 24) | (rest[0] << 16) | (rest[1] << 8) | rest[2]
            if ptype == 3:
                value: object = is_array
            else:
                raw = stream.read(size)
                value = self._decode_value(ptype, raw, struct_name)
            key = name if array_index == 0 else f"{name}[{array_index}]"
            props[key] = value
        return props, stream

    def _decode_value(self, ptype: int, raw: bytes, struct_name: str | None):
        try:
            if ptype == 1 and len(raw) == 1:
                return raw[0]
            if ptype == 2 and len(raw) == 4:
                return struct.unpack("<i", raw)[0]
            if ptype == 4 and len(raw) == 4:
                return round(struct.unpack("<f", raw)[0], 6)
            if ptype in (5, 8):
                return self.ref_path(read_compact_index(io.BytesIO(raw)))
            if ptype == 6:
                return self._name(read_compact_index(io.BytesIO(raw)))
            if ptype == 13:
                s = io.BytesIO(raw)
                length = read_compact_index(s)
                return s.read(length).rstrip(b"\x00").decode("latin-1")
            if ptype == 10 and struct_name in ("Vector", "Rotator") and len(raw) == 12:
                fmt = "<3f" if struct_name == "Vector" else "<3i"
                return list(struct.unpack(fmt, raw))
            if ptype == 10 and struct_name == "Color" and len(raw) == 4:
                return list(raw)
        except (PackageError, struct.error, IndexError):
            pass
        return {"type": PROPERTY_TYPES.get(ptype, ptype), "struct": struct_name, "bytes": len(raw)}

    def read_text_buffer(self, exp: ExportEntry) -> str:
        """Text of a TextBuffer export (e.g. a class's ScriptText)."""
        _, stream = self.read_properties(exp)
        _i32(stream)  # Pos
        _i32(stream)  # Top
        length = read_compact_index(stream)
        return stream.read(length).rstrip(b"\x00").decode("latin-1")

    def summary(self) -> dict:
        h = self.header
        return {
            "file_version": h.file_version,
            "licensee_version": h.licensee_version,
            "package_flags": h.package_flags,
            "guid": h.guid,
            "generations": len(h.generations),
            "names": h.name_count,
            "imports": h.import_count,
            "exports": h.export_count,
            "null_exports": sum(self.is_null_export(e) for e in self.exports),
        }


def is_package(path: str | Path) -> bool:
    try:
        with open(path, "rb") as f:
            data = f.read(4)
    except OSError:
        return False
    return len(data) == 4 and struct.unpack("<I", data)[0] == PACKAGE_TAG
