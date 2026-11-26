"""Read-only metadata inventory of a game installation.

Collects relative path, size, extension, category, SHA-256 (for identification-relevant
files), PE version/timestamp for executables, and UE1 package header data. No file
content is copied; the result is metadata only.
"""

from __future__ import annotations

import ctypes
import hashlib
import os
import struct
import sys
from datetime import datetime, timezone
from pathlib import Path

from .upkg import Package, PackageError, is_package

CATEGORIES = {
    ".exe": "executable", ".dll": "library", ".ocx": "library",
    ".u": "script-package", ".wot": "map", ".utx": "texture-package", ".uax": "sound-package",
    ".umx": "music-package", ".usa": "savegame", ".mp3": "music", ".mov": "movie",
    ".ini": "config", ".int": "localization", ".frt": "localization", ".det": "localization",
    ".itt": "localization", ".est": "localization", ".log": "log", ".htm": "documentation",
    ".html": "documentation", ".txt": "documentation", ".url": "link", ".lnk": "link",
    ".bmp": "image", ".ico": "image", ".bin": "data",
}
# Hash by default: anything that identifies the build. Large media is skipped unless asked.
HASH_CATEGORIES = {"executable", "library", "script-package", "map", "texture-package",
                   "sound-package", "music-package", "config", "localization"}
HASH_SIZE_LIMIT = 64 * 1024 * 1024


class UnsafeOutputPath(RuntimeError):
    """An output path would land inside the protected game installation."""


def ensure_safe_output(out_path: Path, protected_roots: list[Path]) -> Path:
    """Refuse to write anywhere inside a protected root (the original install)."""
    resolved = Path(os.path.abspath(out_path))
    for root in protected_roots:
        r = Path(os.path.abspath(root))
        if resolved == r or r in resolved.parents:
            raise UnsafeOutputPath(f"refusing to write inside protected path {r}: {resolved}")
    return resolved


def sha256_file(path: Path, chunk: int = 1 << 20) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while data := f.read(chunk):
            h.update(data)
    return h.hexdigest()


def pe_info(path: Path) -> dict | None:
    """PE machine type and link timestamp from the COFF header (pure read)."""
    try:
        with open(path, "rb") as f:
            if f.read(2) != b"MZ":
                return None
            f.seek(0x3C)
            pe_off = struct.unpack("<I", f.read(4))[0]
            f.seek(pe_off)
            if f.read(4) != b"PE\x00\x00":
                return None
            machine, _sections, timestamp = struct.unpack("<HHI", f.read(8))
    except (OSError, struct.error):
        return None
    return {
        "machine": {0x14C: "x86", 0x8664: "x64"}.get(machine, hex(machine)),
        "link_time_utc": datetime.fromtimestamp(timestamp, tz=timezone.utc).isoformat(),
    }


def file_version_info(path: Path) -> dict | None:
    """VS_VERSION_INFO strings via the Windows version API (read-only). None elsewhere."""
    if sys.platform != "win32":
        return None
    ver = ctypes.windll.version
    size = ver.GetFileVersionInfoSizeW(str(path), None)
    if not size:
        return None
    buf = ctypes.create_string_buffer(size)
    if not ver.GetFileVersionInfoW(str(path), 0, size, buf):
        return None
    result: dict = {}
    ptr, length = ctypes.c_void_p(), ctypes.c_uint()
    if ver.VerQueryValueW(buf, "\\", ctypes.byref(ptr), ctypes.byref(length)) and length.value >= 52:
        fixed = ctypes.string_at(ptr.value, length.value)
        ms, ls = struct.unpack_from("<II", fixed, 8)
        result["file_version"] = f"{ms >> 16}.{ms & 0xFFFF}.{ls >> 16}.{ls & 0xFFFF}"
    if ver.VerQueryValueW(buf, "\\VarFileInfo\\Translation", ctypes.byref(ptr), ctypes.byref(length)) and length.value >= 4:
        lang, cp = struct.unpack("<HH", ctypes.string_at(ptr.value, 4))
        for key in ("CompanyName", "FileDescription", "ProductName", "ProductVersion", "LegalCopyright", "OriginalFilename"):
            sub = f"\\StringFileInfo\\{lang:04x}{cp:04x}\\{key}"
            if ver.VerQueryValueW(buf, sub, ctypes.byref(ptr), ctypes.byref(length)) and length.value:
                result[key] = ctypes.wstring_at(ptr.value, length.value).rstrip("\x00")
    return result or None


def categorize(rel: Path) -> str:
    cat = CATEGORIES.get(rel.suffix.lower(), "other")
    if rel.parts and rel.parts[0].lower() == "__support":
        return "store-support"
    if rel.name.lower().startswith(("goggame", "goglog", "unins")):
        return "store-installer"
    return cat


def inventory(root: Path, hash_all: bool = False) -> dict:
    root = Path(root)
    files = []
    for dirpath, _dirs, filenames in os.walk(root):
        for fn in sorted(filenames):
            full = Path(dirpath) / fn
            rel = full.relative_to(root)
            st = full.stat()
            cat = categorize(rel)
            entry: dict = {
                "path": rel.as_posix(),
                "size": st.st_size,
                "ext": rel.suffix.lower(),
                "category": cat,
                "modified_utc": datetime.fromtimestamp(st.st_mtime, tz=timezone.utc).isoformat(),
            }
            if hash_all or (cat in HASH_CATEGORIES and st.st_size <= HASH_SIZE_LIMIT):
                entry["sha256"] = sha256_file(full)
            if cat in ("executable", "library"):
                entry["pe"] = pe_info(full)
                entry["version_info"] = file_version_info(full)
            if is_package(full):
                try:
                    entry["package"] = Package(full).summary()
                except (PackageError, IndexError, OSError) as exc:
                    entry["package"] = {"error": str(exc)}
            files.append(entry)
    files.sort(key=lambda e: e["path"].lower())
    totals: dict[str, dict] = {}
    for e in files:
        t = totals.setdefault(e["category"], {"files": 0, "bytes": 0})
        t["files"] += 1
        t["bytes"] += e["size"]
    return {
        "root": str(root),
        "generated_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "file_count": len(files),
        "total_bytes": sum(e["size"] for e in files),
        "totals_by_category": dict(sorted(totals.items())),
        "files": files,
    }


def compare_trees(original: Path, copy: Path) -> dict:
    """Compare two trees file by file (relative path, size, SHA-256 of every file)."""
    def index(root: Path) -> dict[str, tuple[int, str]]:
        out = {}
        for dirpath, _dirs, filenames in os.walk(root):
            for fn in filenames:
                full = Path(dirpath) / fn
                out[full.relative_to(root).as_posix()] = (full.stat().st_size, sha256_file(full))
        return out

    a, b = index(Path(original)), index(Path(copy))
    return {
        "files_original": len(a),
        "files_copy": len(b),
        "missing_in_copy": sorted(set(a) - set(b)),
        "extra_in_copy": sorted(set(b) - set(a)),
        "different": sorted(k for k in set(a) & set(b) if a[k] != b[k]),
    }
