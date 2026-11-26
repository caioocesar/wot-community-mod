"""Builds tiny synthetic UE1 packages (FileVersion 68) for tests. No game data involved."""

from __future__ import annotations

import struct

from wotaudit.upkg import PACKAGE_TAG, encode_compact_index as ci


class PackageBuilder:
    def __init__(self, file_version: int = 68, licensee: int = 0):
        self.file_version = file_version
        self.licensee = licensee
        self.names: list[str] = ["None"]
        self.imports: list[tuple[str, str, int, str]] = []
        self.exports: list[dict] = []

    def name(self, s: str) -> int:
        if s not in self.names:
            self.names.append(s)
        return self.names.index(s)

    def add_import(self, class_package: str, class_name: str, outer: int, name: str) -> int:
        for n in (class_package, class_name, name):
            self.name(n)
        self.imports.append((class_package, class_name, outer, name))
        return -len(self.imports)

    def add_export(self, name: str, class_ref: int = 0, super_ref: int = 0, outer: int = 0,
                   flags: int = 0, data: bytes = b"") -> int:
        self.name(name)
        self.exports.append({"name": name, "class": class_ref, "super": super_ref,
                             "outer": outer, "flags": flags, "data": data})
        return len(self.exports)

    # -- object data helpers -----------------------------------------------------
    def prop(self, name: str, ptype: int, value: bytes, array_index: int = 0, bool_value: bool = False,
             struct_name: str | None = None) -> bytes:
        size_codes = {1: 0, 2: 1, 4: 2, 12: 3, 16: 4}
        if ptype == 3:
            info = 3 | (0x80 if bool_value else 0)
            return ci(self.name(name)) + bytes([info])
        if len(value) in size_codes:
            info, extra = ptype | (size_codes[len(value)] << 4), b""
        else:
            info, extra = ptype | (5 << 4), bytes([len(value)])
        out = ci(self.name(name))
        if array_index:
            info |= 0x80
        out += bytes([info])
        if struct_name:
            out += ci(self.name(struct_name))
        out += extra
        if array_index:
            out += bytes([array_index])
        return out + value

    def none(self) -> bytes:
        return ci(self.name("None"))

    @staticmethod
    def fstring(s: str) -> bytes:
        raw = s.encode("latin-1") + b"\x00"
        return ci(len(raw)) + raw

    # -- serialization ---------------------------------------------------------------
    def build(self) -> bytes:
        # v68+: GUID + one generation; older: heritage count/offset (+ one heritage GUID).
        modern = self.file_version >= 68
        header_size = 36 + (16 + 4 + 8 if modern else 8)
        body = bytearray()
        data_offsets = []
        for exp in self.exports:
            data_offsets.append(header_size + len(body))
            body += exp["data"]
        name_offset = header_size + len(body)
        names = bytearray()
        for n in self.names:
            raw = n.encode("latin-1") + b"\x00"
            # v64+ names are length-prefixed; older ones are only null-terminated.
            names += (ci(len(raw)) + raw if self.file_version >= 64 else raw) + struct.pack("<I", 0)
        import_offset = name_offset + len(names)
        imports = bytearray()
        for cpkg, cname, outer, name in self.imports:
            imports += ci(self.names.index(cpkg)) + ci(self.names.index(cname))
            imports += struct.pack("<i", outer) + ci(self.names.index(name))
        export_offset = import_offset + len(imports)
        exports = bytearray()
        for exp, off in zip(self.exports, data_offsets):
            exports += ci(exp["class"]) + ci(exp["super"]) + struct.pack("<i", exp["outer"])
            exports += ci(self.names.index(exp["name"])) + struct.pack("<I", exp["flags"])
            exports += ci(len(exp["data"]))
            if exp["data"]:
                exports += ci(off)
        header = struct.pack(
            "<IIIIIIIII", PACKAGE_TAG, self.file_version | (self.licensee << 16), 1,
            len(self.names), name_offset, len(self.exports), export_offset,
            len(self.imports), import_offset,
        )
        heritage_offset = export_offset + len(exports)
        if modern:
            header += b"\x11" * 16 + struct.pack("<I", 1) + struct.pack("<II", len(self.exports), len(self.names))
        else:
            header += struct.pack("<II", 1, heritage_offset)
        assert len(header) == header_size
        tail = b"" if modern else b"\x22" * 16  # one heritage GUID
        return header + bytes(body) + bytes(names) + bytes(imports) + bytes(exports) + tail
