"""Shared helpers of the M4.6.1 capture scripts: run one solo listen session of a CoopTest plan with the owner's co-op
profile (invisible desktop, isolated working copy), pair its screenshots with the tags the plan logs, build
labelled sheets. Run the scripts with PYTHONPATH=<repo>/tools.

Tag lines written by mod/WoTCoop/Classes/CoopTest461.uc (and ChannelerInfo's m46weaves helpers):
    WOTMOD-COOP: m461 shot <tag> ...                  one screenshot
    WOTMOD-COOP: m461 cast <tag> shots <a> <b>        up to two screenshots a/b seconds later (0 = none)
    WOTMOD-COOP: m46weaves cast <tag> shots a b c     (M4.6 weave plan, three)
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import os
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
EV = (CACHE_DIR / 'evidence')
PRIVATE = (CACHE_DIR / 'private/m4_6_1')
CLASSES = {'saidin': 'WOTPawns.Forsaken', 'saidar': 'WOTPawns.AesSedai'}
STAGE = 'abc'


def run(label: str, plan: str, source: str, exit_after: int, extra: str = '', env_extra: dict | None = None,
        timeout: int = 150) -> Path | None:
    env = dict(os.environ, PYTHONPATH=str(REPO / 'tools'), **(env_extra or {}))
    cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', label, '--mode', 'listen', '--clients', '0',
           '--game', 'WoTCoop.CoopGame', '--server-packages', 'WoTCoop', '--host-class', CLASSES[source],
           '--extra', f'?CoopTest={plan}?TestPlayers=1?Source={source}' + ('' if '?Waves=' in extra else '?Waves=1') + extra,
           '--exit-after', str(exit_after), '--timeout', str(timeout), '--coop-profile']
    subprocess.run(cmd, cwd=REPO, capture_output=True, text=True, env=env)
    return latest(label)


def latest(label: str) -> Path | None:
    runs = sorted(EV.glob(f'*-{label}'))
    return runs[-1] if runs else None


def tags_of(log: str) -> list[str]:
    tags = []
    for line in log.splitlines():
        m = re.search(r'(?:m461|m46weaves) cast (\S+) shots ([\d.]+) ([\d.]+)(?: ([\d.]+))?', line)
        if m:
            for i, v in enumerate(m.groups()[1:]):
                if v is not None and float(v) > 0:
                    tags.append(f'{m.group(1)}-{STAGE[i]}')
            continue
        m = re.search(r'(?:m461|m46weaves) shot (\S+)', line)
        if m:
            tags.append(m.group(1))
    return tags


def pairs(run_dir: Path) -> dict[str, Path]:
    log = (run_dir / 'host.log').read_text(encoding='latin-1', errors='replace')
    shots = sorted(run_dir.glob('*.png'))
    tags = tags_of(log)
    if len(tags) != len(shots):
        print(run_dir.name, f'{len(shots)} shots for {len(tags)} tags - pairing by order up to the shorter list')
    return dict(zip(tags, shots))


def script_errors(run_dir: Path) -> int:
    log = (run_dir / 'host.log').read_text(encoding='latin-1', errors='replace')
    return len(re.findall(r'ScriptWarning|Accessed None|Script\w*Error|Infinite script recursion', log))


def sheet(items: list[tuple[str, Path]], path: Path, cols: int = 3, w: int = 640):
    h = w * 9 // 16
    rows = (len(items) + cols - 1) // cols
    img = Image.new('RGB', (cols * w, max(1, rows) * (h + 24)), (10, 10, 10))
    dr = ImageDraw.Draw(img)
    for i, (label, f) in enumerate(items):
        x, y = (i % cols) * w, (i // cols) * (h + 24)
        img.paste(Image.open(f).convert('RGB').resize((w, h), Image.LANCZOS), (x, y + 24))
        dr.text((x + 6, y + 6), label, fill=(235, 228, 215))
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, quality=88)
    return path


def side_by_side(left: Path, right: Path, labels: tuple[str, str], path: Path, w: int = 960):
    h = w * 9 // 16
    img = Image.new('RGB', (2 * w, h + 26), (10, 10, 10))
    dr = ImageDraw.Draw(img)
    for c, f in enumerate((left, right)):
        img.paste(Image.open(f).convert('RGB').resize((w, h), Image.LANCZOS), (c * w, 26))
        dr.text((c * w + 8, 7), labels[c], fill=(235, 228, 215))
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, quality=88)
    return path
