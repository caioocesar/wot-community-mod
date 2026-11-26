"""wotaudit command line. All commands read the game install; outputs are refused inside it."""

from __future__ import annotations

from wotpaths import GAME_DIR
import argparse
import json
import sys
from pathlib import Path

from . import inventory as inv
from .report import write_inventory_markdown
from .scriptscan import defaults_from_text, dump_scripts, scan_package
from .upkg import Package, PackageError

DEFAULT_ROOT = GAME_DIR

TEXTURE_FORMATS = {0: "P8", 1: "RGBA7", 2: "RGB16", 3: "DXT1", 4: "RGB8", 5: "RGBA8"}
# Actor classes worth surfacing per map (environment, spawning, networking, AI).
MAP_INTEREST = ("PlayerStart", "SkyZoneInfo", "ZoneInfo", "WarpZoneInfo", "Light", "Trigger",
                "Dispatcher", "PawnFactory", "Teleporter", "Mover", "SpecialEvent", "Counter")


def _write_json(data, out: Path, root: Path) -> None:
    out = inv.ensure_safe_output(out, [root])
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {out}")


def cmd_inventory(a) -> int:
    data = inv.inventory(a.root, hash_all=a.hash_all)
    _write_json(data, a.json, a.root)
    return 0


def cmd_package(a) -> int:
    pkg = Package(a.file)
    out: dict = {"summary": pkg.summary(), "imported_packages": pkg.imported_packages()}
    if a.classes:
        out["classes"] = pkg.classes()
    if a.members:
        out["members"] = pkg.members(a.members)
    if a.counts:
        out["export_class_counts"] = pkg.export_class_counts()
    print(json.dumps(out, indent=2))
    return 0


def map_summary(path: Path) -> dict:
    pkg = Package(path)
    info: dict = {"map": path.stem, "size": path.stat().st_size}
    level_info = next((e for e in pkg.exports if pkg.export_class_name(e) == "LevelInfo"), None)
    if level_info is not None:
        props, _ = pkg.read_properties(level_info)
        for key in ("Title", "Author", "DefaultGameType", "MP3Filename", "IdealPlayerCount", "Song"):
            if key in props and not isinstance(props[key], dict):
                info[key] = props[key]
    counts = pkg.export_class_counts()
    info["actor_class_counts"] = {k: v for k, v in counts.items()
                                  if k not in ("Model", "Polys", "Brush", "TextBuffer", "Package")}
    info["interest"] = {k: counts.get(k, 0) for k in MAP_INTEREST}
    zones = []
    for e in pkg.exports:
        if pkg.export_class_name(e) in ("ZoneInfo", "SkyZoneInfo"):
            props, _ = pkg.read_properties(e)
            zones.append({"class": pkg.export_class_name(e),
                          **{k: v for k, v in props.items()
                             if k.startswith(("bFog", "Fog", "Ambient", "bWater", "bPain", "DamagePer",
                                              "ZoneName", "bKill", "SkyZone", "bTerrain", "ZoneGravity"))
                             and not isinstance(v, dict)}})
    info["zones"] = zones
    info["imported_packages"] = pkg.imported_packages()
    return info


def cmd_maps(a) -> int:
    maps = sorted((a.root / "Maps").glob("*.wot"))
    _write_json([map_summary(m) for m in maps], a.json, a.root)
    return 0


def texture_summary(path: Path) -> dict:
    pkg = Package(path)
    textures = []
    for e in pkg.exports:
        cls = pkg.export_class_name(e)
        if cls not in ("Texture", "FireTexture", "WaterTexture", "WaveTexture", "WetTexture",
                       "IceTexture", "FractalTexture", "ScriptedTexture"):
            continue
        try:
            props, _ = pkg.read_properties(e)
        except (PackageError, IndexError):
            props = {}
        textures.append({
            "class": cls,
            "usize": props.get("USize"), "vsize": props.get("VSize"),
            "format": TEXTURE_FORMATS.get(props.get("Format", 0), props.get("Format")),
            "masked": bool(props.get("bMasked", False)),
            "has_detail": "DetailTexture" in props,
        })
    dims: dict[str, int] = {}
    formats: dict[str, int] = {}
    classes: dict[str, int] = {}
    for t in textures:
        dims[f"{t['usize']}x{t['vsize']}"] = dims.get(f"{t['usize']}x{t['vsize']}", 0) + 1
        formats[str(t["format"])] = formats.get(str(t["format"]), 0) + 1
        classes[t["class"]] = classes.get(t["class"], 0) + 1
    biggest = max((t["usize"] or 0) * (t["vsize"] or 0) for t in textures) if textures else 0
    return {"package": path.stem, "size": path.stat().st_size, "textures": len(textures),
            "classes": classes, "formats": formats,
            "dimensions": dict(sorted(dims.items(), key=lambda kv: -kv[1])),
            "largest_pixels": biggest}


def cmd_textures(a) -> int:
    files = sorted((a.root / "Textures").glob("*.utx")) + sorted((a.root / "System").glob("*.u"))
    _write_json([texture_summary(f) for f in files], a.json, a.root)
    return 0


def cmd_classes(a) -> int:
    out = {}
    for f in sorted((a.root / "System").glob("*.u")):
        pkg = Package(f)
        out[f.stem] = {c["name"]: c["super"] for c in pkg.classes()}
    _write_json(out, a.json, a.root)
    return 0


def cmd_scan_scripts(a) -> int:
    out = {f.stem: scan_package(f)["classes"] for f in sorted((a.root / "System").glob("*.u"))}
    _write_json(out, a.json, a.root)
    return 0


def cmd_dump_scripts(a) -> int:
    out = inv.ensure_safe_output(a.out, [a.root, Path(__file__).resolve().parents[2]])
    total = sum(dump_scripts(f, out) for f in sorted((a.root / "System").glob("*.u")))
    print(f"dumped {total} classes to {out} (private, never commit or upload)")
    return 0


def cmd_report_inventory(a) -> int:
    write_inventory_markdown(a.json, inv.ensure_safe_output(a.md, [DEFAULT_ROOT]))
    print(f"wrote {a.md}")
    return 0


def cmd_verify_copy(a) -> int:
    result = inv.compare_trees(a.root, a.copy)
    ok = not (result["missing_in_copy"] or result["different"] or (result["extra_in_copy"] and not a.allow_extra))
    print(json.dumps({**result, "identical": ok}, indent=2))
    return 0 if ok else 1


def cmd_defaults(a) -> int:
    out = {}
    for cls in a.classes:
        hits = sorted(a.dir.rglob(f"{cls}.uc"))
        out[cls] = defaults_from_text(hits[0].read_text(encoding="latin-1")) if hits else None
    print(json.dumps(out, indent=2))
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="wotaudit", description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)

    def with_root(sp):
        sp.add_argument("--root", type=Path, default=DEFAULT_ROOT, help="game install (read-only)")
        return sp

    s = with_root(sub.add_parser("inventory", help="metadata inventory of the install"))
    s.add_argument("--json", type=Path, required=True)
    s.add_argument("--hash-all", action="store_true", help="also hash music/movies")
    s.set_defaults(func=cmd_inventory)

    s = sub.add_parser("package", help="inspect one package")
    s.add_argument("file", type=Path)
    s.add_argument("--classes", action="store_true")
    s.add_argument("--members", metavar="CLASS")
    s.add_argument("--counts", action="store_true")
    s.set_defaults(func=cmd_package)

    for name, func, helptext in (("maps", cmd_maps, "per-map summary (title, actors, zones)"),
                                 ("textures", cmd_textures, "texture dimensions/formats per package"),
                                 ("classes", cmd_classes, "class -> superclass for all script packages"),
                                 ("scan-scripts", cmd_scan_scripts, "identifier-level script metadata")):
        s = with_root(sub.add_parser(name, help=helptext))
        s.add_argument("--json", type=Path, required=True)
        s.set_defaults(func=func)

    s = sub.add_parser("report-inventory", help="render inventory JSON as Markdown")
    s.add_argument("--json", type=Path, required=True)
    s.add_argument("--md", type=Path, required=True)
    s.set_defaults(func=cmd_report_inventory)

    s = sub.add_parser("defaults", help="defaultproperties key/values from privately exported classes")
    s.add_argument("--dir", type=Path, required=True, help="batchexport output (private, outside the repo)")
    s.add_argument("classes", nargs="+")
    s.set_defaults(func=cmd_defaults)

    s = with_root(sub.add_parser("verify-copy", help="SHA-256 compare the install with a working copy"))
    s.add_argument("--copy", type=Path, required=True)
    s.add_argument("--allow-extra", action="store_true", help="ignore files that exist only in the copy")
    s.set_defaults(func=cmd_verify_copy)

    s = with_root(sub.add_parser("dump-scripts", help="PRIVATE: write script text outside repo/install"))
    s.add_argument("--out", type=Path, required=True)
    s.set_defaults(func=cmd_dump_scripts)
    return p


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return args.func(args)
    except inv.UnsafeOutputPath as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
