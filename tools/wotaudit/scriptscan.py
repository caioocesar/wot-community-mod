"""Structural scan of UnrealScript text embedded in packages (ScriptText TextBuffers).

Policy: the game's script source is proprietary. This module reduces it locally to
identifier-level metadata (class header, function names and modifiers, states, variable
names, replication lists). UE1 ScriptText carries no defaultproperties; those live in the
binary class object and are not read here. Full text is only ever written
by ``dump_scripts`` to a private directory outside the repository and the game install.
"""

from __future__ import annotations

import re
from pathlib import Path

from .upkg import Package

_COMMENT_LINE = re.compile(r"//[^\n]*")
_COMMENT_BLOCK = re.compile(r"/\*.*?\*/", re.S)
_STRING = re.compile(r'"(?:[^"\\\n]|\\.)*"')

_CLASS = re.compile(r"\bclass\s+(\w+)\s+(?:expands|extends)\s+([\w.]+)([^;]*);", re.I)
_FUNC_MODS = r"simulated|native(?:\s*\(\s*\d+\s*\))?|final|exec|static|singular|latent|iterator|private|protected|public|reliable|unreliable"
_FUNC = re.compile(
    rf"^[ \t]*((?:(?:{_FUNC_MODS})\s+)*)(function|event)\s+(?:(\w+)\s+)?(\w+)\s*\(",
    re.I | re.M,
)
_STATE = re.compile(r"^[ \t]*((?:auto|simulated|editable)\s+)*state\s*(?:\(\s*\))?\s+(\w+)", re.I | re.M)
_VAR = re.compile(r"^[ \t]*var\s*(\([^)]*\))?\s*([^;]+);", re.I | re.M)
_VAR_MODS = {"config", "globalconfig", "localized", "travel", "transient", "native", "const",
             "private", "editconst", "input", "export", "noexport", "globalconst"}
# Condition may span lines but never a ';' — a statement that does not match is skipped
# rather than swallowing the following code.
_REPL_STMT = re.compile(r"\b(reliable|unreliable)\s+if\s*\(([^;{}]*?)\)\s*([\w\s,]+);", re.I)
_IDENT = re.compile(r"[A-Za-z_]\w*")
_COND_TOKEN = re.compile(r"[A-Za-z_]\w*|==|!=|<=|>=|&&|\|\||[<>!()]")



def _strip(text: str) -> str:
    text = _COMMENT_BLOCK.sub(" ", text)
    text = _COMMENT_LINE.sub("", text)
    return _STRING.sub('""', text)


def _block(text: str, keyword: str) -> str | None:
    m = re.search(rf"\b{keyword}\s*\{{", text, re.I)
    if not m:
        return None
    depth, i = 1, m.end()
    while i < len(text) and depth:
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
        i += 1
    return text[m.end(): i - 1]


def scan_text(raw_text: str) -> dict:
    """Reduce one class's script text to identifier-level metadata."""
    text = _strip(raw_text)
    meta: dict = {"class": None, "super": None, "class_modifiers": [], "functions": [],
                  "states": [], "vars": [], "replication": [], "counts": {}}
    m = _CLASS.search(text)
    if m:
        meta["class"], meta["super"] = m.group(1), m.group(2)
        meta["class_modifiers"] = sorted({w.lower() for w in _IDENT.findall(m.group(3))})
    for fm in _FUNC.finditer(text):
        mods = sorted({re.sub(r"\s*\(.*", "", w).lower() for w in fm.group(1).split()})
        close = text.find(")", fm.end())
        params = " ".join(text[fm.end():close].split()) if close != -1 else ""
        meta["functions"].append({"name": fm.group(4), "kind": fm.group(2).lower(),
                                  "returns": fm.group(3), "modifiers": mods,
                                  "params": params})
    for sm in _STATE.finditer(text):
        mods = (sm.group(0).split("state")[0]).lower().split()
        meta["states"].append({"name": sm.group(2), "modifiers": sorted(set(mods))})
    for vm in _VAR.finditer(text):
        words = vm.group(2).replace(",", " , ").split()
        mods = [w.lower() for w in words if w.lower() in _VAR_MODS]
        rest = [w for w in words if w.lower() not in _VAR_MODS]
        if not rest:
            continue
        vtype = rest[0]
        for w in rest[1:]:
            if w == ",":
                continue
            n = re.sub(r"\[.*", "", w)
            dim = re.search(r"\[\s*(\w+)\s*\]", w)    # array size: a number or a constant's identifier
            if _IDENT.fullmatch(n):
                entry = {"name": n, "type": vtype, "modifiers": mods, "editable": vm.group(1) is not None}
                if dim:
                    entry["dim"] = dim.group(1)
                meta["vars"].append(entry)
    repl = _block(text, "replication")
    if repl:
        for rm in _REPL_STMT.finditer(repl):
            meta["replication"].append({
                "reliability": rm.group(1).lower(),
                "condition": " ".join(_COND_TOKEN.findall(rm.group(2))),
                "members": [w for w in _IDENT.findall(rm.group(3))],
            })
    lowered = text.lower()
    meta["counts"] = {
        "lines": raw_text.count("\n") + 1,
        "spawn_calls": len(re.findall(r"\bspawn\s*\(", lowered)),
        "netmode_checks": lowered.count("netmode"),
        "role_checks": len(re.findall(r"\brole\s*[<>=!]", lowered)),
        "servertravel": lowered.count("servertravel"),
    }
    return meta


def script_classes(pkg: Package) -> list[tuple[str, str]]:
    """(class name, script text) for every class in a package that has ScriptText."""
    out = []
    for exp in pkg.exports:
        if pkg.export_class_name(exp) == "TextBuffer" and exp.name == "ScriptText" and exp.outer > 0:
            owner = pkg.exports[exp.outer - 1]
            out.append((owner.name, pkg.read_text_buffer(exp)))
    return out


def scan_package(path: str | Path) -> dict:
    pkg = Package(path)
    classes = {}
    for name, text in script_classes(pkg):
        classes[name] = scan_text(text)
    return {"package": Path(path).stem, "classes": classes}


def dump_scripts(path: str | Path, out_dir: Path) -> int:
    """Write each class's script text to ``out_dir/<Package>/<Class>.uc``. Private use only."""
    pkg = Package(path)
    target = out_dir / Path(path).stem
    target.mkdir(parents=True, exist_ok=True)
    n = 0
    for name, text in script_classes(pkg):
        (target / f"{name}.uc").write_text(text, encoding="utf-8", newline="\n")
        n += 1
    return n


_DEFAULT_LINE = re.compile(r"^\s*([A-Za-z_]\w*(?:\(\d+\))?)\s*=\s*(.*?)\s*$")


def defaults_from_text(text: str) -> dict[str, str]:
    """Key/value pairs of a class's defaultproperties block (e.g. from `ucc batchexport`).

    Quoted text (descriptions, quotes, messages) is replaced by "<text>" so no prose is
    carried over; identifiers and numbers are kept as-is.
    """
    block = _block(text, "defaultproperties")
    out: dict[str, str] = {}
    if not block:
        return out
    for line in block.splitlines():
        m = _DEFAULT_LINE.match(line)
        if m:
            out[m.group(1)] = '"<text>"' if m.group(2).startswith('"') else m.group(2)
    return out
