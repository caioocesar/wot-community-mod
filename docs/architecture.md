# Architecture

This page describes what the code in this repository actually does and why it is shaped this way.
Every claim is backed by a source file, a decision record ([DECISIONS.md](DECISIONS.md), ADR-nnn) or a
results document. Where something was only measured on the maintainer's machine, it says so.

## 1. Constraints that shape everything

| Constraint | Consequence |
|---|---|
| The game's executables and packages must never be modified or redistributed | Everything is *additive*: new packages and a new render device that the unmodified engine loads by class name. Experiments run in a **verified copy** of the install, never in the install (ADR-006). |
| The engine is Unreal 1 build 333 with Legend's changes, and no engine source is available | Engine interfaces are recovered by measurement (export tables, vtables, struct sizes) and encoded in code that is checked at start-up (section 3). |
| Textures in packages are always 8-bit paletted; the original `D3DDrv` hard-caps texture pools at 256 x 256 | Higher fidelity has to arrive through a **new renderer** and a side channel (`HDTextures`), not through the packages (ADR-011, ADR-014, ADR-017). |
| The engine's game clock misbehaves above ~200 fps | The renderer ships a frame limiter (default 120) (ADR-009). |
| Proprietary content may not enter Git or external services | Tools reduce game data to identifiers locally; a pre-commit guard enforces it (ADR-002, ADR-005). |

## 2. Components

```mermaid
flowchart LR
  subgraph Game["Your copy of the game (never modified)"]
    EXE["WoT.exe / UCC.exe"]
    PK["Original .u / .wot / .utx packages"]
  end
  subgraph Mod["This repository"]
    RD["WoTD3D11Drv.dll<br/>native/wotd3d11drv"]
    UC["WoTCoop.u<br/>mod/WoTCoop (UnrealScript)"]
    LAB["tools/wotlab<br/>working copy, UCC build, profiles,<br/>asset generation, MP harness"]
    AUD["tools/wotaudit<br/>read-only package + PE inspection,<br/>repo guard"]
  end
  EXE -- "loads by class name (INI)" --> RD
  EXE -- "EditPackages / ServerPackages" --> UC
  UC -. "subclasses" .-> PK
  RD -- "reads actors, lights and config<br/>through the engine's reflection" --> UC
  LAB -- "robocopy copy, verify 276/276,<br/>ucc make, profiles" --> Game
  AUD -- "rb only" --> PK
```

### 2.1 `native/wotd3d11drv`: the render device

A fork of dpJudas' D3D11Drv built in its Unreal 226 Gold configuration plus a `WOT` configuration
([provenance table](../native/wotd3d11drv/README.md), [notices](../THIRD_PARTY_NOTICES.md)). The upstream
code supplies the Direct3D 11 pipeline, texture upload and shader plumbing; this project's contribution is:

* **Making it run under WoT's ABI** (section 3).
* **A texture side channel**: `HDTextures\<Package>.<Group>.<Name>.png` replaces a texture's palette data with
  an RGBA8 image and gamma-correct mips. Loading is on a worker thread (WIC decode plus mip generation into
  `VirtualAlloc` buffers, no engine calls) and GPU objects are created on the render thread inside a 4 ms budget.
  Baked BC7/BC5/BC4 `.dds` caches (made by `wotlab texcache`) are used when they record the PNG's size and write
  time (ADR-025). Measured on the maintainer machine: PNG synchronous load 349 ms vs 5-6 ms for a DDS cache, and
  no frame above the screenshot frame during streaming ([M3.3 results](../experiments/M3.3-renderer/RESULTS.md)).
* **Optional material descriptors**: `<texture>.material.ini` gives an albedo, a tangent-space normal map and a
  relief term for BSP surfaces. Lightmaps are preserved; the lighting direction comes from the level's light actors
  read by reflection (ADR-023). Without a descriptor the output is bit-identical to the path without the feature.
* **Effects the 1999 pipeline cannot express**, each behind an INI/console switch and a measured cost:
  per-pixel spell lights with omnidirectional shadow maps (ADR-043/044), ambient occlusion from an opaque-only
  scene target that darkens only baked light (ADR-045), local glow and screen-space distortion from a mid-frame
  scene copy (ADR-065/066), MSAA soft particles through a multisampled depth target (ADR-067), ray-marched flame
  volumes at half resolution (ADR-072), and GPU ribbon "strands" expanded in the vertex shader from one structured
  buffer (ADR-057, ADR-071).
* **Fullscreen without the original path**: `FullscreenMode=0` makes the window a borderless popup covering its
  monitor, so WinDrv never sees the exclusive-mode request that crashed on the maintainer's machine
  ([FULLSCREEN_COMPATIBILITY](research/FULLSCREEN_COMPATIBILITY.md), ADR-034).

### 2.2 `mod/WoTCoop`: Cooperative Survival

UnrealScript only, built by **subclassing the game's own classes** so every original code path keeps working.

* `CoopGame` is a game type for an existing arena map: a wave director spawns enemies on the server, handles
  respawn itself (the game's `Dying` state never respawns in multiplayer, ADR-018), objectives and upgrades.
* Channelling state lives in replicated `Info` actors (`ChannelerInfo`, `CoopCircle`, `CoopState`); clients change it
  only through server functions reachable from exec commands (ADR-013). Lore rules are kept apart from gameplay
  numbers in [architecture/channeling-and-circles.md](architecture/channeling-and-circles.md).
* **Cosmetic effects are client-local.** The server replicates small state and event records; clients spawn
  effect actors that the renderer draws. No particle or strand data crosses the network (ADR-057, ADR-046).
* The **front end** appends an entry to the original main menu and subclasses the server-start menu, so no data
  or script of the game is edited (ADR-029). A launch profile with its own INI files keeps the player's settings
  untouched (ADR-030). Mouse support for every menu is a console subclass (ADR-055).
* All **HUD art and effect textures are generated procedurally** by `tools/wotlab` (`coopui.py`, `onepower.py`):
  the 75 `#exec TEXTURE IMPORT` lines of the mod are all satisfied by the public generators.

### 2.3 `tools/wotaudit` and `tools/wotlab`

| Tool | Role | Notable design points |
|---|---|---|
| `wotaudit` | Parse Unreal packages (`upkg.py`), read PE export tables for ABI work (`pe.py`, `abi.py`), reduce embedded UnrealScript to identifiers (`scriptscan.py`), verify a copy against the install, enforce the repo guard (`repoguard.py`) | Opens game files with `rb` only. `ensure_safe_output` refuses any output path inside the install. Pure Python; synthetic packages for tests are built in memory (`tests/pkgbuilder.py`). |
| `wotlab` | Create and mark a working copy (`workcopy.py`, SHA-256 verified), compile packages with the game's `UCC`, apply JSON renderer **profiles** that revert the previous profile first, run a server plus N clients and collect evidence (`runner.py`), bake texture caches, generate assets | Game and server processes run on an invisible Windows desktop by default (`hiddendesktop.py`), so automated runs do not cover the user's monitor. |

## 3. The engine ABI facts the renderer depends on

All were **measured** (see [D3D11_RENDERER_RESULTS](audits/D3D11_RENDERER_RESULTS.md)); they are the
reason a stock Unreal 226 renderer cannot be dropped in.

1. WoT's `UObject` has **seven extra virtuals** right after the destructor (every later vtable slot moves by 7).
2. `sizeof(URenderDevice)` is **184**, not 168: 16 extra bytes, patched into the headers at build time.
3. `URenderDevice`'s config booleans (`VolumetricLighting`, `ShinySurfaces`, `Coronas`, `HighDetailActors`) sit at
   different offsets with packed bit masks, so they are written through the engine's property reflection.
   Writing the Unreal 226 fields makes WinDrv's `ResizeViewport` recreate the device in an endless loop.
4. `ResizeViewport` needs the blit flags `BLIT_OpenGL | BLIT_HardwarePaint`; `BLIT_Direct3D` makes WinDrv expect DirectDraw.
5. FOV must come from `FSceneNode::Proj` (actor field offsets differ); `UClient::Brightness` is read by reflection.
6. Global `new`/`delete` must use the engine allocator, so no static object frees memory at DLL unload.
7. Config booleans get **engine-chosen bit masks** (logged at init). Earlier assumptions that
   `NormalMapping=False` restored the original path were wrong until this was fixed (ADR-027).

**Build-time patching, not redistribution.** Epic's headers are never copied into this repository.
`native/build.py` copies them from your own clone at a pinned commit into a build folder outside the repo,
applies the two patches (`HEADER_PATCHES`: the seven virtuals and the 16 extra bytes; each anchor must occur exactly
once), and generates `Core.lib`/`Engine.lib` from the **export names** of the game's own DLLs. If the clone is not at
the pinned commit the build refuses to run.

## 4. Verification strategy

* **Offline**: 140 unit tests on synthetic fixtures (packages built in memory, procedural textures, HLSL
  compiled offline through `d3dcompiler_47`), no game files required. These run in CI.
* **Working copy**: a copy verified identical to the install (276/276 SHA-256) is where `UCC`, the renderer and the
  multiplayer harness run. "EXECUTED-PASS" in the results documents means the run happened and was observed;
  static analysis never counts as a pass.
* **Honesty labels** VERIFIED / LIKELY / UNKNOWN / BLOCKED are used throughout; unverified claims stay labelled.
* What is **not** verified (LAN, other hardware, other game editions): [limitations.md](limitations.md).

## 5. Decisions worth reading first

| ADR | Why it matters |
|---|---|
| 007, 011 | The graphics track needs a new renderer; patching `D3DDrv` is rejected |
| 014 | Always pre-quantize textures offline: the engine's import quantizer drifts colour (delta E 4.95 vs 0.81) |
| 015 | Headers patched at build time, WoT-specific fields through reflection |
| 016 | Visual parity with the original `D3DDrv` is the acceptance target |
| 027 | Config booleans and the engine's bit masks |
| 047 | Screen-space GI and ray tracing deliberately *not* built |
| 049 | Camera-dependent lighting traced to stale per-scene-node constants |
