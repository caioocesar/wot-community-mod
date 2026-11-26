# RTX Remix feasibility for The Wheel of Time (1999, UE1 / D3D7)

Research date: 2026-10-13. Web research only. No binaries were downloaded or run, nothing was signed into, and no bot protection was bypassed.
Several ModDB pages returned HTTP 403 to direct fetch. Claims that rest only on search-engine snippets of those pages are labelled LIKELY or lower.

Labels: **VERIFIED** = read directly in a primary source (official docs, the repository, source code, or the maintainer's own words in an issue).
**LIKELY** = consistent secondary sources, or a strong inference from verified facts. **UNKNOWN** = not established.

## Summary table

| # | Question | Answer | Label |
|---|---|---|---|
| 1a | Latest RTX Remix release | `remix-1.5.2` (Runtime 1.5 / Toolkit 1.5), 2026-06-16. Earlier 2026 releases: 1.4.2 (2026-04-21), 1.3.6 (2026-01-27; Toolkit 1.3.6.2, "Remix Logic") | VERIFIED |
| 1b | Licences | rtx-remix umbrella repo: MIT. dxvk-remix (runtime): zlib (DXVK heritage) + MIT. bridge: MIT. toolkit-remix: Apache-2.0 | VERIFIED |
| 1c | Licence of packaged release binaries (DLSS, NRC, etc.) | Not checked. Proprietary NVIDIA SDK components are probably bundled | UNKNOWN |
| 1d | Supported APIs | D3D9 fixed-function is the target. D3D8 works through a bundled d3d8to9 (since 0.5.0). Only "very simple" vertex shaders, experimentally, via vertex capture. No D3D7, OpenGL or D3D10+ | VERIFIED |
| 1e | 32-bit games | Supported. The 32-bit `d3d9.dll` bridge client forwards calls to the 64-bit `NvRemixBridge.exe` and runtime. The bridge code moved into `dxvk-remix/bridge`; the old bridge-remix repo was archived on 2025-05-05 | VERIFIED |
| 1f | GPU | Minimum "any RTX GPU", Windows 10. Recommended RTX 4070 (12 GB), Windows 11. No driver version is stated | VERIFIED |
| 2a | Pre-transformed (XYZRHW / POSITIONT) vertices | **Never ray traced.** The runtime skips them (or treats them as UI if `rtx.preTransformedVerticesIsUI`). Source comment: `TODO(REMIX-760): Support reverse engineering pre-transformed vertices` | VERIFIED |
| 2b | Orthographic draws | Treated as UI by default (`rtx.orthographicIsUI=True`) | VERIFIED |
| 2c | Asset hash | Default asset hash rule is `positions,indices,geometrydescriptor`. Positions in camera space or rebuilt on the CPU every frame give unstable hashes, so the asset cannot be replaced | VERIFIED |
| 3a | Does dxwrapper Dd7to9 do D3D7 to D3D9? | Yes. It converts DirectDraw/Direct3D 1–7 to D3D9; Direct3D support is described as "still limited". Latest release v1.9.8700.25 (12 Oct; the page shows no year, probably 2026). Custom permissive licence (zlib-like) | VERIFIED |
| 3b | Original UE1 D3DDrv under Dd7to9 | The Dd7to9 wiki lists Deus Ex GOTY and Unreal Gold (both UE1 D3DDrv titles) as "Full" (rasterized) | VERIFIED (rasterized only) |
| 3c | D3D7 games ray traced with Remix through dxwrapper | Few and partial: House of the Dead 2, Mount & Blade Warband (DX7 mode), Dungeon Keeper 2 (DX6, modified dxwrapper). Failures or partial results: Arx Libertatis, Bridge Commander, Tux Racer/NFS4 | LIKELY (ModDB snippets) / VERIFIED (GitHub issues) |
| 3d | dgVoodoo2 can feed Remix | **No.** It outputs only D3D11/D3D12 (or WARP); Remix only intercepts D3D9 (or D3D8 through its own d3d8to9) | LIKELY (official site unreachable; secondary sources agree, and the API mismatch is certain) |
| 4a | UE1 + Remix precedent | **D3D9DrvRTX** (James Horsley / mmdanggg2): UT99 469e/436, Unreal 226/227k_12, Deus Ex, Rune, Nerf, HP1, HP2, Brother Bear, Klingon Honor Guard, Undying. v1.10.0 (2025-11-15). **Deus Ex Echelon Renderer** (Onno Jongbloed / onnoj): Deus Ex only, MIT, beta | VERIFIED |
| 4b | How they made UE1 work | A custom render device that submits **world-space BSP batched per zone and texture, with `D3DTS_VIEW` built from `Frame->Coords`, a real perspective `D3DTS_PROJECTION`, per-actor `D3DTS_WORLD`, map lights through fixed-function `SetLight`, sky-zone pass plus anchors, and stable stand-in "hash textures" for procedural textures**. UI is drawn with an orthographic projection | VERIFIED (D3D9DrvRTX source) |
| 4c | Wheel of Time + Remix precedent | None found | VERIFIED (absence in searches) |
| 5 | Verdict | The original D3DDrv → Dd7to9 → Remix chain **will not give path tracing**: UE1 renderers submit vertices transformed on the CPU, and Remix skips XYZRHW draws. The realistic chain is **our own D3D9 fixed-function render device for WoT, modelled on D3D9DrvRTX/Echelon**, under the 32-bit Remix bridge, with dgVoodoo removed from the chain. Feasible but a multi-week engineering project | LIKELY |

---

## 1. RTX Remix: current state

- **Releases (GitHub `NVIDIAGameWorks/rtx-remix` releases page).** VERIFIED.
  - `remix-1.5.2`, 2026-06-16, Runtime 1.5 and Toolkit 1.5. The runtime adds opt-in smooth normals for D3D9 geometry, 32-bit index buffers, PointInstancer GPU culling, a Unity negative-Y projection fix, and crash fixes for Alt-Tab and high bone counts. The release notes mention no new API support (no D3D7).
  - `remix-1.4.2`, 2026-04-21. Softpedia dates it 2026-05-21; GitHub is authoritative. It brought the particle system overhaul and texture hot-reload (Softpedia, secondary).
  - `remix-1.3.6`, 2026-01-27 (Toolkit 1.3.6.2). Introduced "Remix Logic", which lets a mod react to game events through runtime settings (official docs; ixbt.games, secondary).
  - Older: 1.2.4, 1.1.0, 1.0.0, 0.6.0, 0.5.x. The **0.5.0** notes say the d3d8to9 wrapper was added to the runtime package. The **0.6.0** bridge notes include "Compatibility fixes for dxwrapper DX7" and "Remix API forwarding through the bridge, enabling 32-bit games to use the Remix API".
- **Licences.** VERIFIED from repository pages.
  - `NVIDIAGameWorks/rtx-remix`: MIT.
  - `NVIDIAGameWorks/dxvk-remix`: zlib (upstream DXVK) + MIT (`LICENSE`, `LICENSE-MIT`, `ThirdPartyLicenses.txt`).
  - `NVIDIAGameWorks/bridge-remix`: MIT. Archived on 2025-05-05; the code now lives in `dxvk-remix/bridge`.
  - `NVIDIAGameWorks/toolkit-remix`: Apache-2.0.
  - The licence of the packaged release binaries, and any closed SDKs inside them (DLSS, NRC, RTXIO), was not checked. UNKNOWN.
- **Supported APIs.** VERIFIED.
  - Official docs: "RTX Remix is designed for DirectX 8 and 9 games that use a fixed function pipeline." It "doesn't directly support OpenGL or older DirectX versions."
  - "DirectX 9.0c games are usually mostly shader-based and probably won't work."
  - Wrappers "can introduce more issues" but have worked for some non-DX9 games.
  - "Games released between 2000 and 2005 are the most likely to be compatible."
  - Shaders: experimental support for "very simple vertex shaders" through the `rtx.useVertexCapture` option, which injects code to capture post-VS positions. Pixel-shader-driven content is not supported in general (FAQ "Why are shaders hard to path trace").
- **32-bit games.** The bridge client `d3d9.dll` (x86) intercepts D3D9 calls and forwards them over shared-memory queues to `NvRemixBridge.exe` (x64), which hosts the 64-bit runtime. Some games need `NvRemixLauncher32.exe` or injection. "Many D3D9 functions are unimplemented" in the bridge. VERIFIED (bridge-remix README).
- **GPU.** Minimum: any RTX GPU, Windows 10. Recommended: RTX 4070 12 GB, i7-13700K / Ryzen 7 7700X, 32 GB RAM, Windows 11. No driver minimum is listed. VERIFIED (official requirements page). Valve's wiki quotes an RTX 3060 Ti minimum, but that figure appears to come from a specific RTX Remix game's store page. LIKELY not a platform requirement.

## 2. Formal compatibility requirements and their reasons

The sources are the official docs, the runtime option list (`RtxOptions.md`) and the runtime source (`src/d3d9/d3d9_rtx.cpp`, `rtx_options.h`).

| Topic | What Remix does or needs | Label |
|---|---|---|
| Fixed function | Remix rebuilds the scene from standardized FF data: vertex buffers, `SetTransform` World/View/Projection, `SetTexture`, texture stages and `SetLight`. Shader games give no standard scene description. | VERIFIED |
| Transforms | The runtime reads `D3DTS_VIEW` → `worldToView`, `D3DTS_PROJECTION` → `viewToProjection`, `D3DTS_WORLD` → `objectToWorld`. Options cover fused world-view matrices (`FusedWorldViewMode` None/View/World), `zUp`, `leftHandedCoordinateSystem` and `correctProjectionYFlip`. | VERIFIED |
| Pre-transformed vertices | `if (vertexDecl HasPositionT)`: with `preTransformedVerticesIsUI` → rasterized as UI; otherwise rasterized and skipped, with the log line "Skipped drawcall, using pre-transformed vertices which isn't currently supported" (`TODO(REMIX-760)`). **Why:** XYZRHW positions are already in screen space after the perspective divide. The world position, object identity and camera cannot be recovered without reverse-projecting each vertex, so no BLAS can be built. | VERIFIED |
| Camera-space vertices with identity world/view | Ray tracing technically works, because positions are projected by a real projection matrix. But every vertex position changes whenever the camera moves, so the position-based geometry hashes change every frame. Lights and replacements cannot attach to anything stable. Echelon's README describes the original Unreal renderer this way: "giant vertex soup", already "transformed into view space", where "lighting never looks right". | VERIFIED (Echelon README) / LIKELY (hash mechanism) |
| Draw-call hashing | `geometryAssetHashRuleString` default is `positions,indices,geometrydescriptor`; the generation rule adds `texcoords,vertexlayout,vertexshader`. Texture hashes key materials and categories. The "Geometry Hash" debug view shows instability as colour changes. "Anchor assets" are the documented workaround for unstable hashes. | VERIFIED |
| CPU-rebuilt dynamic geometry | "Software animation (apply skinning on the CPU) - this will flicker"; hardware skinning is stable; "Remix still can't actually replace an animated mesh". UE1 vertex-animated meshes (LODMesh), particles and procedural geometry fall into this class. | VERIFIED |
| Multitexture / lightmaps | `lightmapTextures` category ("baked static lighting ... in older games"), `ignoreLastTextureStage` (drops a final-stage lightmap) and the "Ignore Baked Lighting" category. UE1 draws lightmaps and fog maps as extra passes or stages, which must be tagged or dropped so the path tracer can relight. | VERIFIED |
| Sky | `skyBoxTextures` / Sky category (no parallax), `rtx.skyAutoDetect`, `skyReprojectToMainCameraSpace`. UE1 sky zones are separate scenes rendered from a different origin, so they need their own handling (see section 4). | VERIFIED |
| UI detection | `orthographicIsUI` (default on; projection `[3][3]==1` and no Z-write), the `uiTextures` / World UI category, and `preTransformedVerticesIsUI`. | VERIFIED |
| Camera detection | The runtime classifies cameras from the transforms (`CameraType`, `m_seenCameraPositions` heuristics, `skipObjectsWithUnknownCamera`). dxwrapper issue #472: one Dd7to9 test build stopped the black screen, but "Remix [was] unable to detect a camera". | VERIFIED |

## 3. Paths for pre-D3D9 games

### 3.1 dxwrapper (elishacloud) — Dd7to9 / D3d8to9

- **What it does.** It converts "DirectDraw/Direct3D 1–7 to Direct3D 9" (Dd7to9). D3d8to9 embeds crosire's d3d8to9. The wiki says "most of the DirectDraw APIs have been implemented" while Direct3D support is "still limited". VERIFIED (README and wiki).
- **State.** Latest release v1.9.8700.25, marked "Latest", dated "12 Oct" without a year (probably 2026).
  - v1.8.8600.25 added GPU handling for all `ProcessVertices` calls and fixed `TransformVertices()`.
  - v1.9 added a native vertex declaration for `D3DFVF_LVERTEX7`.
  - The release notes shown mention no RTX Remix-specific feature.
  - VERIFIED.
- **Licence.** Custom permissive licence by Elisha Riedlinger (zlib-like: no misrepresentation, mark altered versions, keep the notice). Third-party parts are d3d8to9 (BSD-style), Detours/DirectXMath (MIT) and MemoryModule (MPL-2.0). VERIFIED.
- **Dd7to9 3D compatibility list.** "Full": Midtown Madness, Tomb Raider 3, SimCity 3000, **Deus Ex GOTY**, **Unreal Gold**. "Partial": Return to Krondor, Ultima IX, Vampire: TM, Soul Reaver. These ratings mean rasterized play, not Remix. VERIFIED.
  - LIKELY implication: the WoT D3DDrv, which comes from the same UE1 D3D7 lineage, would probably also run rasterized under Dd7to9.
- **Documented D3D7-era games with Remix through dxwrapper:**
  - *The House of the Dead 2*: `Dd7to9=1`; "playable but with massive framedrops sometimes". LIKELY (ModDB snippet; the page 403s).
  - *Mount & Blade: Warband* (DX7 render mode): DX7 dxwrapper binaries with shaders, lighting and AA off; tested 2026-03-13; "some of the textures are broken". LIKELY (ModDB snippet).
  - *Dungeon Keeper 2* (DX6): a **modified** dxwrapper; first path tracing on 2026-01-19, described as "first successful RTX Remix implementation on a true DirectX 6 title". LIKELY (ModDB snippet).
  - *Arx Fatalis / Arx Libertatis*: elishacloud advised `Dd7to9` because "RTX Remix only supports Direct3D9", and later fixed `SetRenderTarget`. Arx Fatalis became "fully supported" under dxwrapper in Sep 2024, but under Remix the interactable objects did not render. VERIFIED (dxwrapper #205).
  - *Star Trek: Bridge Commander*: Remix 1.0 crashed with Dd7to9; the issue was closed as not planned. VERIFIED (rtx-remix #751).
  - *Tux Racer (through AltOGL) and NFS4*: black screen, then "no camera" in a test build. The issue is still open; the maintainer blames dxvk/Remix. VERIFIED (dxwrapper #472, opened 2025-12-18).
  - The official docs point to a "Wrapper list" in the RTX Remix Showcase Discord. Not accessed, because it needs a sign-in. UNKNOWN.
- **Key technical point for UE1.** Dd7to9 translates calls one-to-one. It does not reverse-engineer world space. If a D3D7 game draws `D3DFVF_XYZRHW` (D3DTLVERTEX), the D3D9 stream is still XYZRHW, and Remix skips it (section 2). LIKELY.
  - The only D3D7 games that work with Remix are those that use D3D7's own transform pipeline (`SetTransform` + `D3DFVF_XYZ`), which Dd7to9 can forward as FF D3D9.

### 3.2 Other D3D7 → D3D9 paths

- **D7VK** (WinterSnowfall). A DXVK fork that implements D3D3/5/6/7 on DXVK's D3D9 backend, for Wine/Linux. v2.1 shipped 2026-08-14 and v2.3 entered maintenance mode. It is an in-process fork, not a D3D9 call stream into a separate `d3d9.dll`, so it cannot feed dxvk-remix without engineering work. LIKELY (secondary; not inspected).
- **AltOGL** (OpenGL → D3D) was used together with dxwrapper in issue #472. Irrelevant here because WoT already offers D3D.
- No other maintained "ddraw/d3d7 → d3d9" wrapper with documented Remix use was found. UNKNOWN beyond dxwrapper.

### 3.3 dgVoodoo2

- It wraps Glide 2.11–3.1, DirectDraw/Direct3D 1–7, D3D8.1 and D3D9.
- It outputs **Direct3D 11/12** (feature levels 10.0–12.0) or MS WARP.
- There is no D3D9 output, so Remix (which hooks `d3d9.dll`) never sees a call. Remix's own output is Vulkan, so dgVoodoo cannot sit "after" it either.
- **Confirmed incompatible as a Remix feed.** LIKELY: dgVoodoo's official site could not be fetched (404), so this rests on the GamePressure v2.87.2 listing and Dege's VOGONS release notes. The API mismatch itself is certain.
- Practical consequence: the Remix experiment needs a separate install profile without the dgVoodoo DLLs, because both install a `d3d9.dll`/`ddraw.dll`-style proxy in the game folder.

## 4. Unreal Engine 1 + RTX Remix precedents

### 4.1 D3D9DrvRTX — James Horsley (GitHub `mmdanggg2/D3D9DrvRTX`, formerly GitLab)

- **Status.** Active. v1.10.0 on 2025-11-15. Earlier releases: 1.9.0 (May), 1.8.0 (Apr), 1.7.x (Mar), 1.6.0 (Nov), back to 1.2.1. VERIFIED.
- **Games.** UT99 (OldUnreal 469e/469d, 436), Unreal (227k_12, 226), Deus Ex 1112fm, Nerf Arena Blast, Rune 107, Harry Potter 1 and 2, Brother Bear, Klingon Honor Guard, Clive Barker's Undying 1.1. **Wheel of Time is not supported**, and the `UE1-sdks` submodule has no WoT SDK folder. VERIFIED.
- **Base.** Chris Dohnal's UTGLR D3D9Drv, "heavily modified to better support Remix". Requires Remix ≥ 0.6. VERIFIED.
- **Technique, read from the source (`Src/D3D9Render.cpp`, `Src/D3D9RenderDevice.cpp`).** VERIFIED.
  - Bypasses UE1's per-frame CPU transform. At level load it walks `Model->Nodes` and builds cached "facets" of **world-space** points (`model->Points(vert.pVertex)`), grouped by surface, **zone**, texture and flags.
  - `startWorldDraw` sets `D3DTS_VIEW` with `XMMatrixLookToLH` from `Frame->Coords.Origin`, `ZAxis` and `-YAxis`, and a perspective `D3DTS_PROJECTION` (near 0.5, far 65536). `D3DTS_WORLD` is identity for BSP and an actor matrix for movers, meshes and sprites.
  - `endWorldDraw` switches to an orthographic projection with identity view and Z off for UI, which Remix classifies as UI.
  - Map lights go through **fixed-function `SetLight`/`LightEnable`**, with a brightness/radius approximation formula. Per-level `rtx.*` config is set through the Remix API (`SetConfigVariable`).
  - The view model is flagged by lowering `MaxZ` to 0.1, a hint Remix uses for view-model detection.
- **Release-note history of UE1 problems and fixes.** VERIFIED.
  - Level geometry split by zone (1.6, which changed hashes).
  - Sky boxes rendered for Remix plus a sky "anchor" mesh at the camera (1.6); skybox reprojection off by default (1.7).
  - Pulsing and flickering light types (1.6).
  - Masked textures with bad alpha (1.2.1, 1.9).
  - Ghosting of weapons and actors (1.2.1).
  - Environment-mapped UVs (1.5).
  - Procedural textures with unstable hashes, replaced by static "hash textures" with a blacklist (1.3/1.4/1.8).
  - Smoothed mesh normals (1.3).
  - `NonSolidTranslucentHack` so lights shine through non-solid BSP (1.7).
  - Custom static meshes, particles and terrain for Unreal 227 (1.7).
  - A crash on remix-1.0.0 with per-level config variables (needs a later Remix).
- **Licence.** **No licence file or statement** in the repository or README, so by default all rights are reserved. It derives from Dohnal's code, which also has no stated licence ("Copyright 2002-2010 Chris Dohnal"), and is built against Epic/OldUnreal SDK headers. Suitable as a technical reference; reuse or redistribution of its code is unclear. VERIFIED (absence).

### 4.2 Deus Ex Echelon Renderer — Onno Jongbloed (GitHub `onnoj/DeusExEchelonRenderer`)

- A fixed-function D3D9 renderer written from scratch for Remix, drawing on Kentie's D3D10 and Dohnal's D3D9 renderers. **MIT**, © 2024 Onno Jongbloed. VERIFIED.
- What it addresses: "Vertex transformation was done in software, and then pushed to the GPU as a giant vertex soup" already in view space. It passes the map's real lights to Remix and keeps level geometry stable while walking. Movers such as doors are the exception. VERIFIED.
- Known limits:
  - Object meshes are not stable and "cannot be replaced efficiently (yet)".
  - Deus Ex has no skeletal animation; each frame is a new mesh, so animated meshes probably cannot be replaced. The author is investigating generating skeletons from frame data.
  - Only the "disco" light effect is implemented.
  - Spotlight accumulation bug in the released Remix.
  - "Beta"; hobby-scale maintenance.
  - VERIFIED.
- News coverage: v0.2.3 improved lighting fidelity, added Gouraud shading, and made the player cast shadows and appear in reflections (DSOGaming, secondary).

### 4.3 Other UE1 items

- **Plain UTGLR D3D9Drv** (Dohnal; UT/DX/Rune, v1.3, source available, no licence stated) and the **OldUnreal 469 D3D9Drv**: these submit camera-space vertices. Remix may load and partially ray trace, but hashes are unstable and lighting is wrong. That is exactly why D3D9DrvRTX and Echelon exist. LIKELY (inferred from the Echelon README and the D3D9DrvRTX rationale; no direct test report found).
- **"UnrealRTX"** (ModDB `mods/unrealrtx`): a Remix overhaul for Unreal. Per a snippet, the author replaced most point lights with emissive, rect, cylinder and distant lights. The page returns 403, so the renderer used and the author were not verified. UNKNOWN details.
- **Rune, Undying, Klingon Honor Guard, HP1/HP2, Nerf, Brother Bear**: all covered only through D3D9DrvRTX. VERIFIED (as supported targets, not quality).
- **Wheel of Time.** No Remix precedent found.
  - A community **DirectX 11 renderer for WoT** exists: darknovismc (Marcin Nowicki), v1.6.2, 2021-01-08, closed source, no licence stated. It shows that a third-party `URenderDevice` for WoT's engine build is practical. VERIFIED (existence) / LIKELY (implication).
  - VOGONS posts confirm WoT ships `D3DDrv` and `OpenGLDrv` and works with v333. Secondary.

## 5. Feasibility verdict for WoT (D3D7 D3DDrv, engine ~v333)

### Chain A — original `D3DDrv.dll` (D3D7) → dxwrapper Dd7to9 → Remix bridge (x86) → dxvk-remix (x64)

- **Expected result: rasterized game with the Remix overlay; little or no path tracing.** LIKELY.
- Why:
  1. UE1 render devices receive geometry that the engine has already transformed and clipped on the CPU (`FTransTexture` / screen coordinates). The original D3D7 D3DDrv almost certainly submits `D3DTLVERTEX`/XYZRHW. Remix's D3D9 path skips XYZRHW draws (VERIFIED in source). This is the main blocker and cannot be fixed by configuration.
     - The exact FVF of WoT's D3DDrv was **not verified**. We could check it with a non-invasive API trace (for example the dxwrapper log or a PIX-style capture) of the existing install, without modifying it.
  2. Even if it emitted camera-space XYZ, the per-frame vertex soup gives no stable hashes or lights.
  3. Dd7to9's Direct3D side is "still limited", and D3D7-with-Remix reports are mostly partial or broken.
- Value: a cheap one-hour smoke test. Look for the log line "Skipped drawcall, using pre-transformed vertices" to confirm the diagnosis. Do not invest beyond that.

### Chain B (recommended) — our own `D3D9DrvWoT`/RTX render device (32-bit DLL, D3D9 fixed function) → Remix bridge → dxvk-remix

The device is modelled on D3D9DrvRTX (technique reference) and Echelon (MIT, safest code reference). Requirements:

- **World-space submission.** Cache BSP (`Model->Nodes/Surfs/Points/Verts`) per zone and texture at level load; set a real `D3DTS_VIEW` from `Frame->Coords`, a perspective `D3DTS_PROJECTION`, and per-actor `D3DTS_WORLD` for movers and meshes. Draw UI and HUD in orthographic mode.
- **Lights.** Export UE1 `ALight` actors via `SetLight` (or the Remix API), with a radius/brightness mapping and light-effect types (pulse, flicker).
- **Sky.** A sky-zone pass plus a sky anchor or sky texture tagging.
- **Lightmaps and fog.** Draw them as a separate tagged stage, or drop them (`lightmapTextures`, `ignoreLastTextureStage`, Ignore Baked Lighting).
- **Procedural and animated textures.** WoT has many (fire, water, ter'angreal effects), so they need stable "hash textures".
- **Masked, translucent and modulated surfaces.** Correct alpha-test and blend states.
- **Mesh actors.** UE1 vertex-animated meshes are rebuilt on the CPU and are not replaceable by Remix today. Static props (one frame) can be stable if drawn in object space with a world matrix. Characters would need either an engine-side skeleton reconstruction (an Echelon research item) or anchor-based replacement.

**Blockers and risks, roughly in order:**

1. **WoT SDK/ABI.**
   - Building a `URenderDevice` needs headers matching WoT's Core/Engine (Legend's fork, ~v333) and the exact vtable and struct layouts (`FSceneNode`, `FSurfaceInfo`, `FTextureInfo`, `UModel`).
   - D3D9DrvRTX's `UE1-sdks` has no WoT folder.
   - The darknovismc D3D11 renderer proves this is possible, but it is closed source. Header availability or reconstruction for WoT is UNKNOWN.
   - It is the main schedule risk. The project's rule against reading embedded script text also constrains reverse engineering, so we would stay at the C++ ABI level only.
2. **Licensing.**
   - Remix is fine for private use (MIT/zlib/Apache source; release binaries' terms UNKNOWN).
   - D3D9DrvRTX and Dohnal's code have **no licence**, so use them as a reference only.
   - Echelon is MIT and reusable with attribution.
   - Epic/Legend headers are not redistributable, which matters only if the renderer were shared publicly.
3. **WoT-specific rendering.** Legend's particle/effects systems, spell effects, ter'angreal visuals, mirrors and warp zones, and volumetric fog. Remix handles portals and mirrors poorly unless they are drawn as normal geometry. These need per-feature handling or tagging. UNKNOWN effort.
4. **Animated characters** cannot be replaced in Remix (VERIFIED limitation). Path tracing of them works; replacing them does not.
5. **Runtime environment.**
   - 32-bit game → bridge (VERIFIED supported).
   - Remove dgVoodoo for this profile.
   - Some games need `NvRemixLauncher32.exe`.
   - Unimplemented D3D9 calls in the bridge must be avoided; keep the device to a simple FF subset.
   - Needs an RTX GPU.
   - Runs a visible game window, so follow the owner's no-windows-on-monitor rule (invisible desktop) for tests.
6. **Remix version churn.** Pin a release; D3D9DrvRTX notes crashes tied to specific Remix versions.

**Bottom line.**

- RTX Remix for WoT is **technically feasible only through a new Remix-oriented D3D9 render device** (Chain B), following a now-proven UE1 pattern used in 10 UE1 games.
- Translating the stock D3D7 renderer (Chain A) is a dead end for ray tracing.
- dgVoodoo2 is incompatible with Remix by design.
- Effort is dominated by obtaining or reconstructing the WoT engine headers/ABI and by WoT-specific effects. That is weeks of work, not days. LIKELY.

## Sources

### Official / primary
- RTX Remix releases (1.5.2, 1.4.2, 1.3.6, 0.6.0, 0.5.0 notes): https://github.com/NVIDIAGameWorks/rtx-remix/releases ; https://github.com/NVIDIAGameWorks/rtx-remix/releases/tag/remix-1.5.2 ; https://github.com/NVIDIAGameWorks/rtx-remix/releases/tag/remix-0.6.0
- rtx-remix repo (MIT, DX8/9 FF scope): https://github.com/NVIDIAGameWorks/rtx-remix
- dxvk-remix repo (zlib + MIT, bridge folder): https://github.com/NVIDIAGameWorks/dxvk-remix
- bridge-remix (MIT, archived 2025-05-05): https://github.com/NVIDIAGameWorks/bridge-remix
- toolkit-remix (Apache-2.0): https://github.com/NVIDIAGameWorks/toolkit-remix
- Runtime source, pre-transformed and UI handling: https://raw.githubusercontent.com/NVIDIAGameWorks/dxvk-remix/main/src/d3d9/d3d9_rtx.cpp
- Runtime options: https://raw.githubusercontent.com/NVIDIAGameWorks/dxvk-remix/main/RtxOptions.md ; https://raw.githubusercontent.com/NVIDIAGameWorks/dxvk-remix/main/src/dxvk/rtx_render/rtx_options.h
- Compatibility docs: https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/introduction/intro-compatibility.html
- Requirements: https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/introduction/intro-requirements.html
- FAQ: https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/remix-faq.html
- Render categories: https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/toolkitinterface/remix-toolkitinterface-categories.html
- Legacy wiki (marked outdated): https://github.com/NVIDIAGameWorks/rtx-remix/wiki/Compatibility ; https://github.com/NVIDIAGameWorks/rtx-remix/wiki/runtime-user-guide
- rtx-remix issue #751 (Bridge Commander + Dd7to9 crash): https://github.com/NVIDIAGameWorks/rtx-remix/issues/751
- dxwrapper: https://github.com/elishacloud/dxwrapper ; releases https://github.com/elishacloud/dxwrapper/releases ; Dd7to9 wiki https://github.com/elishacloud/dxwrapper/wiki/DirectDraw-to-Direct3D9-Conversion
- dxwrapper issues: #205 (Arx Fatalis / Remix) https://github.com/elishacloud/dxwrapper/issues/205 ; #472 (Remix black screen / no camera) https://github.com/elishacloud/dxwrapper/issues/472
- D3D9DrvRTX: https://github.com/mmdanggg2/D3D9DrvRTX ; README https://raw.githubusercontent.com/mmdanggg2/D3D9DrvRTX/master/README.md ; releases https://github.com/mmdanggg2/D3D9DrvRTX/releases ; source https://raw.githubusercontent.com/mmdanggg2/D3D9DrvRTX/master/Src/D3D9Render.cpp , https://raw.githubusercontent.com/mmdanggg2/D3D9DrvRTX/master/Src/D3D9RenderDevice.cpp ; SDKs https://github.com/mmdanggg2/UE1-sdks ; old GitLab https://gitlab.com/mmdanggg2/d3d9drvrtx
- Deus Ex Echelon Renderer: https://github.com/onnoj/DeusExEchelonRenderer (README)
- UTGLR (Dohnal): https://www.cwdohnal.com/utglr/
- Microsoft, transformed and lit vertices (XYZRHW bypasses W/V/P): https://learn.microsoft.com/zh-cn/previous-versions/ms892065(v=msdn.10)

### Secondary (community / press; treat with care)
- DSOGaming, UT99 RTX Remix mod (Horsley, D3D9Drv-based): https://www.dsogaming.com/mods/unreal-tournament-99-rtx-remix-path-tracing-mod-released/
- DSOGaming, Deus Ex RTX Remix v0.2.3: https://www.dsogaming.com/mods/deus-ex-rtx-remix-mod-v0-2-3-released-improving-the-quality-of-the-path-tracing-lighting/
- OverClock3D on Echelon: https://overclock3d.net/news/software/modder-creates-echelon-renderer-for-deus-ex-for-this-incredible-rtx-remix/
- ModDB rtx.conf for HotD2 (Dd7to9/D3d8to9 guidance): https://www.moddb.com/downloads/rtxconf-file-for-rtx (403 on direct fetch; snippet only)
- ModDB Mount & Blade Warband RTX: https://www.moddb.com/rtx/view/mount-blade-warband (snippet only)
- ModDB Dungeon Keeper 2 RTX: https://www.moddb.com/rtx/view/dungeon-keeper-2 (snippet only)
- ModDB UnrealRTX: https://www.moddb.com/mods/unrealrtx (snippet only)
- ModDB RTX compatibility hub: https://www.moddb.com/rtx/
- Softpedia RTX Remix changelog: https://www.softpedia.com/progChangelog/NVIDIA-RTX-Remix-Changelog-270480.html
- ixbt.games on Remix Logic: https://ixbt.games/en/news/2026/01/07/nvidia-predstavila-rtx-remix-logic-novaia-era-modifikacii-klassiceskix-igr.html
- Valve Developer wiki, RTX Remix: https://developer.valvesoftware.com/wiki/RTX_Remix
- dgVoodoo2 v2.87.2 listing (output APIs): https://www.gamepressure.com/download/dgvoodoo2-v2834-tools/z314473 ; Dege release notes on VOGONS: https://www.vogons.org/viewtopic.php?p=1413822
- WoT DirectX 11 renderer (darknovismc): https://www.gamepressure.com/download/the-wheel-of-time-directx11-renderer-v162-mod/zf12cc6
- VOGONS, WoT renderers / v333: https://www.vogons.org/viewtopic.php?p=275121 ; Vogons on Remix and CPU-side T&L: https://www.vogons.org/viewtopic.php?p=1407042
- D7VK coverage: https://www.linuxcompatible.org/story/d7vk-23-releases-as-earlydirect3d-translation-layer-enters-maintenance-mode/ ; https://en.wikipedia.org/wiki/DXVK

### Not accessed
- The RTX Remix Showcase Discord "wrapper list" (requires sign-in).
- ModDB pages other than through search snippets (HTTP 403).
- The dgVoodoo official site (404 at the URL tried).
