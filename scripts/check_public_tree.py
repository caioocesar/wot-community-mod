"""Hygiene scan for the public tree: secrets, machine-specific paths, personal e-mail addresses, broken links.

    python scripts/check_public_tree.py [--root .]

Exit code 1 and a list of findings if anything is found. Stdlib only. Complements
`python -m wotaudit.repoguard --all` (proprietary content, binaries, size).
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

SKIP_DIRS = {".git", "__pycache__", ".pytest_cache", ".venv", "node_modules"}
TEXT_EXT = {".py", ".md", ".json", ".yml", ".yaml", ".toml", ".txt", ".cpp", ".h", ".c", ".uc", ".cjs", ".ini", ""}
SELF = Path(__file__).name

SECRETS = [
    ("GitHub token", re.compile(r"\bgh[pousr]_[A-Za-z0-9]{30,}\b")),
    ("AWS access key", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("Private key block", re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----")),
    ("Slack token", re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}\b")),
    ("Generic secret assignment", re.compile(r"""(?i)\b(?:api[_-]?key|secret|passwd|password|token)\b\s*[:=]\s*['"][A-Za-z0-9/+_\-]{20,}['"]""")),
]
MACHINE_PATHS = [
    ("Windows user profile path", re.compile(r"(?i)\b[A-Z]:[\\/]+Users[\\/]+(?!<|\{|%|\.\.\.)[A-Za-z0-9_.-]+")),
    ("Developer drive path", re.compile(r"(?i)\b[A-Z]:[\\/]+(?:GameDev|OpenSource|Games)\b")),
    ("Game install on a fixed drive", re.compile(r"(?i)\b[A-Z]:[\\/]+The Wheel of Time")),
    ("POSIX home path", re.compile(r"/(?:home|Users)/(?!<|\{|\.\.\.)[a-z][a-z0-9_.-]+/")),
]
EMAIL = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")
EMAIL_OK = re.compile(r"(?i)@(users\.noreply\.github\.com|example\.(com|org)|anthropic\.com)$")
LINK = re.compile(r"(?<!\!)\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")


def files(root: Path) -> list[Path]:
    try:
        out = subprocess.run(["git", "-C", str(root), "ls-files", "-z"], capture_output=True, check=True).stdout
        names = [n for n in out.decode("utf-8").split("\0") if n]
        return [root / n for n in names if (root / n).is_file()]
    except (OSError, subprocess.CalledProcessError):
        return [p for p in root.rglob("*") if p.is_file() and not (SKIP_DIRS & set(p.relative_to(root).parts))]


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", type=Path, default=Path.cwd())
    root = ap.parse_args(argv).root.resolve()
    findings: list[str] = []
    for p in files(root):
        rel = p.relative_to(root).as_posix()
        if p.name == SELF or p.suffix.lower() not in TEXT_EXT:
            continue
        try:
            text = p.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            findings.append(f"{rel}: not valid UTF-8 text")
            continue
        for lineno, line in enumerate(text.splitlines(), 1):
            for label, rx in SECRETS + MACHINE_PATHS:
                if rx.search(line):
                    findings.append(f"{rel}:{lineno}: {label}")
            for m in EMAIL.finditer(line):
                if not EMAIL_OK.search(m.group(0)):
                    findings.append(f"{rel}:{lineno}: e-mail address {m.group(0)!r}")
        if p.suffix.lower() == ".md":
            for lineno, line in enumerate(text.splitlines(), 1):
                for m in LINK.finditer(line):
                    target = m.group(1)
                    if re.match(r"(?i)(https?:|mailto:|#)", target):
                        continue
                    path_part = target.split("#", 1)[0]
                    if path_part and not (p.parent / path_part).resolve().exists():
                        findings.append(f"{rel}:{lineno}: broken link -> {target}")
    if findings:
        print("\n".join(sorted(set(findings))))
        print(f"\n{len(set(findings))} finding(s)")
        return 1
    print("public tree hygiene: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
