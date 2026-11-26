# WoTD3D11Drv — Direct3D 11 render device for The Wheel of Time (1999)

Milestone 2, Track A. A fork of **dpJudas' D3D11Drv** (`github.com/dpjudas/UT99VulkanDrv`,
commit `a29e9ac0df1c60ad302d91bc3a51ab026c1a307c`, 2025-02-13, **zlib licence** — see
`LICENSE-zlib.txt`) built in its Unreal 226 Gold configuration plus a `WOT` configuration.

## Provenance and licences

| Files | Origin | Licence |
|---|---|---|
| `*.cpp`/`*.h` without a header note | dpJudas' D3D11Drv, unchanged | zlib (Magnus Norddahl) |
| files starting with `// ALTERED SOURCE VERSION` | dpJudas' D3D11Drv, modified by us (every change is inside `#ifdef WOT` or marked `WOT:`) | zlib (clause 2: plainly marked as altered) |
| `WoTCompat.h`, `WoTCompat.cpp` | original work of this project | MIT (see `native/README.md`) |
| Engine headers (Unreal 226 Gold, Epic) | **not in this repository** — copied at build time from the pinned third-party clone into the build folder and patched there (`native/build.py`, `HEADER_PATCHES`) | Epic's terms; never redistributed by us |
| `Core.lib`/`Engine.lib` | generated at build time from the export **names** of the working copy's DLLs (`lib /def`) | — |

## Build

    python native/build.py wotd3d11drv      # → <cache>\build\wotd3d11drv\WoTD3D11Drv.dll

x86 MSVC (`/Zp4 /Zc:wchar_t- /DUNICODE /DUNREALGOLD /DWOT`). The third-party clone must be at the
pinned commit (`<cache>\thirdparty\dpjudas-UT99VulkanDrv`).

## Use (working copy only)

    python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json

Class `WoTD3D11Drv.D3D11RenderDevice`; settings in `[WoTD3D11Drv.D3D11RenderDevice]` of `WoT.ini`.
WoT-specific settings: `FPSLimit` (default 120; keep ≤ 200, the engine runs too fast above),
`StatsEveryFrames` (periodic `WOTD3D11:` evidence lines: fps, frame-time percentiles, texture sizes
created on the GPU, GPU memory). Own diagnostics log: `System\WoTD3D11Drv.log`.

## WoT ABI facts this configuration depends on (all measured, see docs/audits/D3D11_RENDERER_RESULTS.md)

1. Seven Legend `UObject` virtuals after the destructor (header patch).
2. `sizeof(URenderDevice)` = 184 (header patch adds 16 bytes at the end).
3. WoT's `URenderDevice` config booleans (`VolumetricLighting`, `ShinySurfaces`, `Coronas`,
   `HighDetailActors`) are at offsets 88–100 with packed masks, not at the Unreal 226 offsets;
   they are set through the engine's reflection. Writing the 226 capability fields makes WinDrv's
   `ResizeViewport` re-create the device in an endless loop.
4. `ResizeViewport` blit flags `BLIT_OpenGL | BLIT_HardwarePaint` (WinDrv treats `BLIT_Direct3D` as
   DirectDraw).
5. FOV comes from `FSceneNode::Proj` (actor field offsets differ in WoT); `UClient::Brightness` is
   read through reflection (offset 100, equal to the 226 header).
6. Global `new`/`delete` use the engine allocator: no static objects that free memory at DLL
   unload; the static `UClass` is detached before unload.

## Optional materials and normal mapping (Milestone 3.2)

`WoTMaterials.h/.cpp` (original work, MIT): per-texture descriptors
`HDTextures\<Package>.<Group>.<Name>.material.ini` (albedo file, tangent-space normal map,
relief lighting, planar projection) drive a normal-mapped path for BSP surfaces only; every
other surface keeps the original shading (verified bit-identical without descriptors).
Setting `NormalMapping` (default True, inert without descriptors). Format, tangent frame,
lighting model, diagnostics (`WOT_NM_NEUTRAL`, `WOT_NM_DEBUG`, `WOT_NM_MIRROR_U`,
`WOT_FILL_LIGHT`) and measurements: `docs/research/MATERIAL_RENDERING.md`. Changes to upstream
files (`SceneVertex` 64 -> 128 bytes, six shader resources, pixel-shader constant buffer b1,
`Scene.vert`/`Scene.frag`) are inside `#ifdef WOT` or marked `WOT`; `FileResource.cpp` now
carries the altered-source header.

## Milestone 3.3 additions

* `WoTTextureJobs.h/.cpp` (MIT): HD and material maps load on a worker thread (WIC decode + mips
  into VirtualAlloc buffers, no engine calls) and are created on the render thread at `Lock` within
  a 4 ms budget; baked `<name>.dds` caches (BC7 / BC5 / BC4 / RGBA8, full mips, made by
  `python -m wotlab texcache`) are used when they record the PNG's size and write time and the
  device supports the format. Setting `AsyncTextureLoading` (default True).
* `WoTMaterials.*`: 128 material slots; lights selected once per facet; static-light directions
  cached per world vertex; non-static light actors re-read every frame (validated through
  `UObject::GetIndexedObject`); moonlight settings; level polygons for the shadow maps.
* `WoTMoonShadow.cpp` (MIT): moon + zenith orthographic shadow maps from the level model
  (Nodes/Surfs/Verts/Points read at the 226 layout, indices validated, SEH-guarded).
* Settings: `MoonLight` (False), `MoonLightIntensity`, `MoonLightColorR/G/B`, `MoonLightDirX/Y/Z`,
  `MoonLightShadows`, `MoonLightMeshes`, `MoonLightSky`, `MoonLightShadowResolution`,
  `MeshNormalMapping` (False, prototype). See `docs/research/UNIFIED_LIGHTING.md`.
* ABI fact 7: config booleans get engine-chosen bit masks (logged at Init); WOT booleans are
  reduced through their mask, default-on ones are stored as all bits set.
* Diagnostics (process-only): `WOT_NM_DEBUG=4|5|7` (7 = spell light only), `WOT_NM_STRESS`, `WOT_NM_NOCACHE`,
  `WOT_LIST_TEXTURES`, `WOT_GPU_TIMING_EVERY`. Stats lines add CPU-busy/GPU-span percentiles,
  spikes with their causes, CPU memory, draws per frame, static-light cache hits.

## Milestones 4.2-4.3 additions

* `WoTMaterials.*`: spell lights (`CoopLight` actors read by reflection from the level's actor list),
  settings `SpellLights`, `SpellLightIntensity`, `SpellLightQuality` (1-3), `SpellLightShadows`; ground
  mist layer and in-mist light scattering (`WOTLOOK GROUNDFOG`). `docs/research/DYNAMIC_SPELL_LIGHTING.md`.
* `WoTSpellShadow.cpp` (MIT): omnidirectional shadow maps of up to two spell lights and the
  camera-centred character moon-shadow map (`CharacterShadows`), casters = level + last frame's meshes.
* `WoTAmbientOcclusion.cpp` (MIT): third scene target (baked light + depth, opaque pipelines), GTAO-style
  pass, blur, reverse-subtract apply; `AmbientOcclusion` 0-2, `AOIntensity`, `AORadius`.
  `docs/research/AMBIENT_OCCLUSION.md`.
* Console: `WOTLOOK SPELL|AO|AOVIEW|SHADOWS|GROUNDFOG`; every `WOTLOOK` reply reports
  `spell= ao= shadows=` (scripts use `spell=1` to switch off their engine lights).

## Milestone 4.5 additions

* Material constants are per scene node: every 3D draw rebuilds them when its `FSceneNode` differs from
  the one they were built for (`WoTEnsureFrame`; the sky zone is drawn through its own node). Fixes the
  camera-dependent lighting; the stats line reports `scene-node constant refreshes`.
  `docs/research/LIGHTING_STABILITY.md`.
* AO base target is R32G32B32A32 (half-float depth produced false occlusion on pitched walls).
  Process-only diagnostic `WOT_AO_VIEW=1` (occlusion) / `2` (depth).
* AssetPipeline flipbooks: `HDTextures\*.vfx.ini` (written by `wotlab vfx`) maps frame textures
  `<prefix>NN` to cells of true-colour atlases read in place (`vfx:<set>:<frame>` index entries; atlas
  decoded once on the texture worker; `Desaturate`, `Tint`). `docs/research/ASSETPIPELINE_VFX.md`.
