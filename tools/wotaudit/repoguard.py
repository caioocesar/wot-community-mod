"""Pre-commit guard: refuse proprietary game content in the repository.

Checks every staged (or, with --all, tracked) file for Unreal package magic, PE/MZ
binaries, forbidden extensions, and size. Run: ``python -m wotaudit.repoguard``.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

from .upkg import is_package

FORBIDDEN_EXT = {
    ".exe", ".dll", ".ocx", ".u", ".wot", ".utx", ".uax", ".umx", ".usx", ".unr", ".usa",
    ".int", ".uc", ".mp3", ".wav", ".ogg", ".mov", ".avi", ".pcx", ".bmp", ".tga", ".dds",
    ".psk", ".psa", ".3d", ".t3d", ".blend", ".fbx", ".obj",
}
MAX_BYTES = 2 * 1024 * 1024
ALLOWED_PREFIXES = ("tests/fixtures/",)
# Our own UnrealScript: allowed only here, and only with the original-work header.
OWN_SCRIPT_PREFIXES = ("experiments/packages/", "mod/")
OWN_SCRIPT_HEADER = b"// Original work"


def problems_for(path: Path, rel: str) -> list[str]:
    out = []
    if rel.startswith(ALLOWED_PREFIXES):
        return out
    own_script = path.suffix.lower() == ".uc" and rel.startswith(OWN_SCRIPT_PREFIXES)
    if own_script:
        with open(path, "rb") as f:
            head = f.read(len(OWN_SCRIPT_HEADER) + 3)
            if head.startswith(b"\xef\xbb\xbf"):  # UTF-8 BOM
                head = head[3:]
            if not head.startswith(OWN_SCRIPT_HEADER):
                out.append("UnrealScript without the '// Original work' header")
    elif path.suffix.lower() in FORBIDDEN_EXT:
        out.append(f"forbidden extension {path.suffix}")
    if not path.is_file():
        return out
    if is_package(path):
        out.append("Unreal package (magic 0x9E2A83C1)")
    with open(path, "rb") as f:
        if f.read(2) == b"MZ":
            out.append("PE/MZ executable")
    if path.stat().st_size > MAX_BYTES:
        out.append(f"larger than {MAX_BYTES // 1024 // 1024} MB")
    return out


def _git_files(repo: Path, all_tracked: bool) -> list[str]:
    cmd = ["git", "ls-files"] if all_tracked else ["git", "diff", "--cached", "--name-only", "--diff-filter=ACMR"]
    res = subprocess.run(cmd, cwd=repo, capture_output=True, text=True, check=True)
    return [line for line in res.stdout.splitlines() if line]


def check(repo: Path, files: list[str]) -> list[str]:
    errors = []
    for rel in files:
        for p in problems_for(repo / rel, rel):
            errors.append(f"{rel}: {p}")
    return errors


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="repoguard", description=__doc__)
    ap.add_argument("--all", action="store_true", help="check all tracked files, not just staged")
    ap.add_argument("--repo", type=Path, default=Path.cwd())
    a = ap.parse_args(argv)
    errors = check(a.repo, _git_files(a.repo, a.all))
    for e in errors:
        print(f"repoguard: {e}", file=sys.stderr)
    if errors:
        print("repoguard: commit refused (see docs/LEGAL_CONSIDERATIONS.md)", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
