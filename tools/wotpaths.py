"""Where the tools find the game, their cache and optional third-party data.

Nothing here is machine specific: every location comes from an environment variable or a
default under the user's home directory.

    WOT_GAME_DIR    your own legitimate installation of The Wheel of Time (read-only; never modified)
    WOT_CACHE_DIR   working copy, build output, third-party downloads, evidence and any
                    game-derived output. Keep it OUTSIDE the repository.
    WOT_STRANDS_DIR optional: directory of externally generated strand-set data (see docs/limitations.md)

Run the tools with ``PYTHONPATH=tools`` (PowerShell: ``$env:PYTHONPATH = "tools"``).
"""

from __future__ import annotations

import os
from pathlib import Path

_HOME = Path.home()

GAME_DIR = Path(os.environ.get("WOT_GAME_DIR") or r"C:\GOG Games\The Wheel of Time")
CACHE_DIR = Path(os.environ.get("WOT_CACHE_DIR") or _HOME / "wot-community-mod-cache")
STRANDS_DIR = Path(os.environ.get("WOT_STRANDS_DIR") or CACHE_DIR / "strand-sets")

__all__ = ["GAME_DIR", "CACHE_DIR", "STRANDS_DIR"]
