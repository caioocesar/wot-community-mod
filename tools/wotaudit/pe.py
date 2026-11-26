"""Static, read-only PE inspection: machine, link time, imports, exports, risk flags.

Used to vet third-party renderer DLLs before anything is executed, and to check whether a
renderer's imports from the engine DLLs (Core.dll, Engine.dll, Render.dll) are actually
exported by this game's build.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path

MACHINES = {0x14C: "x86", 0x8664: "x64", 0xAA64: "arm64", 0x1C4: "arm"}

# Imports worth a human look in a graphics wrapper/renderer. Not proof of anything.
RISK_APIS = {
    "network": {"URLDownloadToFileA", "URLDownloadToFileW", "InternetOpenA", "InternetOpenW",
                "InternetOpenUrlA", "InternetOpenUrlW", "HttpSendRequestA", "HttpSendRequestW",
                "WinHttpOpen", "WinHttpSendRequest", "connect", "WSAStartup", "socket", "send", "recv"},
    "process-injection": {"CreateRemoteThread", "CreateRemoteThreadEx", "WriteProcessMemory",
                          "VirtualAllocEx", "NtWriteVirtualMemory", "QueueUserAPC", "SetWindowsHookExA",
                          "SetWindowsHookExW"},
    "persistence": {"RegSetValueExA", "RegSetValueExW", "RegCreateKeyExA", "RegCreateKeyExW",
                    "CreateServiceA", "CreateServiceW", "SHSetValueA", "SHSetValueW"},
    "process-launch": {"CreateProcessA", "CreateProcessW", "ShellExecuteA", "ShellExecuteW",
                       "ShellExecuteExA", "ShellExecuteExW", "WinExec"},
}


class NotPE(ValueError):
    pass


@dataclass
class PEInfo:
    path: str
    machine: str
    link_time_utc: str
    is_dll: bool
    imports: dict[str, list[str]] = field(default_factory=dict)
    exports: list[str] = field(default_factory=list)
    has_signature_blob: bool = False

    def risk_flags(self) -> dict[str, list[str]]:
        names = {n for funcs in self.imports.values() for n in funcs}
        return {k: sorted(names & v) for k, v in RISK_APIS.items() if names & v}


def _rva_to_offset(rva: int, sections: list[tuple[int, int, int, int]]) -> int:
    for vaddr, vsize, raw_ptr, raw_size in sections:
        if vaddr <= rva < vaddr + max(vsize, raw_size):
            return rva - vaddr + raw_ptr
    raise NotPE(f"RVA {rva:#x} outside sections")


def _cstr(data: bytes, off: int) -> str:
    end = data.index(b"\x00", off)
    return data[off:end].decode("latin-1")


def inspect(path: str | Path) -> PEInfo:
    data = Path(path).read_bytes()
    if data[:2] != b"MZ":
        raise NotPE("no MZ header")
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe:pe + 4] != b"PE\x00\x00":
        raise NotPE("no PE signature")
    machine, nsect, timestamp = struct.unpack_from("<HHI", data, pe + 4)
    opt_size, characteristics = struct.unpack_from("<HH", data, pe + 20)
    opt = pe + 24
    magic = struct.unpack_from("<H", data, opt)[0]
    dd = opt + (96 if magic == 0x10B else 112)  # data directories (PE32 / PE32+)
    ndirs = struct.unpack_from("<I", data, dd - 4)[0]
    dirs = [struct.unpack_from("<II", data, dd + 8 * i) for i in range(min(ndirs, 16))]
    sect_off = opt + opt_size
    sections = []
    for i in range(nsect):
        vsize, vaddr, raw_size, raw_ptr = struct.unpack_from("<IIII", data, sect_off + 40 * i + 8)
        sections.append((vaddr, vsize, raw_ptr, raw_size))
    info = PEInfo(str(path), MACHINES.get(machine, hex(machine)),
                  datetime.fromtimestamp(timestamp, tz=timezone.utc).isoformat(),
                  bool(characteristics & 0x2000))
    # Exports
    if len(dirs) > 0 and dirs[0][0]:
        e = _rva_to_offset(dirs[0][0], sections)
        # IMAGE_EXPORT_DIRECTORY: NumberOfNames at +24, AddressOfNames at +32
        n_names = struct.unpack_from("<I", data, e + 24)[0]
        names_rva = struct.unpack_from("<I", data, e + 32)[0]
        if n_names:
            names_off = _rva_to_offset(names_rva, sections)
            for i in range(n_names):
                rva = struct.unpack_from("<I", data, names_off + 4 * i)[0]
                info.exports.append(_cstr(data, _rva_to_offset(rva, sections)))
    # Imports
    if len(dirs) > 1 and dirs[1][0]:
        off = _rva_to_offset(dirs[1][0], sections)
        ptr_size = 4 if magic == 0x10B else 8
        ordinal_flag = 1 << (8 * ptr_size - 1)
        while True:
            oft, _, _, name_rva, ft = struct.unpack_from("<IIIII", data, off)
            if not name_rva:
                break
            dll = _cstr(data, _rva_to_offset(name_rva, sections))
            thunk = _rva_to_offset(oft or ft, sections)
            funcs = []
            while True:
                val = struct.unpack_from("<I" if ptr_size == 4 else "<Q", data, thunk)[0]
                if not val:
                    break
                funcs.append(f"#{val & 0xFFFF}" if val & ordinal_flag
                             else _cstr(data, _rva_to_offset(val & 0x7FFFFFFF, sections) + 2))
                thunk += ptr_size
            info.imports[dll] = funcs
            off += 20
    # Authenticode blob present? (security directory; validity is checked separately)
    info.has_signature_blob = len(dirs) > 4 and dirs[4][0] != 0 and dirs[4][1] != 0
    return info


def missing_imports(dll: PEInfo, providers: dict[str, PEInfo]) -> dict[str, list[str]]:
    """Imports of `dll` from the given provider DLLs (by lower-case file name) that they do not export."""
    out = {}
    for name, funcs in dll.imports.items():
        prov = providers.get(name.lower())
        if prov is None:
            continue
        exported = set(prov.exports)
        miss = [f for f in funcs if not f.startswith("#") and f not in exported]
        if miss:
            out[name] = miss
    return out
