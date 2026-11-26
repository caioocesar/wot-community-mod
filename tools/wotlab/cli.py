"""wotlab command line (operates only on the marked working copy)."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from wotaudit.inventory import compare_trees

from . import runner
from .workcopy import DEFAULT_WORKCOPY, ORIGINAL_ROOT, NotAWorkCopy, WorkCopy


def cmd_init(a) -> int:
    result = compare_trees(ORIGINAL_ROOT, a.workcopy)
    # Logs written by earlier probe runs in the copy are expected; anything else is not.
    extra = [f for f in result["extra_in_copy"] if not f.lower().endswith(".log")]
    if result["missing_in_copy"] or result["different"] or extra:
        print(json.dumps(result, indent=2))
        print("copy is not identical to the original; not marking it", file=sys.stderr)
        return 1
    WorkCopy.mark(a.workcopy)
    print(f"marked {a.workcopy} as working copy ({result['files_copy']} files verified)")
    return 0


def cmd_build(a) -> int:
    wc = WorkCopy(a.workcopy)
    ev = runner.new_evidence_dir(f"build-{'-'.join(p.name for p in a.packages)}")
    result = runner.build(wc, a.packages, ev, timeout=a.timeout, assets=a.assets)
    (ev / "build.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))
    print(f"evidence: {ev}")
    return 0 if result["ok"] else 1


def cmd_run(a) -> int:
    wc = WorkCopy(a.workcopy)
    ev = runner.new_evidence_dir(a.label)
    res = runner.run_game(wc, a.args, ev, a.timeout, label=a.label, exe=a.exe, log_name=a.log)
    summary = {"command": res.command, "returncode": res.returncode, "timed_out": res.timed_out,
               "seconds": res.seconds, "markers": runner.marker_lines(res.log_lines),
               "screenshots": [str(s) for s in res.screenshots]}
    (ev / "run.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary, indent=2))
    print(f"evidence: {ev}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="wotlab", description=__doc__)
    p.add_argument("--workcopy", type=Path, default=DEFAULT_WORKCOPY)
    p.add_argument("--visible", action="store_true",
                   help="run game windows on the user's desktop (needed for D3D/Glide/DX11)")
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("init", help="verify the copy against the original and mark it")
    s.set_defaults(func=cmd_init)
    s = sub.add_parser("build", help="sync package sources into the copy and run `ucc make`")
    s.add_argument("packages", type=Path, nargs="+", help="package source dirs (containing Classes/)")
    s.add_argument("--timeout", type=float, default=300)
    s.add_argument("--assets", type=Path, help="files to copy into <Package>/Textures for #exec imports")
    s.set_defaults(func=cmd_build)
    s = sub.add_parser("run", help="run an executable from the copy with a timeout, collect evidence")
    s.add_argument("--label", default="run")
    s.add_argument("--exe", default="WoT.exe")
    s.add_argument("--log", default="WoT.log")
    s.add_argument("--timeout", type=float, default=90)
    s.add_argument("args", nargs=argparse.REMAINDER)
    s.set_defaults(func=cmd_run)
    _add_mp(sub)
    _add_renderer(sub)
    _add_profile(sub)
    _add_pbr(sub)
    _add_texcache(sub)
    _add_vfx(sub)
    _add_strands(sub)
    _add_coop_profile(sub)
    return p


def main(argv: list[str] | None = None) -> int:
    a = build_parser().parse_args(argv)
    runner.HIDDEN_DESKTOP = not a.visible
    if getattr(a, "args", None) and a.args[:1] == ["--"]:
        a.args = a.args[1:]
    try:
        return a.func(a)
    except NotAWorkCopy as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


def cmd_mp(a) -> int:
    wc = WorkCopy(a.workcopy)
    ini = wc.ini()
    changed = False
    for pkg in a.server_packages:
        changed |= ini.add_multi("Engine.GameEngine", "ServerPackages", pkg)
    if changed:
        ini.save()
    ev = runner.new_evidence_dir(a.label)
    url = f"{a.map}?Game={a.game}?ExitAfter={a.exit_after}{a.extra}"
    if a.mode == "dedicated":
        server_exe, server_args, server_log = "UCC.exe", ["server", url, "LOG=server.log"], "server.log"
    else:
        server_exe, server_log = "WoT.exe", "host.log"
        server_args = [f"{url}?Listen?Name=Host?Class={a.host_class}", "-nosound", "-NewWindow", "LOG=host.log"]
    classes = (a.client_classes * a.clients)[: a.clients]
    options = ((a.client_options or [""]) * a.clients)[: a.clients]
    # -NewWindow: without it the UE1 launcher forwards the command line to the running
    # instance (UnrealIsRunning mutex) and exits.
    clients = [[f"127.0.0.1:{a.port}?Name=P{i + 1}?Class={cls}{opt}", "-nosound", "-NewWindow"]
               for i, (cls, opt) in enumerate(zip(classes, options))]
    if a.coop_profile:
        # M4: game windows with the co-op launch profile (own INIs: resolution, renderer, bindings)
        from . import coopprofile
        extra = coopprofile.args()[1:]
        clients = [c + extra for c in clients]
        if a.mode == "listen":
            server_args = server_args + extra
    if runner.udp_port_in_use(a.port):
        print(f"UDP port {a.port} is already in use; stop the other server first", file=sys.stderr)
        return 1
    result = runner.run_session(wc, ev, server_exe, server_args, server_log, clients, port=a.port,
                                client_timeout=a.timeout, server_grace=a.exit_after + 30)
    result["server_command"] = [server_exe, *server_args]
    result["client_commands"] = clients
    (ev / "session.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))
    print(f"evidence: {ev}")
    return 0 if result["server_ready"] else 1


def _add_mp(sub) -> None:
    s = sub.add_parser("mp", help="run a server plus N clients inside the copy and collect evidence")
    s.add_argument("--label", default="mp")
    s.add_argument("--mode", choices=["dedicated", "listen"], default="dedicated")
    s.add_argument("--map", default="Arena_05")
    s.add_argument("--game", default="WoTModC.CGame")
    s.add_argument("--extra", default="", help="extra URL options, e.g. ?Waves=3")
    s.add_argument("--clients", type=int, default=1)
    s.add_argument("--client-classes", nargs="+", default=["WOTPawns.AesSedai"])
    s.add_argument("--client-options", nargs="+", default=None,
                   help="per-client extra URL options (cycled), e.g. ?Source=saidar ?Source=saidin")
    s.add_argument("--host-class", default="WOTPawns.AesSedai")
    s.add_argument("--server-packages", nargs="*", default=["WoTModC"])
    s.add_argument("--exit-after", type=int, default=60)
    s.add_argument("--timeout", type=float, default=120)
    s.add_argument("--port", type=int, default=7777)
    s.add_argument("--coop-profile", action="store_true",
                   help="start game windows with the co-op profile (WoTCoop.ini / WoTCoopUser.ini)")
    s.set_defaults(func=cmd_mp)


RENDERERS = {
    "soft": "SoftDrv.SoftwareRenderDevice",
    "d3d": "D3DDrv.D3DRenderDevice",
    "glide": "GlideDrv.GlideRenderDevice",
    "opengl": "OpenGlDrv.OpenGLRenderDevice",
}


def cmd_renderer(a) -> int:
    wc = WorkCopy(a.workcopy)
    ini = wc.ini()
    device = RENDERERS.get(a.device, a.device)
    if a.device != "show":
        for key in ("GameRenderDevice", "WindowedRenderDevice"):
            ini.set("Engine.Engine", key, device)
        ini.save()
    print({k: ini.get("Engine.Engine", k) for k in ("GameRenderDevice", "WindowedRenderDevice", "RenderDevice")})
    return 0


def _add_renderer(sub) -> None:
    s = sub.add_parser("renderer", help="select the render device in the copy's WoT.ini")
    s.add_argument("device", help=f"show | {' | '.join(RENDERERS)} | Package.Class")
    s.set_defaults(func=cmd_renderer)


def cmd_profile(a) -> int:
    from . import profiles

    wc = WorkCopy(a.workcopy)
    if a.action == "apply":
        state = profiles.apply(wc, a.spec)
    elif a.action == "revert":
        state = profiles.revert(wc)
    else:
        state = profiles._state(wc)
    print(json.dumps(state, indent=2))
    return 0


def _add_profile(sub) -> None:
    s = sub.add_parser("profile", help="apply/revert a renderer profile (JSON spec) in the copy")
    s.add_argument("action", choices=["apply", "revert", "show"])
    s.add_argument("spec", type=Path, nargs="?")
    s.set_defaults(func=cmd_profile)


def cmd_pbr(a) -> int:
    """Derive and check a PBR map set (Track C3); outputs never go into the repo or the install."""
    import numpy as np
    from PIL import Image

    from wotaudit.inventory import ensure_safe_output

    from . import pbr

    repo = Path(__file__).resolve().parents[2]
    out = ensure_safe_output(a.out, [ORIGINAL_ROOT, repo])
    if a.albedo:
        rgb = np.asarray(Image.open(a.albedo).convert("RGB").resize((a.size, a.size), Image.LANCZOS))
    else:
        rgb = pbr.procedural_flagstones(a.size, seed=a.seed)
    report = pbr.write_set(pbr.derive_set(rgb, tileable=not a.no_tile), out, a.name)
    report["source"] = str(a.albedo) if a.albedo else f"procedural_flagstones(seed={a.seed}) - technical fixture"
    print(json.dumps(report, indent=2))
    return 0


def _add_pbr(sub) -> None:
    s = sub.add_parser("pbr", help="derive base colour/normal/roughness/metallic/height/AO from an albedo (C3)")
    s.add_argument("--albedo", type=Path, help="input base colour image (omit for the procedural test fixture)")
    s.add_argument("--out", type=Path, required=True)
    s.add_argument("--name", default="material")
    s.add_argument("--size", type=int, default=1024)
    s.add_argument("--seed", type=int, default=7)
    s.add_argument("--no-tile", action="store_true", help="keep the input as is (already tileable)")
    s.set_defaults(func=cmd_pbr)


def cmd_vfx(a) -> int:
    from . import vfx
    hd = a.hd or WorkCopy(a.workcopy).path("HDTextures")
    try:
        prov = vfx.convert(a.integrations, a.assets, hd)
    except vfx.VfxError as e:
        print(f"vfx: {e}", file=sys.stderr)
        return 1
    for s in prov["sets"]:
        print(s["set"], s["effect"], {k: v["frames"] for k, v in s["anims"].items()}, "licence", s["licence"])
    print(f"{len(prov['bmp_frames'])} BMP frames -> {a.assets}; descriptor -> {hd / 'WoTCoop.vfx.ini'}")
    # M4.6: the co-op package's own true-colour FX textures (written by wotlab.coopui into <assets>/hd)
    import shutil
    own = sorted((Path(a.assets) / "hd").glob("WoTCoop.*.png"))
    for f in own:
        shutil.copy2(f, hd / f.name)
    if own:
        print(f"{len(own)} true-colour FX textures -> {hd}")
    return 0


def cmd_strands(a) -> int:
    """M4.6: AssetPipeline strand sets -> HDTextures/WoTCoop.strands.bin (woven strands of WoTD3D11Drv)."""
    from . import strands
    hd = a.hd or WorkCopy(a.workcopy).path("HDTextures")
    try:
        prov = strands.convert(hd, delivery=a.delivery, source=a.source)
    except strands.StrandError as e:
        print(f"strands: {e}", file=sys.stderr)
        return 1
    for pid, p in prov["patterns"].items():
        print(pid, p["set_id"], f"v{p['version']}", p["composition"], p["style"], f"{p['keys']}x{p['strands']}x{p['points']}",
              "pinned" if p["pinned"] else "UNPINNED", p["licensing"])
    print(f"{prov['file']['bytes']} bytes -> {hd / 'WoTCoop.strands.bin'} ({prov['origin']})")
    return 0


def cmd_texcache(a) -> int:
    """Bake <name>.dds next to HD overrides (M3.3 A3); only inside the working copy or the cache."""
    from wotaudit.inventory import ensure_safe_output

    from . import texcache

    repo = Path(__file__).resolve().parents[2]
    folder = ensure_safe_output(a.folder, [ORIGINAL_ROOT, repo])
    report = texcache.bake_folder(folder, a.albedo, a.normal, a.roughness, a.only)
    print(json.dumps(report, indent=2))
    return 0


def cmd_coop_profile(a) -> int:
    """Create/refresh the Cooperative Survival launch profile (own INIs + launcher) in the copy."""
    from . import coopprofile

    wc = WorkCopy(a.workcopy)
    print(json.dumps(coopprofile.make(wc, a.width, a.height, a.fullscreen), indent=2))
    return 0


def _add_coop_profile(sub) -> None:
    s = sub.add_parser("coop-profile", help="create the co-op launch profile (WoTCoop.ini, WoTCoopUser.ini, launcher)")
    s.add_argument("--width", type=int)
    s.add_argument("--height", type=int)
    s.add_argument("--fullscreen", action="store_true")
    s.set_defaults(func=cmd_coop_profile)


def _add_vfx(sub) -> None:
    s = sub.add_parser("vfx", help="AssetPipeline VFX deliveries -> co-op build assets + WoTD3D11Drv flipbook descriptor (M4.5)")
    s.add_argument("--assets", type=Path, required=True, help="the WoTCoop build assets folder (see wotlab.coopui)")
    s.add_argument("--hd", type=Path, help="descriptor folder (default: the working copy's HDTextures)")
    s.add_argument("--integrations", type=Path, default=Path(__file__).resolve().parents[2] / "integrations" / "assetpipeline")
    s.set_defaults(func=cmd_vfx)


def _add_strands(sub) -> None:
    s = sub.add_parser("strands", help="AssetPipeline strand sets -> WoTD3D11Drv woven strands file (M4.6)")
    s.add_argument("--delivery", type=Path, action="append",
                   help="pinned delivery manifest (integrations/assetpipeline/strands_*/delivery_manifest.json); repeat for "
                        "several (M4.6.1: strands_m46 then strands_m461) - a later one overrides a family")
    s.add_argument("--source", type=Path, help="development only: a folder of exported strand sets (newest version per family; overrides the deliveries)")
    s.add_argument("--hd", type=Path, help="output folder (default: the working copy's HDTextures)")
    s.set_defaults(func=cmd_strands)


def _add_texcache(sub) -> None:
    s = sub.add_parser("texcache", help="bake BC7/BC5/BC4 DDS caches with full mips next to HD PNG overrides")
    s.add_argument("folder", type=Path)
    s.add_argument("--albedo", choices=["bc7", "rgba8"], default="bc7")
    s.add_argument("--normal", choices=["bc5", "rgba8"], default="bc5")
    s.add_argument("--roughness", choices=["bc4", "rgba8"], default="bc4")
    s.add_argument("--only", nargs="*", help="PNG file names to bake (default: all)")
    s.set_defaults(func=cmd_texcache)
