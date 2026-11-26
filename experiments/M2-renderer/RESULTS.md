# M2 Track A — WoTD3D11Drv (D3D11 render device) — results (2026-10-14)

Device: `native/wotd3d11drv/` (fork of dpJudas' D3D11Drv a29e9ac, zlib, `WOT` configuration),
built with `python native/build.py wotd3d11drv`, installed in the working copy by
`python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json`.
Every run: working copy only, invisible desktop, 1024×768 windowed unless noted, RTX 5060 Ti
(driver 617.42). Evidence: `<cache>\evidence\20261014-*-m2-*`
(logs, screenshots, `run.json`/`session.json`) and the composite images named below (not in Git).
Test scenes (original UnrealScript, `experiments/packages/WoTModM2/`): `RGame` (fixed-camera
tour), `FxGame` (WoT particle/decal classes + screen flash), `HDGame` (mip probe 256–2048),
`MashGame`/`ShotMutator` (Mashadar attempts).

## Bring-up (all VERIFIED in the working copy)

| Step | Finding / fix |
|---|---|
| Build | Unreal 226 Gold headers copied from the pinned clone and patched at build time (7 Legend `UObject` virtuals after the destructor; `URenderDevice` +16 bytes); import libraries generated from the export names of WoT's `Core.dll`/`Engine.dll` (data exports marked `DATA`); `/Zp4 /Zc:wchar_t- /DUNICODE`. Upstream bug fixed: stray `else` in the non-469 texture path |
| Load | `Bound to WoTD3D11Drv.dll`, class `WoTD3D11Drv.D3D11RenderDevice` |
| Layout cross-check (reflection) | our properties: reflection offset = header offset (UseVSync 1880/1880, FPSLimit 1948/1948, LODBias 1928/1928); `UClient.Brightness` 100 = 226 header; WoT's `URenderDevice` config bools are at **88/92/96/100 with masks 8/4/2/1**, not at the 226 offsets |
| Endless re-init loop | writing the 226 capability fields made WinDrv's `ResizeViewport` (WinDrv+0xE5AA) `Exit` and re-`Init` the device (call chains logged) → in `WOT` the 226 fields are left alone, the 4 config bools are set through reflection |
| Blit flags | `BLIT_OpenGL | BLIT_HardwarePaint` (as found with WoTProbeDrv) |
| FOV | from `FSceneNode::Proj` (actor offsets differ in WoT) |
| Exit crash (`WoT.exe+0x2346`, then a hung process) | 226 headers route global `new/delete` to the engine allocator; a static `std::map` and the static `UClass` destructor ran at DLL unload after Core shut down → map leaked on purpose, class object detached before unload → exit code 0 |
| Frame cap | own `FPSLimit` (default 120; WoT runs too fast above ~200 fps) |
| Evidence | `WOTD3D11:` log lines: fps, frame-time p50/p95/p99/max, textures created by size, realtime re-uploads, GPU memory (DXGI budget), surface attributes, PolyFlags bits per call type, flash values; own `WoTD3D11Drv.log` with first-chance exceptions + caller chains |

## A1 — rendering correctness (same cameras, three renderers)

Reference: the original `D3DDrv` on dgVoodoo2 D3D11 (`experiments/F-renderers/profiles/dgv-d3d11-fps120.json`)
and SoftDrv. Composite grids: `evidence\m2-a1-compare-{1,2,3}.png`, `m2-a1-fx2-{1,2}.png`.

| Feature | Result | Label |
|---|---|---|
| World geometry, BSP surfaces, lightmaps, depth, culling | same image as D3DDrv on 9 viewpoints (tour) | VERIFIED |
| Gouraud meshes (Trolloc, archer statue, weapons) | render; correct depth | VERIFIED |
| Texture coordinates / orientation | labelled checker reads correctly (not mirrored), same as D3DDrv | VERIFIED |
| Original lighting / brightness | WoT's D3DDrv modulates lightmaps **1×**: with `LightMode=OneXBlending` (now the WoT default) the mean absolute pixel error vs D3DDrv is **2.9** (effects scene) / **3.8** (tour); SoftDrv vs D3DDrv is 5.2 / 5.9; the upstream 2× default gave 14.3 | VERIFIED (metric) |
| HUD, icons, fonts, messages | render (pickup message, health/weave icons, coop overlay text) | VERIFIED |
| Translucency / modulation | smoke, sparks, coronas, AppearSprayer, blood decals render in all three renderers; PolyFlags seen: standard 226 bits plus bit 14 (`PF_Flat`, ignored) and bit 24 (`PF_RenderHint`, ignored) without visible differences | VERIFIED (visual) |
| Particle effects (WoT ParticleSystems classes) | Flame01, Smoke01, AppearSprayer, WaterSplash, LampFlame01, BloodSprayRed/BurstRed, Firework01 render as on D3DDrv | VERIFIED |
| Decals (BloodDecalRed, BurnDecal, ScorchMark, CrackDecal) | render; the blood decal is slightly fainter than on D3DDrv | VERIFIED (minor difference) |
| Animated / procedural textures (Fire package, panning) | realtime textures re-uploaded when changed (9 314 updates in 13 s), sky panning | VERIFIED (counts) |
| Coronas / dynamic lights (projectile light, lamps) | render | VERIFIED |
| Screen flash (damage, `ClientFlash`) | applied; ours is about 2× stronger than D3DDrv on dgVoodoo for the same `FlashFog` | VERIFIED (difference noted) |
| Mashadar | **not observed**: neither the Guardian angreal cast, the arena spawner, the map's default game nor `giSPArena` spawned Mashadar segments in 40 s; Mashadar uses the same mesh/particle paths validated above | UNKNOWN |
| Detail textures | drawn (98 k surfaces with a detail texture); the original ini has `DetailTextures=False` | difference, low impact |

## A2 — HD textures (colour-per-mip probe, `HDGame`)

| Texture magnified far beyond the screen | WoTD3D11Drv | original D3DDrv |
|---|---|---|
| 256 | mip0 (99.2 % red) | mip0 |
| 512 | **mip0** (512) | mip1 (= 256) |
| 1024 | **mip0** (1024) | mip2 (= 256) |
| 2048 | **mip0** (2048) | mip3 (= 256) |

Also VERIFIED: trilinear filtering (a 2048 texture shown ~768 px wide blends mip1/mip2), distance
mip selection identical to D3DDrv (row of six boards), palette colours and orientation identical,
bilinear magnification, 8× anisotropic sampler. Texture cache: each texture created once
(185 textures in the HD scene, 0 static re-uploads). GPU memory 47 MB → **74.6 MB** after the
1024/2048 textures (budget 15.3 GB). Same probe at **1920×1080**: mip0 for all sizes, 114 fps
capped, 127 MB. Multiplayer clients: see below.

## A3 — improvements (only after parity)

| Improvement | Status |
|---|---|
| **True-colour HD texture overrides** (`<game>\HDTextures\<Package>.<Group>.<Name>.png` → RGBA8 + gamma-correct mips, UVs unchanged) | **implemented, VERIFIED**: a 1024 RGBA test image replaced the 256 P8 test texture on screen (12 842 colours in view vs the palette's 256); also used for the Track C base colour |
| 8× anisotropic filtering | already in D3D11Drv (sampler) |
| Bloom, HDR output, MSAA (upstream options) | present, **not validated** in WoT (left off) |
| Normal/roughness maps, improved lighting, SSAO, shader VFX | not implemented: UE1 lighting is baked lightmaps; per-pixel PBR needs a lighting model and engine data the device does not receive (no per-surface normals for meshes in the 226 interface). Not justified before HD art exists |

## Performance

| Case | Result |
|---|---|
| Single player, 120 cap, 1024×768 | 117.8–118.9 fps; p50 8.3 ms, p95 8.3–11.9 ms, p99 8.3–15.1 ms; max 55–64 ms (level start) |
| Uncapped (measurement only) | 1.11 ms average (≈ 900 fps), p99 2.9 ms — and the game clock races, confirming the cap is required |
| 1920×1080, 120 cap | 114.4 fps, 127 MB GPU memory |
| 4 MP clients at once (dedicated server, loopback), default netspeed 2600 | 40.0 fps each — **engine cap = netspeed/64**, not the renderer |
| same with `ConfiguredInternetSpeed=10000` (set by the profile) | **103–106 fps average each** (p50 8.3 ms), 4 clients simultaneously, all exit 0 |

## Multiplayer

The M2 co-op runs (`experiments/M2-coop/RESULTS.md`) used WoTD3D11Drv on every client: **20 dedicated-
server sessions, 66 client processes (1–4 per session), every server and client exited with code 0**,
none timed out (checked from each `session.json` and the `Bound to WoTD3D11Drv.dll` line of every
client log). One extra session ran the original D3DDrv for comparison. Loopback only — this is not
evidence of LAN/Internet play.

## Remaining gaps

Mashadar not observed; the blood decal and screen flash intensities differ slightly from D3DDrv;
upstream Bloom/HDR/MSAA unvalidated; fullscreen mode, alt-tab, resolution change at run time and
non-NVIDIA GPUs untested; real-network play untested; the 16 unknown bytes of WoT's
`URenderDevice` and the PolyFlags bits 14/24 not identified (no visible effect).
