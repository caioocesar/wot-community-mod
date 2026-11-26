"""Read-only C++ ABI facts from the game's DLLs: exported vftables and their slot order.

UE1 DLLs export every member of their classes, including the vftables (`??_7Class@@6B...@`).
Reading a vftable's slots and resolving each target to an exported name (or, for inherited
methods implemented in another DLL, to the import behind the local `jmp [__imp_x]` thunk) gives
the exact virtual-method order a replacement render device must reproduce. Only names and slot
indices are reported - no code.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass, field
from pathlib import Path


@dataclass
class Image:
    path: str
    base: int
    sections: list[tuple[str, int, int, int, int]]  # name, vaddr, vsize, raw_ptr, raw_size
    data: bytes
    exports: dict[str, int] = field(default_factory=dict)  # name -> RVA
    iat: dict[int, str] = field(default_factory=dict)  # RVA of IAT slot -> "dll!name"

    def off(self, rva: int) -> int | None:
        for _n, va, vs, rp, rs in self.sections:
            if va <= rva < va + max(vs, rs):
                return rva - va + rp
        return None

    def section_of(self, rva: int) -> str | None:
        for n, va, vs, _rp, rs in self.sections:
            if va <= rva < va + max(vs, rs):
                return n
        return None


def load(path: str | Path) -> Image:
    data = Path(path).read_bytes()
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    nsect = struct.unpack_from("<H", data, pe + 6)[0]
    opt_size = struct.unpack_from("<H", data, pe + 20)[0]
    opt = pe + 24
    if struct.unpack_from("<H", data, opt)[0] != 0x10B:
        raise ValueError("only PE32 images are supported")
    base = struct.unpack_from("<I", data, opt + 28)[0]
    dirs = [struct.unpack_from("<II", data, opt + 96 + 8 * i) for i in range(16)]
    secs = []
    for i in range(nsect):
        s = opt + opt_size + 40 * i
        name = data[s:s + 8].rstrip(b"\0").decode("latin-1")
        vsize, vaddr, raw_size, raw_ptr = struct.unpack_from("<IIII", data, s + 8)
        secs.append((name, vaddr, vsize, raw_ptr, raw_size))
    img = Image(str(path), base, secs, data)
    cstr = lambda o: data[o:data.index(b"\0", o)].decode("latin-1")  # noqa: E731
    if dirs[0][0]:
        e = img.off(dirs[0][0])
        n_funcs, n_names, funcs, names, ords = struct.unpack_from("<IIIII", data, e + 20)
        fo, no, oo = img.off(funcs), img.off(names), img.off(ords)
        for i in range(n_names):
            name = cstr(img.off(struct.unpack_from("<I", data, no + 4 * i)[0]))
            ordinal = struct.unpack_from("<H", data, oo + 2 * i)[0]
            img.exports[name] = struct.unpack_from("<I", data, fo + 4 * ordinal)[0]
    if dirs[1][0]:
        o = img.off(dirs[1][0])
        while True:
            oft, _t, _f, name_rva, ft = struct.unpack_from("<IIIII", data, o)
            if not name_rva:
                break
            dll = cstr(img.off(name_rva))
            t, k = img.off(oft or ft), 0
            while True:
                val = struct.unpack_from("<I", data, t + 4 * k)[0]
                if not val:
                    break
                fn = f"#{val & 0xFFFF}" if val & 0x80000000 else cstr(img.off(val) + 2)
                img.iat[ft + 4 * k] = f"{dll}!{fn}"
                k += 1
            o += 20
    return img


def resolve(img: Image, rva: int, by_rva: dict[int, list[str]]) -> str:
    if rva in by_rva:
        return sorted(by_rva[rva], key=len)[0]
    o = img.off(rva)
    if o is not None and img.data[o:o + 2] == b"\xff\x25":  # jmp dword ptr [__imp_x]
        slot = struct.unpack_from("<I", img.data, o + 2)[0] - img.base
        return img.iat.get(slot, f"thunk@{slot:#x}")
    return f"local@{rva:#x}"


def vtable(img: Image, symbol: str, max_slots: int = 200) -> list[str]:
    """Slot targets of an exported vftable, stopping at the first non-code pointer."""
    by_rva: dict[int, list[str]] = {}
    for n, r in img.exports.items():
        by_rva.setdefault(r, []).append(n)
    start = img.exports[symbol]
    o = img.off(start)
    slots = []
    for i in range(max_slots):
        va = struct.unpack_from("<I", img.data, o + 4 * i)[0]
        rva = va - img.base
        if img.section_of(rva) != ".text":
            break
        if i and start + 4 * i in by_rva:  # next exported symbol begins here
            break
        slots.append(resolve(img, rva, by_rva))
    return slots
