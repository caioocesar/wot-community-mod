"""Renderer profiles for the working copy (e.g. GOG wrapper, dgVoodoo2 D3D11/D3D12, DX11 renderer).

A profile is a JSON spec kept in the repository:

    {
      "description": "...",
      "files": [{"from": "{CACHE}/downloads/.../DDraw.dll", "to": "System/ddraw.dll"}],
      "conf": {"System/dgVoodoo.conf": {"General": {"OutputAPI": "d3d11_fl11_0"}}},
      "ini":  {"Engine.Engine": {"GameRenderDevice": "D3DDrv.D3DRenderDevice"}}
    }

``{CACHE}`` in a ``from`` path expands to ``WOT_CACHE_DIR`` (see ``wotpaths``); third-party
binaries are downloaded there by you, never stored in the repository.

Applying a profile first reverts the previous one: overwritten files are restored from the
ORIGINAL installation (read-only source), added files are deleted. Profile state is kept in
<workcopy>/.wotlab-profile.json. Third-party binaries are only ever copied into the copy.
"""

from __future__ import annotations

import json
import shutil
from pathlib import Path

from .workcopy import ORIGINAL_ROOT, IniFile, WorkCopy

STATE_FILE = ".wotlab-profile.json"


def expand_source(raw: str) -> Path:
    """Expand the ``{CACHE}`` placeholder of a profile's ``from`` path."""
    from wotpaths import CACHE_DIR

    return Path(raw.replace("{CACHE}", CACHE_DIR.as_posix()))


def _state(wc: WorkCopy) -> dict:
    p = wc.path(STATE_FILE)
    return json.loads(p.read_text(encoding="utf-8")) if p.exists() else {"name": None, "overwritten": [], "added": []}


def revert(wc: WorkCopy, original_root: Path = ORIGINAL_ROOT) -> dict:
    """Undo the active profile's file changes (ini edits are left to the next profile)."""
    st = _state(wc)
    for rel in st["overwritten"]:
        shutil.copy2(original_root / rel, wc.path(*Path(rel).parts))
    for rel in st["added"]:
        target = wc.path(*Path(rel).parts)
        if target.exists():
            target.unlink()
    wc.path(STATE_FILE).write_text(json.dumps({"name": None, "overwritten": [], "added": []}), encoding="utf-8")
    return st


def apply(wc: WorkCopy, spec_path: Path, original_root: Path = ORIGINAL_ROOT) -> dict:
    spec = json.loads(Path(spec_path).read_text(encoding="utf-8-sig"))
    revert(wc, original_root)
    overwritten, added = [], []
    for item in spec.get("files", []):
        rel = item["to"]
        target = wc.path(*Path(rel).parts)
        (overwritten if (original_root / rel).exists() else added).append(rel)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(expand_source(item["from"]), target)
    for rel, sections in spec.get("conf", {}).items():
        conf = IniFile(wc.path(*Path(rel).parts))
        for section, keys in sections.items():
            for key, value in keys.items():
                conf.set(section, key, str(value))
        conf.save()
        if rel not in overwritten and rel not in added:
            (overwritten if (original_root / rel).exists() else added).append(rel)
    ini = wc.ini()
    for section, keys in spec.get("ini", {}).items():
        for key, value in keys.items():
            ini.set(section, key, str(value))
    ini.save()
    state = {"name": Path(spec_path).stem, "overwritten": overwritten, "added": added}
    wc.path(STATE_FILE).write_text(json.dumps(state, indent=2), encoding="utf-8")
    return state
