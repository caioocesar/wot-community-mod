"""M4.1 D3 - frame-spike attribution from WoTD3D11Drv logs (no game files read; our own logs only).

    python spikes_m41.py <evidence-dir> [...]     # one row per frame above the threshold

For every renderer 'spike frame=' line it reports the interval, draw count and texture uploads, the
script events logged just before it (screenshots, wave spawns, weaves, phase changes) and a cause
label. 'shot' = a screenshot was requested in the same second (M3.3 measured 115-125 ms per shot).
The M4 'unexplained ~65 s' spike lines up with the test clients' final screenshot at ClientExitTick - 2.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

SPIKE = re.compile(r'WOTD3D11: spike frame=(\d+) interval=([\d.]+)ms .*draws=(\d+) .*uploads=(\d+)')
EVENTS = [
    ('shot', re.compile(r'screenshot requested')),
    ('wave-spawn', re.compile(r'wave \d+ spawned')),
    ('phase', re.compile(r'WOTMOD-COOP: phase ')),
    ('weave', re.compile(r'fire stream by|spirit ward by|cast ok by|shockwave by|bind by')),
    ('mashadar', re.compile(r'[Mm]ashadar')),
    ('fullscreen', re.compile(r'ToggleFullscreen|SetRes|fullscreen', re.I)),
    ('look', re.compile(r'WOTD3D11: look ')),
]


def analyse(log: Path, threshold=100.0, window=6) -> list[dict]:
    lines = log.read_text(encoding='latin-1', errors='replace').splitlines()
    rows = []
    for i, line in enumerate(lines):
        m = SPIKE.search(line)
        if not m or float(m.group(2)) < threshold:
            continue
        before = [l for l in lines[max(0, i - window):i] if 'fog on=' not in l]
        tags = sorted({name for name, pat in EVENTS for l in before if pat.search(l)})
        rows.append({'frame': int(m.group(1)), 'ms': float(m.group(2)), 'draws': int(m.group(3)),
                     'uploads': int(m.group(4)), 'events_before': tags,
                     'context': [l[:140] for l in before[-3:]]})
    return rows


def main(argv):
    out = {}
    for d in argv:
        for log in sorted(Path(d).glob('*.log')):
            if 'ucc' in log.name.lower() or 'server' in log.name.lower():
                continue
            rows = analyse(log)
            if rows:
                out[f'{Path(d).name}/{log.name}'] = rows
    print(json.dumps(out, indent=1))


if __name__ == '__main__':
    main(sys.argv[1:])
