"""Guarded access to the isolated working copy of the game.

Every write goes through WorkCopy, which refuses the original installation and any
directory that does not carry the marker file created by ``wotlab init``.
"""

from __future__ import annotations

from wotpaths import CACHE_DIR, GAME_DIR
import os
from pathlib import Path

ORIGINAL_ROOT = GAME_DIR
DEFAULT_WORKCOPY = (CACHE_DIR / 'workcopy')
MARKER = ".wotlab-workcopy"
INI_ENCODING = "latin-1"


class NotAWorkCopy(RuntimeError):
    pass


def _inside(path: Path, root: Path) -> bool:
    p, r = Path(os.path.abspath(path)), Path(os.path.abspath(root))
    return p == r or r in p.parents


class WorkCopy:
    def __init__(self, root: Path = DEFAULT_WORKCOPY, protected: tuple[Path, ...] = (ORIGINAL_ROOT,)):
        self.root = Path(os.path.abspath(root))
        for prot in protected:
            if _inside(self.root, prot):
                raise NotAWorkCopy(f"{self.root} is inside the protected original install {prot}")
        if not (self.root / MARKER).is_file():
            raise NotAWorkCopy(f"{self.root} has no {MARKER}; run `wotlab init` after verifying the copy")
        self.system = self.root / "System"

    @staticmethod
    def mark(root: Path, protected: tuple[Path, ...] = (ORIGINAL_ROOT,)) -> None:
        for prot in protected:
            if _inside(root, prot):
                raise NotAWorkCopy(f"refusing to mark the protected path {root}")
        (Path(root) / MARKER).write_text("WheelOfTimeMod isolated working copy\n", encoding="utf-8")

    def path(self, *parts: str) -> Path:
        p = self.root.joinpath(*parts)
        if not _inside(p, self.root):
            raise NotAWorkCopy(f"{p} escapes the working copy")
        return p

    def ini(self, name: str = "WoT.ini") -> "IniFile":
        return IniFile(self.path("System", name))


class IniFile:
    """Line-preserving editor for UE1 .ini files (repeated keys such as EditPackages allowed)."""

    def __init__(self, path: Path):
        self.path = Path(path)
        raw = self.path.read_bytes().decode(INI_ENCODING) if self.path.exists() else ""
        self.newline = "\r\n" if "\r\n" in raw or not raw else "\n"
        self.lines = raw.splitlines()

    def _section_bounds(self, section: str) -> tuple[int, int] | None:
        start = None
        for i, line in enumerate(self.lines):
            s = line.strip()
            if s.startswith("[") and s.endswith("]"):
                if start is not None:
                    return start, i
                if s[1:-1].lower() == section.lower():
                    start = i
        return (start, len(self.lines)) if start is not None else None

    def get_all(self, section: str, key: str) -> list[str]:
        b = self._section_bounds(section)
        if not b:
            return []
        out = []
        for line in self.lines[b[0] + 1: b[1]]:
            k, sep, v = line.partition("=")
            if sep and k.strip().lower() == key.lower():
                out.append(v)
        return out

    def get(self, section: str, key: str) -> str | None:
        values = self.get_all(section, key)
        return values[0] if values else None

    def set(self, section: str, key: str, value: str) -> None:
        """Set a single-valued key (replaces the first occurrence, or appends)."""
        b = self._section_bounds(section)
        if not b:
            if self.lines and self.lines[-1].strip():
                self.lines.append("")
            self.lines += [f"[{section}]", f"{key}={value}"]
            return
        for i in range(b[0] + 1, b[1]):
            k, sep, _ = self.lines[i].partition("=")
            if sep and k.strip().lower() == key.lower():
                self.lines[i] = f"{key}={value}"
                return
        self._insert_in_section(b, f"{key}={value}")

    def add_multi(self, section: str, key: str, value: str) -> bool:
        """Append a repeated key (e.g. EditPackages) after its last occurrence, if absent."""
        if any(v.strip().lower() == value.lower() for v in self.get_all(section, key)):
            return False
        b = self._section_bounds(section)
        if not b:
            self.set(section, key, value)
            return True
        last = None
        for i in range(b[0] + 1, b[1]):
            k, sep, _ = self.lines[i].partition("=")
            if sep and k.strip().lower() == key.lower():
                last = i
        if last is None:
            self._insert_in_section(b, f"{key}={value}")
        else:
            self.lines.insert(last + 1, f"{key}={value}")
        return True

    def remove_multi(self, section: str, key: str, value: str) -> bool:
        b = self._section_bounds(section)
        if not b:
            return False
        for i in range(b[0] + 1, b[1]):
            k, sep, v = self.lines[i].partition("=")
            if sep and k.strip().lower() == key.lower() and v.strip().lower() == value.lower():
                del self.lines[i]
                return True
        return False

    def _insert_in_section(self, bounds: tuple[int, int], line: str) -> None:
        end = bounds[1]
        while end - 1 > bounds[0] and not self.lines[end - 1].strip():
            end -= 1
        self.lines.insert(end, line)

    def save(self) -> None:
        self.path.write_bytes((self.newline.join(self.lines) + self.newline).encode(INI_ENCODING))
