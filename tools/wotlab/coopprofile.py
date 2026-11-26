"""Cooperative Survival launch profile for the working copy (Milestone 4, D2).

The game reads its settings from System/WoT.ini and System/User.ini unless started with
``-ini=`` / ``-userini=`` (both supported by the engine's Core.dll). The co-op profile is a pair of
separate files created from the player's current ones, so the original settings stay untouched:

  System/WoTCoop.ini       renderer WoTD3D11Drv, windowed start sized to the primary monitor,
                           the mouse-enabled console (M4.6, WoTCoop.CoopConsole),
                           UseDirectDraw=False (DirectDraw parks the window off-screen on
                           multi-monitor/high-DPI desktops), the co-op front end (main menu with
                           "Cooperative Survival"), WoTCoop as a server package
  System/WoTCoopUser.ini   the player's own User.ini plus the co-op key bindings
  Play Cooperative Survival.cmd   (working-copy root) starts WoT.exe with both files

Re-running refreshes only the keys this module owns; everything else the player changes in the
co-op files is kept. Nothing here touches the original installation.
"""

from __future__ import annotations

import shutil
from pathlib import Path

from .workcopy import IniFile, WorkCopy

INI = "WoTCoop.ini"
USER_INI = "WoTCoopUser.ini"
LAUNCHER = "Play Cooperative Survival.cmd"
FRONT_END = "WheelOfTime.wot?Game=WoTCoop.CoopEntryGame"
# M4.6: the game's console (WOT.uiConsole) with mouse support for every menu
CONSOLE = "WoTCoop.CoopConsole"

# Co-op key bindings (keys not listed keep the player's own binding).
BINDINGS = {
    "Q": "ToggleSource",
    "LeftMouse": "weave lance",
    "1": "weave lance",
    "2": "weave shield",
    "3": "weave shockwave",
    "4": "weave bind",
    "5": "circle cast",
    # M4.7.1: tap = Fireball, hold = Fire Stream (released: it stops); 9 = the Fireball alone. M4.8: an input button
    # (CoopAesSedai/CoopForsaken.bWeaveFire) whose press/release CoopHUD.PollFireKey reads - on the owner's desktop the key ran
    # nothing through "weave fire | onrelease weave fireup", neither bound directly nor through an alias
    "6": "Button bWeaveFire",
    "9": "weave fireball",
    "7": "weave ward",
    "8": "weave light",
    "C": "LinkLook",
    "F": "circle accept",
    # M4.6.1: V = first / third person (the owner's choice); declining a link moved from V to N ("no")
    "N": "circle decline",
    "V": "ToggleCamera",
    "Z": "circle leave",
    "R": "Rise",
    "F1": "CoopHelp",
    "F2": "CoopLobby",
    "F7": "ToggleLook",
    "F8": "MoonPreset",
    "F9": "ToggleAtmosphere",
    "F10": "ToggleSpellLights",
    "F6": "ToggleAO",
    "F11": "ToggleShadows",
    # M4.5: the original game's ter'angreal (held: released with "TerAngreal stop", e.g. the darts)
    "G": "Button bTerAngrealKey",       # M4.8: held = use, released = stop (CoopHUD.PollTerKey), like key 6
    "H": "TerAngreal next",
    "F3": "ToggleVfx",
    # M4.7.1: F4 = organic threads / M4.7 gestures (A/B); 9 = Fireball (the explicit binding; 6 taps a Fireball, holds the stream)
    "F4": "ToggleStrands",
    # M4.8: the upgrade choice between waves (it also opens by itself)
    "U": "CoopUpgrade",
}

# M4.8 (the owner: key 6 did nothing on the real desktop): commands with "|" / "onrelease" work only as input aliases in this
# engine (the game's own Fire alias: "Button bFire | UseAngreal | onrelease CeaseUsingAngreal"); written to the last two slots
ALIASES = {38: ("WeaveFire", "weave fire | onrelease weave fireup"),
           39: ("TerAngrealHold", "TerAngreal use | onrelease TerAngreal stop")}

# M4.6.1: movement keys restored when the co-op user ini has them unbound (the M4.6 working copy had A unbound and
# LeftMouse on StrafeLeft - a key-binding screen took a click as the new key). Only empty keys are written.
MOVEMENT = {"W": "MoveForward", "A": "StrafeLeft", "S": "MoveBackward", "D": "StrafeRight", "Space": "Jump"}

WINDOW_SIZES = ((2560, 1440), (1920, 1080), (1600, 900), (1280, 720))

# The remastered look of the co-op profile (M4 C1: 0.065 was not perceptible; 0.20 with shadows reads
# as moonlight on exposed stone while covered areas stay dark). F7 compares with the original in game.
RENDERER = {"MoonLight": "True", "MoonLightIntensity": "0.200000", "MoonLightShadows": "True",
            "MoonLightMeshes": "True", "HDTextures": "True", "NormalMapping": "True"}


def primary_monitor() -> tuple[int, int, int, int]:
    """(width, height, work_width, work_height) of the primary monitor in physical pixels."""
    try:
        import ctypes
        from ctypes import wintypes

        class MI(ctypes.Structure):
            _fields_ = [("cb", wintypes.DWORD), ("rc", wintypes.RECT), ("wk", wintypes.RECT), ("f", wintypes.DWORD)]

        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(2)
        except OSError:
            pass
        user = ctypes.windll.user32
        hmon = user.MonitorFromPoint(wintypes.POINT(0, 0), 1)
        mi = MI()
        mi.cb = ctypes.sizeof(MI)
        user.GetMonitorInfoW(hmon, ctypes.byref(mi))
        return (mi.rc.right - mi.rc.left, mi.rc.bottom - mi.rc.top,
                mi.wk.right - mi.wk.left, mi.wk.bottom - mi.wk.top)
    except (AttributeError, OSError):
        return 1920, 1080, 1920, 1040


def window_size(work_w: int, work_h: int) -> tuple[int, int]:
    """Largest 16:9 window that fits the work area with room for the title bar."""
    for w, h in WINDOW_SIZES:
        if w <= work_w - 40 and h <= work_h - 80:
            return w, h
    return WINDOW_SIZES[-1]


def make(wc: WorkCopy, width: int | None = None, height: int | None = None, fullscreen: bool = False,
         renderer: dict[str, str] | None = None) -> dict:
    mon_w, mon_h, work_w, work_h = primary_monitor()
    if not (width and height):
        width, height = window_size(work_w, work_h)
    ini_path, user_path = wc.path("System", INI), wc.path("System", USER_INI)
    created = []
    for src, dst in (("WoT.ini", ini_path), ("User.ini", user_path)):
        if not dst.exists():
            shutil.copy2(wc.path("System", src), dst)
            created.append(dst.name)
    ini = IniFile(ini_path)
    # RenderDevice too: WinDrv binds it for a fullscreen start of the front end; it pointed at Glide,
    # which retries forever / fails on modern PCs (the M3.3 "fullscreen crash", M4 D1).
    for key in ("GameRenderDevice", "WindowedRenderDevice", "RenderDevice"):
        ini.set("Engine.Engine", key, "WoTD3D11Drv.D3D11RenderDevice")
    ini.set("WinDrv.WindowsClient", "UseDirectDraw", "False")
    ini.set("WinDrv.WindowsClient", "StartupFullscreen", str(bool(fullscreen)))
    ini.set("WinDrv.WindowsClient", "WindowedViewportX", str(width))
    ini.set("WinDrv.WindowsClient", "WindowedViewportY", str(height))
    ini.set("WinDrv.WindowsClient", "FullscreenViewportX", str(mon_w))
    ini.set("WinDrv.WindowsClient", "FullscreenViewportY", str(mon_h))
    ini.set("WinDrv.WindowsClient", "FullscreenColorBits", "32")
    ini.set("URL", "LocalMap", FRONT_END)
    ini.set("Engine.Engine", "Console", CONSOLE)
    ini.add_multi("Engine.GameEngine", "ServerPackages", "WoTCoop")
    for k, v in {**RENDERER, **(renderer or {})}.items():
        ini.set("WoTD3D11Drv.D3D11RenderDevice", k, v)
    ini.save()
    user = IniFile(user_path)
    repaired = {}
    for key, cmd in MOVEMENT.items():
        if not (user.get("Engine.Input", key) or "").strip():
            user.set("Engine.Input", key, cmd)
            repaired[key] = cmd
    for key, cmd in BINDINGS.items():
        user.set("Engine.Input", key, cmd)
    for slot, (alias, cmd) in ALIASES.items():
        user.set("Engine.Input", f"Aliases[{slot}]", f'(Command="{cmd}",Alias={alias})')
    user.save()
    launcher = wc.path(LAUNCHER)
    launcher.write_bytes((
        "@echo off\r\n"
        "rem Wheel of Time Community Mod - Cooperative Survival (working copy only).\r\n"
        "rem Uses System\\WoTCoop.ini and System\\WoTCoopUser.ini; WoT.ini/User.ini stay untouched.\r\n"
        "cd /d \"%~dp0System\"\r\n"
        f"start \"\" WoT.exe \"{FRONT_END}\" -ini={INI} -userini={USER_INI}\r\n").encode("ascii"))
    return {"ini": str(ini_path), "user_ini": str(user_path), "launcher": str(launcher), "created": created,
            "window": [width, height], "monitor": [mon_w, mon_h], "work_area": [work_w, work_h],
            "bindings": BINDINGS, "repaired": repaired}


def args(map_url: str | None = None) -> list[str]:
    """Command line for automated runs with the co-op profile."""
    return [map_url or FRONT_END, f"-ini={INI}", f"-userini={USER_INI}"]
