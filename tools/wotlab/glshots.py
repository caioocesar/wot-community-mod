"""Match wotgl32 periodic captures (ShotGLnnnn-HHMMSSmmm) to game time.

The 1999 OpenGlDrv cannot take screenshots, so the wotgl32 shim captures frames periodically and
stamps them with the local wall clock. Our benchmark game types log
`perf t=<tick> wall=<minute>:<second>.<ms>` once per game second (Level.Minute/Second/Millisecond,
also local wall clock), so a capture can be matched to the game tick of a scripted `shot`.
"""

from __future__ import annotations

import re
from pathlib import Path

SHOT_RE = re.compile(r"ShotGL\d+-(\d{2})(\d{2})(\d{2})(\d{3})\.png$")
PERF_RE = re.compile(r"perf t=(\d+) wall=(\d+):(\d+)\.(\d+)")


def _seconds_in_hour(minute: int, second: int, ms: int) -> float:
    return minute * 60 + second + ms / 1000.0


def captures(evidence: Path) -> list[tuple[float, Path]]:
    out = []
    for p in sorted(Path(evidence).glob("*ShotGL*.png")):
        m = SHOT_RE.search(p.name)
        if m:
            _h, mi, s, ms = map(int, m.groups())
            out.append((_seconds_in_hour(mi, s, ms), p))
    return out


def tick_times(markers: list[str]) -> dict[int, float]:
    """game tick -> wall-clock seconds within the hour, from perf lines."""
    res = {}
    for line in markers:
        m = PERF_RE.search(line)
        if m:
            t, mi, s, ms = map(int, m.groups())
            res[t] = _seconds_in_hour(mi, s, ms)
    return res


def capture_for_tick(evidence: Path, markers: list[str], tick: int, delay: float = 0.3) -> Path | None:
    """First capture taken at least `delay` s after the perf line of `tick` (hour wrap ignored)."""
    times = tick_times(markers)
    if tick not in times:
        return None
    want = times[tick] + delay
    later = [(t, p) for t, p in captures(evidence) if t >= want]
    return min(later)[1] if later else None
