# Compatibility

No universal compatibility is claimed. This table lists what was **tested** and, separately, what was **not**.
All results come from one development machine.

## Tested

| Item | Value |
|---|---|
| OS | Windows 11 Pro (build 26300) |
| GPU | NVIDIA GeForce RTX 5060 Ti |
| Game | *The Wheel of Time*, GOG release, `WoT.log` reports `Version: 333` (compiled 2000-01-12); `WoT.exe` relinked 2022-11-15 by the GOG build |
| Architecture | The game is 32-bit; all native code is built for **x86** with MSVC (Visual Studio 2022) |
| Python | 3.12.10 for the tools and tests; 3.11 or newer is required by `pyproject.toml` |
| Display | Windowed 720p / 1080p / 1440p captures; one monitor setup at 125 % DPI with a secondary monitor at negative X |
| Multiplayer | Dedicated server + up to 4 clients **on the same PC over loopback**, 13 scenarios |
| Frame rate | 120 fps cap (the engine's clock misbehaves above ~200 fps); network clients are capped by the engine at `netspeed/64` fps, so loopback tests used `ConfiguredInternetSpeed=10000` (the game's default of 2600 gives 40 fps) |

## Not tested (so: unknown)

* AMD and Intel GPUs, other NVIDIA generations, integrated graphics.
* Windows 10, other Windows 11 builds, Wine/Proton, 32-bit Windows.
* Steam, retail disc or any non-GOG edition of the game; any language other than the tested install.
* LAN and internet multiplayer, firewalls, master servers, latency or packet loss.
* Fullscreen on a visible monitor with the borderless mode (verified only on an invisible desktop), alt-tab, run-time
  resolution changes, long sessions (the longest recorded runs are minutes).
* Maps other than the arena used for the recorded runs, and the single-player campaign with `WoTD3D11Drv`: not covered by the recorded evidence.
* HDR, DLSS, RTX Remix (researched and judged blocked for the original renderer, see
  [research/RTX_REMIX_FEASIBILITY.md](research/RTX_REMIX_FEASIBILITY.md)).

## Renderer matrix (measured on the tested machine)

| Renderer | Result |
|---|---|
| Original `D3DDrv` through dgVoodoo2 (D3D11 / D3D12 output) | Works; texture pools stay capped at 256 x 256 |
| Original `OpenGlDrv` | Crashes on start with a modern driver (the 1999 driver overflows on the modern `GL_EXTENSIONS` string); with the `wotgl32` shim it runs and reaches 1024 x 1024 but shows a blue colour cast and wrong particle blending, so it was rejected |
| `WoTD3D11Drv` (this project) | Matches `D3DDrv` on fixed cameras (mean absolute error 2.9 / 3.8), renders 2048 x 2048 at mip 0, stable in 66 multiplayer client runs on loopback |

Sources: [audits/HD_TEXTURE_SUPPORT.md](audits/HD_TEXTURE_SUPPORT.md),
[audits/D3D11_RENDERER_RESULTS.md](audits/D3D11_RENDERER_RESULTS.md).

## Reporting results

If you try this on other hardware, an issue with your GPU, Windows build, game edition and the
`WoTD3D11Drv.log` from the working copy is the most useful contribution. Do not attach game files.
