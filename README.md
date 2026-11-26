# Wheel of Time Community Mod

**An unofficial, community-driven modernization of *The Wheel of Time* (Legend Entertainment, 1999, Unreal Engine 1):
a Direct3D 11 render device, a cooperative game mode and the tooling around them.**

> **Status: in development, experimental, no release.** Everything here is developer-facing. There is
> no installer and no packaged download. Read [Project status](#project-status) and
> [docs/limitations.md](docs/limitations.md) before expecting anything to work on your machine.

> **Not affiliated with or endorsed by** Legend Entertainment, GT Interactive, Infogrames/Atari, GOG,
> the Robert Jordan estate or any other rights holder. This repository **does not contain or
> distribute the game**; you need your own legitimate copy. See [Legal disclaimer](#legal-disclaimer).

## Overview

*The Wheel of Time* runs on a modified Unreal Engine 1 (build 333 in the GOG release). It was written for
Direct3D 7 / Glide / software rendering, 8-bit paletted textures and 256 x 256 texture pools. This
project asks how far a 1999 closed-source engine game can be pushed **without modifying its executables
or redistributing any of its content**:

* a new **render device** (`WoTD3D11Drv`) loaded by the unmodified game, replacing the original renderer;
* **UnrealScript packages** that subclass the game's own classes to add a co-op survival mode;
* **tools** that read the game's package format, drive an isolated working copy, and generate the mod's
  assets procedurally.

It is also a record of the engineering needed to do that: reverse-engineered ABI differences,
measured limits of the legacy renderer, and every decision taken (see [docs/DECISIONS.md](docs/DECISIONS.md),
77 numbered ADRs).

## Project status

Labels follow [docs/STATUS.md](docs/STATUS.md): **VERIFIED** means it was executed and observed;
anything not labelled is a plan. "Maintainer machine" means a single Windows 11 PC with an RTX 5060 Ti.

| Area | State | Evidence |
|---|---|---|
| `WoTD3D11Drv` renders the game (BSP, lightmaps, meshes, sky, HUD, particles) like the original `D3DDrv` | Verified on the maintainer machine; pixel error vs `D3DDrv` 2.9 / 3.8 on fixed cameras | [D3D11_RENDERER_RESULTS](docs/audits/D3D11_RENDERER_RESULTS.md) |
| Textures larger than the original 256 x 256 cap (2048 x 2048 at mip 0) | Verified | [HD_TEXTURE_SUPPORT](docs/audits/HD_TEXTURE_SUPPORT.md) |
| True-colour texture overrides, DDS cache, async loading, optional normal mapping on BSP | Verified (one test material); **no production art is shipped or claimed** | [development log](docs/STATUS.md) |
| Spell lighting, shadows, ambient occlusion, glow/distortion, flame volumes, woven strands | Implemented; runtime-validated in the maintainer's runs; visual quality **pending maintainer review** | [development log](docs/STATUS.md) |
| Cooperative Survival (up to 4 players, waves, weaves, circles, ter'angreal, upgrades, chat, Balefire) | Verified on **loopback only** (dedicated + listen server, 4 clients). **LAN / internet untested.** | [experiments/M4.8/RESULTS.md](experiments/M4.8/RESULTS.md) |
| Python tools and tests | 140 tests pass | [below](#build-and-test-results) |
| AI-assisted retexturing experiments | Experiments only; **no art accepted** | [experiments/M3-retexturing](experiments/M3-retexturing/RESULTS.md) |
| Player-facing installer / release | **Does not exist** | [docs/installation.md](docs/installation.md) |

## Features

* **`WoTD3D11Drv`**: Direct3D 11 render device built from a fork of dpJudas' open-source D3D11Drv, adapted
  to WoT's engine ABI (7 extra `UObject` virtuals, a larger `URenderDevice`, differently packed config
  booleans; all measured, listed in [native/wotd3d11drv/README.md](native/wotd3d11drv/README.md)).
  Frame limiter, borderless fullscreen, HD texture overrides, BC7/BC5/BC4 cache, per-pixel spell lights
  with shadow maps, GTAO-style ambient occlusion, MSAA soft particles, screen-space distortion, ray-marched
  flame volumes, GPU-ribbon strands.
* **`mod/WoTCoop`**: 73 UnrealScript classes (about 19k lines). A server-authoritative co-op game type on
  an existing arena map with a wave director, saidin / saidar channelling, circles, upgrades, a graphical
  HUD, mouse-driven menus, chat and slash commands. Built purely by subclassing; no game file is changed.
* **`tools/wotaudit`**: read-only Unreal package reader (names, imports, exports, classes, scripts reduced
  to identifiers), PE/ABI export reader, working-copy verifier and the **repository guard** that refuses
  proprietary content.
* **`tools/wotlab`**: harness that creates and verifies an isolated working copy, compiles packages with the
  game's own `UCC`, applies renderer profiles, runs server + N clients and collects evidence, and generates
  the mod's textures and HUD atlases procedurally.
* **`native/wotgl32`, `native/wotprobedrv`**: a pass-through `opengl32.dll` shim and a minimal probe
  render device used during bring-up (documented, kept as references).

## Technical architecture

```text
 The Wheel of Time (your copy, never modified)
        |  loads, by class name
        v
 WoTD3D11Drv.dll  <--- reads engine objects by reflection (lights, CoopFx actors, config)
        ^                       ^
        |                       | replicated events, no render data on the wire
        |                 mod/WoTCoop (UnrealScript, subclasses of game classes)
        |
 tools/wotlab: working copy, UCC build, profiles, asset generation, test harness
 tools/wotaudit: read-only package/ABI inspection, repo guard
```

Details, the ABI facts and the design rationale: [docs/architecture.md](docs/architecture.md).

## Requirements

* Windows x64 with Direct3D 11 hardware. **Tested only on Windows 11 Pro** (see [docs/compatibility.md](docs/compatibility.md)).
* **Your own copy of *The Wheel of Time*.** Only the GOG release, build 333, was examined.
* Python 3.11+ and `pip install -r requirements.txt` (numpy, Pillow, scipy, scikit-image).
* To build the native code: Visual Studio 2022 with the **x86** C++ toolset and the Windows SDK, plus a
  clone of `dpjudas/UT99VulkanDrv` at the pinned commit (provides Epic's Unreal 226 headers, which are
  not redistributed here).

## Building

```powershell
$env:PYTHONPATH   = "tools"
$env:WOT_GAME_DIR = "C:\path\to\The Wheel of Time"   # read-only
$env:WOT_CACHE_DIR = "D:\wot-cache"                  # outside this repository
python native/build.py wotd3d11drv                   # renderer DLL into <cache>\build
python -m wotlab init                                # verified, isolated working copy (see docs)
python -m wotlab build mod/WoTCoop --assets <cache>\assets   # UCC compile of the mod
```

Full steps (cloning the pinned third-party repository, generating assets, applying the renderer
profile): [docs/building.md](docs/building.md).

## Installation

There is no end-user installer. The supported flow is a **developer working copy** of your game
installation, created and verified by the tools. See [docs/installation.md](docs/installation.md).

## Build and test results

Run on 2026-11-26 from a clean checkout of this tree (Windows 11 Pro, Python 3.12, Visual Studio 2022):

| Check | Result |
|---|---|
| `python -m unittest discover -s tests -t .` (clean venv: numpy, Pillow, scipy, scikit-image) | **140 tests, OK** (1 skipped outside a git checkout; includes the offline HLSL shader compile) |
| `python native/build.py wotd3d11drv` (x86 MSVC) | **Built** `WoTD3D11Drv.dll`, 632,832 bytes |
| `python native/build.py wotgl32` / `wotprobedrv` | **Built** (153,600 / 135,680 bytes) |
| `python -m wotlab build mod/WoTCoop` (the game's `UCC`, isolated copy verified 276/276 files identical to the install) | **Success: 0 errors, 0 warnings** (73 classes, 75 generated texture imports) |
| In-game runs, multiplayer regressions, performance captures | **Not re-run for this publication.** They were recorded during development in `experiments/*/RESULTS.md` and [docs/STATUS.md](docs/STATUS.md); numbers there come from one machine. |

Continuous integration (GitHub Actions) runs the tests, the repository guard and a hygiene scan on
every push. It cannot build the native code or the mod: those need the proprietary game's files.

## Compatibility

Measured only on Windows 11 Pro with an NVIDIA RTX 5060 Ti and the GOG build 333. No claim is made for
other GPUs, Windows versions, game editions, LAN or internet play. Details:
[docs/compatibility.md](docs/compatibility.md).

## Known limitations

See [docs/limitations.md](docs/limitations.md). The important ones: loopback-only multiplayer evidence,
visual results awaiting maintainer review, borderless fullscreen verified only on an invisible desktop,
no release or installer, optional effect data from a separate private project is not published.

## Screenshots

None are published. Captures of the game contain third-party copyrighted content and have not been
cleared for redistribution. Original technical diagrams are in [docs/architecture.md](docs/architecture.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). The hard rule: **no proprietary game content in Git, ever**
(`git config core.hooksPath .githooks` enables the guard locally).

## Credits

* **Magnus Norddahl (dpJudas)**: D3D11Drv / UT99VulkanDrv, the foundation of `WoTD3D11Drv` (zlib).
* **Legend Entertainment** and the game's rights holders for the game this project builds on.
* Developed by Caio César with AI coding assistants (Claude Code) under the maintainer's direction;
  results are recorded only where code was actually executed.
* Full third-party list: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## License

Original work: [MIT](LICENSE). Upstream-derived renderer files: zlib
([native/wotd3d11drv/LICENSE-zlib.txt](native/wotd3d11drv/LICENSE-zlib.txt)). The licences cover this
project's code only; they grant **no rights** in the game or its setting.

## Legal disclaimer

This is an unofficial fan project for interoperability, research and education. *The Wheel of Time* is
a trademark and copyrighted work of its respective owners, as are the names, places and terms of the
book series by Robert Jordan. Nothing here is official, licensed or endorsed. This repository contains
no executable, package, map, texture, sound, music, movie or script of the original game, and it
must never be used to distribute them. Using the mod requires a legitimate copy of the game; you are
responsible for complying with its licence and with the law where you live. Full text: [docs/legal.md](docs/legal.md).
