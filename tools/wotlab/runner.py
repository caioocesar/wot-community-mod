"""Build our UnrealScript packages and run the game/server inside the working copy.

All processes are started from the working copy's System directory with hard timeouts;
logs and screenshots are collected into an evidence directory outside the repository.
"""

from __future__ import annotations

from wotpaths import CACHE_DIR
import re
import shutil
import socket
import subprocess
import time
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

from . import hiddendesktop
from .workcopy import WorkCopy

EVIDENCE_ROOT = (CACHE_DIR / 'evidence')
SHOT_GLOB = ("Shot*.bmp", "Shot*.pcx", "Shot*.png")


def new_evidence_dir(label: str, root: Path = EVIDENCE_ROOT) -> Path:
    d = root / f"{datetime.now():%Y%m%d-%H%M%S}-{label}"
    d.mkdir(parents=True, exist_ok=True)
    return d


@dataclass
class ProcessResult:
    command: list[str]
    returncode: int | None
    timed_out: bool
    seconds: float
    stdout: str = ""
    log_lines: list[str] = field(default_factory=list)
    screenshots: list[Path] = field(default_factory=list)


def _kill_tree(proc: subprocess.Popen) -> None:
    subprocess.run(["taskkill", "/PID", str(proc.pid), "/T", "/F"], capture_output=True)


# Game windows go to an invisible desktop by default so experiments never cover the user's
# monitor. Set to False (wotlab --visible) for hardware renderers that need the real display.
HIDDEN_DESKTOP = True
_HIDDEN_EXES = {"wot.exe", "ucc.exe"}


def _spawn(cmd: list[str], cwd: Path, capture: bool):
    if HIDDEN_DESKTOP and hiddendesktop.available() and Path(cmd[0]).name.lower() in _HIDDEN_EXES:
        return hiddendesktop.HiddenProcess(cmd, str(cwd))
    out = subprocess.PIPE if capture else subprocess.DEVNULL
    return subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out,
                            stderr=subprocess.STDOUT if capture else subprocess.DEVNULL)


def run_process(cmd: list[str], cwd: Path, timeout: float, capture: bool = True
                ) -> tuple[int | None, bool, float, str]:
    start = time.monotonic()
    proc = _spawn(cmd, cwd, capture)
    try:
        out, _ = proc.communicate(timeout=timeout)
        timed_out = False
    except subprocess.TimeoutExpired:
        _kill_tree(proc)
        out, _ = proc.communicate()
        timed_out = True
    return proc.returncode, timed_out, time.monotonic() - start, (out or b"").decode("latin-1", "replace")


# -- build ----------------------------------------------------------------------------

def sync_package(wc: WorkCopy, source_dir: Path, assets: Path | None = None) -> str:
    """Copy <source_dir>/Classes/*.uc into the working copy and register it in EditPackages.

    ``assets``: optional directory whose files are copied to <Package>/Textures for
    `#exec TEXTURE IMPORT` (generated images live outside Git); generated ``*.uc`` files in it
    (e.g. font metric classes from ``wotlab.coopui``) go to <Package>/Classes instead.
    """
    name = source_dir.name
    classes = sorted((source_dir / "Classes").glob("*.uc"))
    if not classes:
        raise FileNotFoundError(f"no .uc files in {source_dir / 'Classes'}")
    dest = wc.path(name)
    if dest.exists():
        shutil.rmtree(dest)
    (dest / "Classes").mkdir(parents=True)
    for uc in classes:
        shutil.copy2(uc, dest / "Classes" / uc.name)
    if assets is not None:
        (dest / "Textures").mkdir()
        for f in sorted(p for p in assets.iterdir() if p.is_file()):
            sub = "Classes" if f.suffix.lower() == ".uc" else "Textures"
            shutil.copy2(f, dest / sub / f.name)
    ini = wc.ini()
    if ini.add_multi("Editor.EditorEngine", "EditPackages", name):
        ini.save()
    compiled = wc.path("System", f"{name}.u")
    if compiled.exists():
        compiled.unlink()
    return name


def build(wc: WorkCopy, sources: list[Path], evidence: Path, timeout: float = 300,
          assets: Path | None = None) -> dict:
    names = [sync_package(wc, s, assets) for s in sources]
    rc, timed_out, secs, out = run_process([str(wc.system / "UCC.exe"), "make", "-Silent"],
                                           wc.system, timeout)
    log = wc.system / "UCC.log"
    if log.exists():
        shutil.copy2(log, evidence / "UCC-make.log")
    text = log.read_text(encoding="latin-1", errors="replace") if log.exists() else out
    (evidence / "ucc-make-stdout.txt").write_text(out, encoding="utf-8")
    errors = [l for l in text.splitlines()
              if re.search(r"\berror\b|Failure|Critical", l, re.I) and not re.search(r"\b0 error\(s\)", l)]
    warnings = [l for l in text.splitlines() if re.search(r"\bwarning\b", l, re.I)]
    built = {n: wc.path("System", f"{n}.u").exists() for n in names}
    return {"packages": names, "built": built, "returncode": rc, "timed_out": timed_out,
            "seconds": round(secs, 1), "errors": errors, "warnings": warnings,
            "ok": all(built.values()) and not timed_out}


# -- run ------------------------------------------------------------------------------

def clear_running_flag(wc: WorkCopy) -> bool:
    """Remove System/Running.ini, the engine's "not shut down properly" sentinel.

    WoT.exe creates it at startup and deletes it on clean exit; a leftover one (killed run,
    or another concurrent instance) makes the next start open the modal Recovery Mode
    dialog, which blocks automated runs.
    """
    flag = wc.path("System", "Running.ini")
    if flag.exists():
        flag.unlink()
        return True
    return False


def _shots(system: Path) -> set[Path]:
    return {p for g in SHOT_GLOB for p in system.glob(g)}


def _convert_bmp(path: Path) -> Path:
    try:
        from PIL import Image  # optional; only used to make evidence viewable
    except ImportError:
        return path
    png = path.with_suffix(".png")
    with Image.open(path) as im:
        im.save(png)
    # M4.5 storage: the PNG is lossless, the 6 MB BMP was a duplicate of every screenshot
    if path.suffix.lower() == ".bmp" and png.is_file() and png.stat().st_size > 0:
        path.unlink()
    return png


def run_game(wc: WorkCopy, args: list[str], evidence: Path, timeout: float, label: str = "game",
             log_name: str = "WoT.log", exe: str = "WoT.exe") -> ProcessResult:
    """Run an executable from the working copy, then collect its log and new screenshots."""
    before = _shots(wc.system)
    clear_running_flag(wc)
    cmd = [str(wc.system / exe), *args]
    rc, timed_out, secs, out = run_process(cmd, wc.system, timeout)
    res = ProcessResult(cmd, rc, timed_out, round(secs, 1), out)
    log = wc.system / log_name
    if log.exists():
        shutil.copy2(log, evidence / f"{label}-{log_name}")
        res.log_lines = log.read_text(encoding="latin-1", errors="replace").splitlines()
    for shot in sorted(_shots(wc.system) - before):
        dest = evidence / f"{label}-{shot.name}"
        shutil.move(str(shot), dest)
        res.screenshots.append(_convert_bmp(dest))
    return res


def start_background(wc: WorkCopy, exe: str, args: list[str]):
    return _spawn([str(wc.system / exe), *args], wc.system, capture=False)


def stop_background(proc: subprocess.Popen, grace: float = 5) -> None:
    try:
        proc.wait(timeout=grace)
    except subprocess.TimeoutExpired:
        _kill_tree(proc)
        proc.wait(timeout=30)


def marker_lines(lines: list[str], prefix: str = "WOTMOD") -> list[str]:
    return [l for l in lines if prefix in l]


# -- multiplayer sessions -------------------------------------------------------------

def udp_port_in_use(port: int, host: str = "0.0.0.0") -> bool:
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sock.bind((host, port))
    except OSError:
        return True
    finally:
        sock.close()
    return False


def wait_udp_port_bound(port: int, timeout: float) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if udp_port_in_use(port):
            return True
        time.sleep(0.5)
    return False


def _wait_for_file(path: Path, timeout: float) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if path.exists():
            return True
        time.sleep(0.2)
    return path.exists()


def _wait_for(path: Path, needle: str, timeout: float) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if path.exists() and needle in path.read_text(encoding="latin-1", errors="replace"):
            return True
        time.sleep(0.5)
    return False


def run_session(wc: WorkCopy, evidence: Path, server_exe: str, server_args: list[str],
                server_log: str, clients: list[list[str]], port: int = 7777,
                client_timeout: float = 120, server_grace: float = 60,
                client_stagger: float = 2.0) -> dict:
    """Start a server, then clients (each with its own LOG=), wait, and collect logs/screens."""
    before = _shots(wc.system)
    for name in [server_log] + [f"client{i + 1}.log" for i in range(len(clients))]:
        stale = wc.system / name
        if stale.exists():
            stale.unlink()
    t0 = time.monotonic()
    clear_running_flag(wc)
    server = start_background(wc, server_exe, server_args)
    # The engine flushes its log in 4 KB blocks, so log markers arrive late; the bound UDP
    # game port is the reliable "server is up" signal.
    ready = wait_udp_port_bound(port, 60)
    procs = []
    if ready:
        for i, args in enumerate(clients):
            # Each instance creates the sentinel; clear it so the next one starts normally.
            _wait_for_file(wc.path("System", "Running.ini"), 3 if i or server_exe == "WoT.exe" else 0)
            clear_running_flag(wc)
            procs.append(start_background(wc, "WoT.exe", [*args, f"LOG=client{i + 1}.log"]))
            time.sleep(client_stagger)
    client_status = []
    for p in procs:
        remaining = max(1.0, client_timeout - (time.monotonic() - t0))
        try:
            p.wait(timeout=remaining)
            client_status.append({"returncode": p.returncode, "timed_out": False})
        except subprocess.TimeoutExpired:
            _kill_tree(p)
            client_status.append({"returncode": None, "timed_out": True})
    try:
        server.wait(timeout=server_grace)
        server_status = {"returncode": server.returncode, "timed_out": False}
    except subprocess.TimeoutExpired:
        _kill_tree(server)
        server_status = {"returncode": None, "timed_out": True}
    result = {"server_ready": ready, "server": server_status, "clients": client_status,
              "seconds": round(time.monotonic() - t0, 1), "logs": {}, "screenshots": []}
    for name in [server_log] + [f"client{i + 1}.log" for i in range(len(clients))]:
        src = wc.system / name
        if src.exists():
            shutil.copy2(src, evidence / name)
            result["logs"][name] = marker_lines(src.read_text(encoding="latin-1", errors="replace").splitlines())
    for shot in sorted(_shots(wc.system) - before):
        dest = evidence / shot.name
        shutil.move(str(shot), dest)
        result["screenshots"].append(str(_convert_bmp(dest)))
    return result
