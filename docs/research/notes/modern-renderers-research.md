# Modern render devices for The Wheel of Time (1999): candidates, licences, and the ABI question

Research date: 2026-10-13. Scope: web research plus read-only inspection of shallow clones. Nothing was built,
executed or downloaded as a binary. No proprietary code was copied: this report contains only facts (names,
signatures, licence terms, file layouts).

Labels used: **VERIFIED** (seen in the source/licence file or the primary page), **LIKELY** (strong indirect
evidence), **UNKNOWN** (not established), **CONFLICT** (sources disagree).

---

## 1. Summary table

| # | Candidate | Source | Licence (redistribute and modify in a free mod?) | Targets (verified) | API | Textures | Size / build | WoT evidence | Fit for WoT |
|---|---|---|---|---|---|---|---|---|---|
| 1 | **darknovismc D3D11Drv** v1.6.1/1.6.2 (Marcin Nowicki) | **Closed.** No repository found; binaries on ModDB/GamePressure only | **None stated.** We cannot redistribute or modify it. Derived from Kentie D3D10 (which states no licence either) | UT, Unreal Gold, Rune (1.07 / "Classic"), Deus Ex; a "WoT" listing exists at v1.6.2 (2021-01-08) | D3D11 (needs the VC++ 2010 x86 runtime) | FHD, HDR, ASSAO/HBAO, SSR, tessellation, POM (claimed) | n/a | Only renderer **claimed** for WoT. The GamePressure WoT page only says to copy the DLL "depending which game you have installed", with Rune as the example. **It does not explicitly say WoT uses the Rune build** (see §2.1) | Test as an end-user option only. Not a base for our code |
| 2 | **ICBINDx11Drv** (Metallicafan212 / Andrew Lamontagne) | github.com/metallicafan212/ICBINDx11Drv (fork at OldUnreal/ICBINDx11Drv) | **MIT** (VERIFIED). Robin-map is also MIT | HP2 "New Engine" (primary), OldUnreal UT 469 (only build chain), Unreal 227 extensions. `DX11_RUNE` and `DX11_DX` macros exist but are "not implemented, but planned" | D3D11 (FL 10.0 to 11.x shader sets), D2D text | Up to 16384 (`D3D11_REQ_TEXTURE2D_U_OR_V_DIMENSION`); P8 (GPU shader P8ToRGBA), RGBA8, BC1 to BC7, RGBA16/32F, RGB10A2 | About 15.5k lines (Src+Inc); VS2022, Windows 10 SDK, builds against the UT 469 SDK only | None | Licence is excellent, but the code is HP2/469-centric. A WoT port means adding a new game macro and stripping 469/HP2 extensions |
| 3 | **dpJudas UT99VulkanDrv** (VulkanDrv, D3D11Drv, D3D12Drv; Magnus Norddahl) | github.com/dpjudas/UT99VulkanDrv (last push 2025-02); active upstream is the fork **OldUnreal/UT99VulkanDrv** (HEAD 2026-10-07) | **zlib** for the VulkanDrv/D3D11Drv/HRTFAudio folders (VERIFIED). The `Thirdparty/ut432pubsrc` folder is under Epic's non-commercial terms | UT 469c+ (469 SDK), **plus `DeusExRelease` and `UnrealGoldRelease` (226) configs** with their own header sets | Vulkan, D3D11 (+OpenXR VR), D3D12 | Up to 16384 (D3D11 limit check); P8 converted on the CPU to RGBA8; on non-469 builds P8, RGBA7, RGB16, DXT1, RGB8, RGBA8; on 469 BC1 to BC7, ASTC/ETC and more | D3D11Drv about 12.2k lines, VulkanDrv about 10.5k (excluding ZVulkan). VS2022 (v143) | None | **Best base.** It already shows how to target three header sets (469, DeusEx, 226) with only a handful of `#if`s. See §5 |
| 4 | **UTGLR** (Chris Dohnal): OpenGL and D3D9 for UT, Deus Ex, Rune | Source zips at cwdohnal.com/utglr (utglr37src.zip, utd3d9r13src.zip). Third-party git copy: github.com/10-p/utglr-copy | **No licence of its own.** Files carry "Copyright 1997-1999 Epic Games, All Rights Reserved" (derived from Epic's OpenGLDrv public source) plus "Copyright 2002-2010 Chris Dohnal". Effectively the Epic non-commercial pubsrc terms. Redistributing modified source is grey | UT 436, Deus Ex 1112fm, Rune 1.07 (build macros `UTGLR_DX_BUILD`, `UTGLR_RUNE_BUILD`, `UTGLR_UNREAL_227_BUILD`) | OpenGL 1.x with ARB programs; D3D9 | S3TC/DXT1, 32-bit, GL max size | About 9.8k lines (OpenGL.cpp/.h); MSVC9 projects; needs **UT 432 headers** | Not WoT; Rune build is the closest data point | Reference only, for Rune-specific behaviour (§4). Not a licence-clean base |
| 5 | **Kentie D3D10Drv** v29 (Marijn Kentie, 2009 to 2015) | Source zips at kentie.net/article/d3d10drv (page 2: `files/src`, `files/src/games.zip`). Git copy of a port: github.com/SuiMachine/khg-d3d10drv | **No licence stated** by Kentie (VERIFIED on his page). The KHG fork declares MIT under Sui's own copyright. That is a relicensing claim whose basis is not established | Unreal 226, UT 436, Deus Ex 1112fm, Rune 1.07 / HoV 1.08 (a 1.00 build on request). "NOT compatible with Rune Classic". KHG port | D3D10 (SM4 .fx) | S3TC, external .dds overrides, HDR, bump/POM; fixed a crash on 4096² textures | About 6k lines; VS2008 (original) | Our M0.5 audit: does not work with WoT | Reference only; licence unclear |
| 6 | **OldUnreal XOpenGLDrv** (Smirftsch et al.) | github.com/OldUnreal/XOpenGLDrv (public; HEAD 2026-10-03) | **BSD-3-Clause** (VERIFIED), glad MIT | Unreal 227, UT 469 only (`ENGINE_VERSION`, `UNREAL_TOURNAMENT_OLDUNREAL`, `UNREAL_OLDUNREAL`) | OpenGL 4 core / ES | High-res, BC formats, mip generation (`AlwaysMipmap`, `GenerateMipMaps`), detail and macro textures | About 12.8k lines excluding glad; VS projects for 227 and 469, CMake via the 469 SDK | None | Licence fine, but deeply tied to 227/469 engine extensions. Port effort is high |
| 6b | OldUnreal **D3D9Drv / OpenGLDrv in 469** | Ship as binaries in the 469 patches ("updated versions of Chris Dohnal's UTGLR OpenGLDrv and D3D9Drv") | No separate public repository found. Licence terms are those of the patch/Epic ToS | UT 469 | D3D9 / GL | n/a | n/a | None | Not usable |
| 6c | OldUnreal **FruitCompanyRenderer** | github.com/OldUnreal/FruitCompanyRenderer | BSD-2-style (VERIFIED) | UT 469e / 227k (needs "full source code access") | Metal (macOS) | P8, BC formats | Small | None | Not relevant (macOS) |
| 7 | WoT-specific renderer projects | None found besides darknovismc's WoT listing | n/a | n/a | n/a | n/a | n/a | SurrealEngine (zlib) **detects** WoT v333 (GOG) but does not run it | No open-source WoT renderer exists (LIKELY) |
| 8 | Headers | Epic UT 432 pubsrc (github.com/wrstone/ut432pubsrc, also bundled in UT99VulkanDrv), Unreal 226 Gold and Deus Ex headers/libs (bundled in UT99VulkanDrv), OldUnreal 469 SDK (release asset), hanfling's KHG headers (in khg-d3d10drv) | Epic: "personal, non-profit enjoyment; may not sell or commercially exploit". 469 SDK terms not checked (zip not downloaded) | n/a | n/a | n/a | n/a | **No public WoT C++ headers** (LIKELY; nothing found) | We must build WoT headers ourselves (§6) |

**Bottom line:** the most practical route is to fork **dpJudas's D3D11Drv** (zlib, about 12k lines, already
multi-header) and add a `WOT` configuration. It would build against **our own WoT-matched headers**, derived from
the UT 432 / Unreal 226 public headers and validated against the export tables of WoT's DLLs, with import libraries
generated from those exports. ICBINDx11Drv (MIT) is the second choice. UTGLR and Kentie are references only.
darknovismc's DLL is a user-side test, not a codebase.

---

## 2. Candidate details

### 2.1 darknovismc D3D11Drv (Marcin Nowicki)
- **Source:** no public repository or source download found. Searches covered GitHub, the web, and the ModDB
  description as quoted by search engines. ModDB returned HTTP 403 to the fetcher; no bypass was attempted.
  OldUnreal's UT 469 README lists it as "Darknovismc's D3D11Drv (available on moddb)", next to the two
  open-source D3D11 renderers, and does not mention source.
- **Licence:** none stated anywhere seen. Treat it as all-rights-reserved freeware. We must not modify or
  redistribute it.
- **Lineage:** "The predecessor of renderer was developed originally by Marijn Kentie in 2009 for DirectX 10
  support". The author ported it to DX11 and fixed frame-rate problems.
- **Versions:** v1.6.1 for UT, Unreal, Rune; v1.6.2 listings for **The Wheel of Time** and for **Rune Classic**
  (2021-01-08). The Rune Classic listing says it was tested only with Rune 1.07, and that the GOG edition does not
  work.
- **WoT build: CONFLICT / UNKNOWN.** The GamePressure WoT page tells users to copy the `d3d11drv.dll` "from the
  matching game folder", with "Rune" as the example. It does **not** explicitly state that WoT uses the Rune DLL;
  that is an inference. If WoT does run on the Rune build, that would be strong evidence that WoT's
  `URenderDevice` vtable and `FTextureInfo` match Rune's. Our own audit
  (`WheelOfTimeMod/docs/audits/graphics-feasibility.md`) lists it as "LIKELY works, highest-value first test",
  still untested.
- **Features (claimed):** FHD, ASSAO/HBAO, SSR, tessellation, HDR, POM. Needs the VC++ 2010 x86 runtime.

### 2.2 ICBINDx11Drv, "I can't believe it's not D3D11Drv" (Metallicafan212)
- Repo `metallicafan212/ICBINDx11Drv`, created 2023-06-04, HEAD `580db513` (2026-10-04). It also exists as the
  fork `OldUnreal/ICBINDx11Drv` (HEAD `c9bd99dd`, 2024-05).
- **Licence:** MIT, © 2023 Andrew Lamontagne. The README asks contributors to tag comments with their GitHub name.
  Changes that break HP2 get put behind macros.
- **Targets:** HP2 New Engine (default build), OldUnreal UT 469. 227 extensions are implemented. Game macros:
  `DX11_UT_99`, `DX11_UT_469`, `DX11_UNREAL_227`, `DX11_HP1`, `DX11_RUNE`, `DX11_DX`, with `DX11_HP2` as the
  default. In the code, `DX11_RUNE` and `DX11_DX` appear only in the macro definition. The README says "Specific
  game extensions (Rune, DX) are not implemented", and the only working build chain is UT 469.
- **How it abstracts engine versions:** compile-time macros gating blocks of code. New render functions go in
  separate .cpp files (for example `Un227.cpp`, `UnHPCustom.cpp`) so whole files can be excluded per game.
  `DX11_HP2` is defined as "none of the other macros". There is no runtime detection.
- **Features:** RT textures, distance fog, D2D text, full UnrealEd support (lines, selection, browsers), line
  thickness, `ResolutionScale` super-resolution, MSAA, GPU P8 to RGBA conversion, BC1 to BC7, float formats.
  Shaders are HLSL, loaded from `..\Shaders` (`SHADER_FOLDER` in `UnD3DShader.h`) or precompiled into headers.
- **Build:** VS2022, Windows 10 SDK, CMake file present, runs on Windows 7 SP1 or later.

### 2.3 dpJudas UT99VulkanDrv (VulkanDrv / D3D11Drv / D3D12Drv)
- Original `dpjudas/UT99VulkanDrv` (created 2020-10-28, HEAD `a29e9ac0`, last push 2025-02). The OldUnreal fork
  (`OldUnreal/UT99VulkanDrv`, cloned HEAD `675403f6`, 2026-10-07, by "Buggie") is where development continues;
  these renderers ship with the OldUnreal UT 469 patches.
- **Licence:** zlib for `VulkanDrv/`, `D3D11Drv/` and `HRTFAudio/` (© 2020-2023 Magnus Norddahl). Free use,
  modification and redistribution; altered versions must be marked as such. `Thirdparty/ut432pubsrc` carries
  Epic's non-commercial terms. The `Thirdparty/DeusEx` and `Thirdparty/Unreal_226_Gold` headers/libs have no
  licence file (owned by Epic / Ion Storm).
- **Targets:** UT 469c+ (469 SDK expected at `Thirdparty/UnrealTournamentSDK`, not in the repo). Each driver also
  has **`DeusExRelease|Win32`** (define `DEUSEX`, Deus Ex headers/libs) and **`UnrealGoldRelease|Win32`** (define
  `UNREALGOLD`, Unreal 226 headers/libs) configurations. `Precomp.h` defines `OLDUNREAL469SDK` unless `UNREALGOLD`
  or `DEUSEX` is set. There is no UT 436 configuration any more.
- **Version abstraction:** only a few `#if`s (verified in `D3D11Drv/UD3D11RenderDevice.{h,cpp}`):
  - The base class is `URenderDeviceOldUnreal469` on 469, otherwise plain `URenderDevice`. The 3-argument
    `DECLARE_CLASS` is used on 226/DX, the 4-argument form with the package on 469.
  - `Flush()` takes no argument on 226 and `Flush(UBOOL AllowPrecache)` elsewhere.
  - `Exec` falls back to `URenderDevice::Exec` except on 226, where it is pure virtual, so the driver returns 0.
  - The `DetailTextures` flag does not exist on 226.
  - 469-only extras: `DrawGouraudTriangles`, `SupportsTextureFormat`, `UpdateTextureRect`, `DrawTileList`, the
    extended `TEXF_*` enum, `UseLightmapAtlas`, `SupportsUpdateTextureRect`.
  - `int InterfacePadding[64]` is reserved for future 469 interface growth.
  - On non-469 builds the texture uploaders cover only `TEXF_P8`, `RGBA7`, `RGB16`, `DXT1`, `RGB8` and `RGBA8`.
- **Features:** HDR output, bloom, MSAA 2x/4x, LODBias, gamma modes (D3D9 or XOpenGL style), LightMode
  (Normal / OneXBlending / BrighterActors), saturation/contrast/linear brightness, OpenXR VR (D3D11), Vulkan debug
  layers. Textures up to 16384 (`UploadManager.cpp` checks `D3D11_REQ_TEXTURE2D_U_OR_V_DIMENSION`). P8 is
  expanded on the CPU through `Info.Palette`, with the masked case handled.
- **Build:** VS2022 (v143 toolset), Win32. It reads `FMipmapBase::DataPtr`, `FTextureInfo` fields and
  `FSceneNode`, as every UE1 renderer does.

### 2.4 Chris Dohnal UTGLR (OpenGL / D3D9)
- **Location:** cwdohnal.com/utglr. Source zips: UT OpenGL `utglr37src.zip` (v3.7, 2010-08-01) and older, an
  experimental UT GL3.3 `utgl3r10src.zip` (2024-05-27), UT D3D9 `utd3d9r13src.zip` (v1.3, 2010-03-22). There are
  no separate source packages for the Deus Ex or Rune builds; those come from the same code via macros. Binaries:
  UT GL 3.7, DX GL 2.1, Rune GL 1.5, D3D9 1.3 for each game. The page was updated 2024-12-30.
- **Licence:** no explicit licence. The files keep Epic's "All Rights Reserved" headers (built from Epic's
  released OpenGLDrv source). The page carries "Copyright 2002-2010 Chris Dohnal". **Not licence-clean** for
  redistributing modified source. OldUnreal ships updated versions with Dohnal's contribution credited.
- **Build:** "432 headers from Epic"; define `NO_UNICODE_OS_SUPPORT`; `UTGLR_NO_APP_MALLOC` patch to `UnFile.h`;
  MSVC9 for D3D9.
- **Git copy:** `10-p/utglr-copy` (HEAD `ed9313fb`) is an unmodified drop plus "UT99 v400 + web adaptations"
  using the macro `UTGLR_ENGINE_UT99DC` for a project called "engine-ut99" (UE1 v400, SDL, Emscripten). **The
  provenance of that engine is unknown. Do not rely on it.** Its notes do say that v400-era headers use the
  3-argument `DECLARE_CLASS` and lack `FTime`, the same as Deus Ex.
- **Rune knowledge (facts useful for WoT, see §4):** `UTGLR_RUNE_BUILD` adds the following:
  - Five extra render-device methods: `PreDrawFogSurface()`, `PostDrawFogSurface()`,
    `DrawFogSurface(FSceneNode*, FFogSurf&)`, `PreDrawGouraud(FSceneNode*, FLOAT FogDistance, FPlane FogColor)` and
    `PostDrawGouraud(FLOAT FogDistance)`.
  - `SupportsDistanceFog = 1`.
  - A `PF_AlphaBlend` poly flag, using `UTexture::Alpha` to modulate vertex alpha.
  - Different defaults: `UseS3TC = 0`, `ZRangeHack = 0`.
  - A palette-alpha check (`Palette[128].A`) that also covers `PF_AlphaBlend`.

### 2.5 Kentie D3D10Drv
- **Location:** kentie.net/article/d3d10drv (v29; page last modified 2015-10-20). Source is on page 2:
  `files/src`, plus `files/src/games.zip` holding each game's headers and libs, "fixed to work with VS2008". The
  page credits Epic, Human Head and Ion Storm for releasing headers.
- **Licence:** **none stated** on the page. `doxymain.h` reads "Marijn Kentie 2009". The KHG port
  (`SuiMachine/khg-d3d10drv`, HEAD `58235d94`, 2020-03) adds an MIT LICENSE under SuicideMachine's own name;
  Kentie's permission is not documented.
- **Targets:** Unreal 226 / Steam Gold, UT 436, Deus Ex 1112fm (most tested), Rune 1.07 / HoV 1.07-1.08 (a 1.00
  build on request). "NOT Compatible with Rune Classic". Tactical Ops partly works.
- **Features:** HDR/bloom, ClassicLighting, SimulateMultipassTexturing, POM/bump via external maps, `.dds`
  overrides, S3TC.
- **Useful porting notes** (`Doc/notes.txt` in the KHG repo; facts only):
  - Deus Ex needs a manual letterbox because it has "no proper setscenenode() call".
  - Rune particles send colours above 1.
  - Rune player blood squares were fixed by ignoring flash alpha.
  - A 4096² texture reported 13 mips while only 12 exist (`MAX_MIPS=12`).
  - Weapon z-range: the driver moved to an inverted float depth buffer.
  - The lightmap UClamp/VClamp padding must not be sampled.
  - Detail textures need the factor 2 (src·dst·2).
  - Textures can be updated mid-frame while bound.
- **KHG precedent:** `Games/KHG/KlingonsPubSrc.txt` says "headers are based on the unrealpubsrc224v. The Libs were
  created with dumpbin / lib" (Sebastian "hanfling" Kaufel, 2015). **This is exactly the technique a WoT port
  needs** (§6). Note: that repo contains a vendor zip `Games/KlingonsPubSrc11_20150326.zip`, which was not
  opened.

### 2.6 OldUnreal renderers
- **XOpenGLDrv** is now **open source**: `OldUnreal/XOpenGLDrv`, BSD-3-Clause © 2005-2022 OldUnreal, HEAD
  `df370901`. It targets Unreal 227 and UT 469 only, through `ENGINE_VERSION` and the `UNREAL_OLDUNREAL` /
  `UNREAL_TOURNAMENT_OLDUNREAL` macros. Its settings include `AlwaysMipmap`, `GenerateMipMaps`, `DetailMax`,
  `MacroTextures`, `OneXBlending` and `ActorXBlending`.
- **D3D9Drv / OpenGLDrv in 469** are updated UTGLR builds shipped as binaries. No public repository was found.
- **FruitCompanyRenderer** (Metal) is BSD-style and needs full engine source.
- **469 SDK:** published as a release asset of `OldUnreal/UnrealTournamentPatches`
  (`OldUnreal-UTPatch469f-SDK-Windows.zip` and others). That repository's LICENSE.md defers to Epic's Terms of
  Service. The SDK zip was **not** downloaded, so its exact terms are UNKNOWN.

### 2.7 WoT and Rune specific findings
- **WoT:** no open-source WoT renderer, no WoT C++ SDK and no public headers were found (LIKELY none exist).
  - dpJudas's **SurrealEngine** (zlib) recognises "Wheel of Time, version 333 (GOG)" by hash
    (`UE1GameDatabase.h`, `KnownUE1Games::WHEELOFTIME_333`) but only detects it; it is not playable. Its
    `PropertyOffsets` tables could become a useful **fact source** for WoT class layouts later.
  - **Caution:** SurrealEngine has a "No AI Code Rule": LLM-written changes must not be submitted as PRs; keep
    them in a fork. This matters if we ever contribute upstream.
  - VOGONS threads about WoT renderers (D3D "light box" blur, `Use32BitTextures` only via the ini, OpenGL
    crashes) returned 403 to the fetcher. Only search snippets were seen.
- **Rune:**
  - playrune.com says updated renderers (Dohnal D3D9 1.3 / GL 1.4, Kentie D3D10 v29) work on **Rune Gold
    1.07**, not **Rune Classic**: "Human Head Studios never released the headers for that version of the game".
  - darknovismc claims a Rune Classic build (1.6.2), tested on 1.07 only.
  - The Rune 1.07 headers are part of Kentie's `games.zip` (credited to Human Head); they were not downloaded.

---

## 3. Public UE1 headers and the render-device interface by era (VERIFIED from bundled headers)

| Item | KHG (pubsrc 224v-based, hanfling) | Unreal 226 Gold | Deus Ex 1112fm | UT 432 pubsrc | UT 469 SDK |
|---|---|---|---|---|---|
| `DECLARE_CLASS` arity | 3 | 3 | 3 | **4** (adds package) | 4 |
| First virtual in `URenderDevice` | `Init` | `Init` | **`Placeholder()`** then `Init` | **`Placeholder()`** then `Init` | (via `URenderDeviceOldUnreal469` subclass) |
| `Flush` | `Flush()` | `Flush()` | `Flush(UBOOL AllowPrecache)` | `Flush(UBOOL)` | `Flush(UBOOL)` |
| `Exec` | pure virtual | pure virtual | has a base implementation | has a base implementation | base |
| `Draw3DLine`, `Draw2DClippedLine` | **absent** | present (non-pure) | present | present | present |
| `DrawStats`, `SetSceneNode`, `PrecacheTexture` | **absent** (ends at `EndFlash`) | present | present | present | present |
| `vtblPad0..7` | absent | present | present | present | present |
| Capability bitfields | Viewport, SpanBased, FullscreenOnly, SupportsFogMaps, SupportsDistanceFog, VolumetricLighting, ShinySurfaces, Coronas, HighDetailActors | + SupportsTC, PrecacheOnFlip, SupportsLazyTextures, PrefersDeferredLoad, `Pad1[8]` | + **DetailTextures** | same as DX | + many (`SupportsUpdateTextureRect`, `UseLightmapAtlas`, and more) |
| `FTextureInfo` | (layout not compared) | Texture, CacheID, PaletteCacheID, Pan, MaxColor, Format, UScale, VScale, USize, VSize, UClamp, VClamp, NumMips, LOD, Palette, 5 bit flags, `Mips[MAX_MIPS=12]` | **identical** | **identical** | extended |
| `ETextureFormat` | (n/c) | P8, RGBA7, RGB16, DXT1, RGB8, RGBA8 | identical | identical | adds BC1 to BC7, BGRA8_LM, float, ASTC/ETC and more |
| `FSurfaceInfo` / `FSurfaceFacet` / `FSceneNode` | (n/c) | identical fields across 226 / DX / 432 | identical | identical | extended |
| `EPolyFlags` values | (n/c) | identical across 226 / DX / 432 | identical | identical | adds flags (for example `PF_AlphaBlend` on 227/469) |

Full `URenderDevice` virtual order in 432 (and Deus Ex) is: `Placeholder`, `Init`, `SetRes`, `Exit`, `Flush(UBOOL)`,
`Exec`, `Lock(FlashScale, FlashFog, ScreenClear, RenderLockFlags, HitData, HitSize)`, `Unlock(Blit)`,
`DrawComplexSurface`, `DrawGouraudPolygon`, `DrawTile`, `Draw3DLine`, `Draw2DClippedLine`, `Draw2DLine`,
`Draw2DPoint`, `ClearZ`, `PushHit`, `PopHit`, `GetStats`, `ReadPixels`, `EndFlash`, `DrawStats`, `SetSceneNode`,
`PrecacheTexture`, then `vtblPad0..7`. These all come after the `UObject`/`USubsystem` virtuals.

**What porters changed to retarget renderers (evidence-based):**
- **Unreal 226:** `Flush()` signature, no `Placeholder` (the vtable shifts by one slot), pure `Exec`, no
  `DetailTextures`, 3-argument `DECLARE_CLASS` (dpJudas).
- **Deus Ex:** the interface is identical to 432 apart from 3-argument `DECLARE_CLASS`. The work was mostly headers
  and libs, plus behaviour fixes: letterbox, no SetSceneNode on dialogue, a resolution list capped at 16, and
  security-camera viewports needing a commit (Kentie).
- **Rune:**
  - Extra fog and Gouraud virtuals.
  - `PF_AlphaBlend` with `UTexture::Alpha`.
  - Distance fog support.
  - Particle colours above 1.
  - Ignoring the flash alpha.
  - A 1.00 "green screen" version difference.
  - (UTGLR, Kentie.)
- **KHG (224-era):** a hand-made header set from pubsrc 224v plus import libs from dumpbin/lib; a smaller
  interface. Palette visibility needed a hack (khg README).
- **469:** a separate extension base class and new texture formats (dpJudas, ICB, XOpenGL).
- **Undying / Nerf:** no renderer ports or headers found in this time-box. SurrealEngine lists Undying v420 as
  "detected". UNKNOWN.

**Where WoT sits:** packages are v68 (UT-400 era) and the build is from January 2000. Our existing audit calls the
ABI "225-era". **CONFLICT:** package version 68 suggests a 400-era branch (closer to Deus Ex / 432), while the
earlier note suggests 225. The vtable must be measured, not assumed. Either way, the KHG → 226 → DX/432 progression
shows that the differences are a handful of slots and signatures, not a redesign.

---

## 4. WoT-specific technical risks

1. **vtable/ABI mismatch (highest risk).** Key questions:
   - Does `Placeholder` exist?
   - What is the `Flush` signature, and is `Exec` pure virtual?
   - Are `Draw3DLine`, `Draw2DClippedLine`, `DrawStats`, `SetSceneNode` and `PrecacheTexture` present?
   - Are there **Legend-added virtuals**, for example Rune-style fog hooks or particle/corona helpers?

   A single wrong slot means an immediate crash or wrong calls. Mitigations: read the mangled export names, the
   relevant vtable symbols and the method list in `D3DDrv.dll` / `Engine.dll` (§6); add a runtime guard that logs
   every call during bring-up.
2. **`FTextureInfo` / `FMipmapBase` layout.** The layout is identical in 226, DX and 432, so it is LIKELY the same
   in WoT. It still has to be verified, for example through the exported `FTextureInfo::Load/Unload/CacheMaxColor`
   signatures and by validating fields at runtime (`USize == 1<<UBits`, `NumMips <= 12`, a non-null `DataPtr`).
   Extra Legend fields at the end of `UTexture` matter only if the driver reads `Info.Texture->...` (Rune-style
   `Alpha`).
3. **Palettes / P8.** WoT textures are all P8, each with its own palette (VERIFIED in our audit). The renderer must
   handle:
   - `Info.Palette` together with `PaletteCacheID`, so palette swaps re-upload the texture;
   - masked textures (index 0 transparent, so filtering must not bleed: use premultiplied alpha or
     alpha-to-coverage with centroid sampling, as Kentie noted);
   - a palette whose alpha is not 255 (the UTGLR `Palette[128].A` check).

   The engine's own 256 cap applies only to the old D3DDrv. The engine itself serves 2048 mip0 (VERIFIED, M0.5),
   so a new device lifts the cap by uploading `Mips[0]` at full size (D3D11 limit 16384). Watch `Info.LOD` and
   `NumMips` (the 4096 case needs a 12-mip clamp).
4. **WoT render features.**
   - `ParticleSystems.ParticleSprayer` (native, 67 classes) probably draws through `DrawTile` /
     `DrawGouraudPolygon` with translucent or modulated flags. It may use unknown PolyFlags bits or colours above 1
     (as Rune particles do). Unknown bits should be logged and never asserted on.
   - Coronas and lens flares (`LensFlareT.utx`) are drawn by Render.dll via `DrawTile`, with the device's
     `Coronas` flag.
   - Volumetric fog through fog maps (`SupportsFogMaps`). Possibly distance fog, if Legend did what Rune did.
   - Detail textures (`WOTDetail.utx`) need the ×2 modulate.
   - Weapon/first-person z-range: use reversed-Z.
   - Gamma handling must match `D3DDrv`.
5. **Lock/flash semantics:** `FlashScale` / `FlashFog` and `EndFlash` (Rune's blood squares came from flash
   alpha).
6. **Editor:** WoTEd (if used) needs hit testing (`PushHit`/`PopHit`, `HitData`) and lines. A game-only first
   milestone can stub these.
7. **Licensing and provenance:**
   - Our renderer code can be zlib/MIT-clean.
   - **WoT headers derived from Epic's pubsrc carry Epic's non-commercial terms.** That is fine for a free mod, but
     we should not publish them as our own licence. Ship them only as a separate, clearly attributed folder, or
     consult `docs/LEGAL_CONSIDERATIONS.md` first.
   - Never use the engine-ut99 / "UT99DC" material.
   - Never copy Legend or Epic binary code; only interface facts.
8. **Toolchain:** WoT is an MSVC6-era 32-bit build. A VS2022 driver must keep the same ABI expectations:
   - `__thiscall`, `#pragma pack(4)` for engine structs (UE1 headers set packing);
   - `TCHAR` as WoT uses it (WoT is LIKELY Unicode like UT, since UT 432 headers use `TCHAR = UNICHAR`; verify via
     the mangled `G` / `D` characters in the exports);
   - `operator new/delete` routed to `GMalloc` (`UTGLR_NO_APP_MALLOC`);
   - no C++ exceptions crossing the engine boundary (`guard`/`unguard` uses SEH).

---

## 5. Recommendation: best path for WoT

**Fork OldUnreal/UT99VulkanDrv's `D3D11Drv`**, keep its zlib licence, and add a `WotRelease|Win32`
configuration with define `WOT`:

- **Licence fit:** zlib allows modification and redistribution in a free mod. We must mark the altered version.
  MIT (ICB) would be equally fine. darknovismc, Kentie and UTGLR are not clean.
- **Closeness:** it already builds against two pre-469 header sets (Deus Ex = 432-shaped, Unreal 226 = older), so
  every point of variation WoT is likely to hit (`Placeholder`, `Flush` arity, `Exec`, `DetailTextures`,
  3-argument `DECLARE_CLASS`, old `ETextureFormat`) is already handled behind macros.
- **Size and difficulty:** about 12k lines with a clean structure: `UD3D11RenderDevice`, `TextureManager`,
  `TextureUploader`, `UploadManager`, and shaders. ICB is about 15.5k lines with HP2/D2D/469 code woven in. XOpenGL
  is about 12.8k lines tied to 227/469.
- **Features to add afterwards:** better filtering (anisotropic plus a point-sample pass for masked textures),
  HDR/bloom (already present), reversed-Z, optional `.dds` external overrides. Later, Rune-style fog hooks if WoT
  has them.

Optionally keep **ICBINDx11Drv** as a second reference (MIT; `DX11_RUNE` stubs; more editor features), and read
**UTGLR's Rune build** and **Kentie's notes** for behaviour facts only.

Suggested next steps (not done here):
1. On a **working copy** (never the immutable `D:` install), list the exports of `Core.dll`, `Engine.dll`,
   `Render.dll` and `D3DDrv.dll` with `dumpbin /exports`. Extract the `URenderDevice` / `UD3DRenderDevice` /
   `FTextureInfo` / `UTexture` / `FSceneNode` related mangled names. Demangling gives the exact signatures and
   shows which virtuals exist. Record the facts in `WheelOfTimeMod/docs/research/`.
2. Derive the vtable slot order from `UD3DRenderDevice`'s vftable in `D3DDrv.dll` (slot count and targets).
   Compare it with the 226 / DX / Rune orders above; this settles the "225-era vs 400-era" CONFLICT. Check the
   legal note on interoperability reverse engineering first.
3. Generate `Core.lib` / `Engine.lib` from `.def` files (`lib /def`), following the KHG method.
4. Before building the full fork, build a minimal "logging" render device that implements only the verified
   interface, draws nothing, and logs `FTextureInfo` fields. Run it headless or off-screen per the
   owner-monitor rule.
5. Separately, smoke-test darknovismc's WoT build in the working copy after a malware scan. If it works with the
   Rune DLL, that confirms the Rune-like ABI hypothesis.

---

## 6. Cloned repositories (shallow, `--depth 1`, read-only, nothing built or executed)

Location: `<cache>\thirdparty\<name>`

| Folder | Remote | Commit (HEAD) | Commit date | Licence |
|---|---|---|---|---|
| `UT99VulkanDrv` | https://github.com/OldUnreal/UT99VulkanDrv (fork of dpjudas) | `675403f6ccc7aea7ea5f6c135c70e1a5a1608abb` | 2026-10-07 | zlib (drivers); Epic terms (ut432pubsrc) |
| `ICBINDx11Drv` | https://github.com/Metallicafan212/ICBINDx11Drv | `580db513c32328294c96ae2352fefa04c4a9bc10` | 2026-10-04 | MIT |
| `XOpenGLDrv` | https://github.com/OldUnreal/XOpenGLDrv | `df3709019fe08dcfa115b0903b0dd424c7de7e9a` | 2026-10-03 | BSD-3-Clause |
| `FruitCompanyRenderer` | https://github.com/OldUnreal/FruitCompanyRenderer | `4e20871046cdb67fb932547f933afb2c53f5a063` | 2026-06-09 | BSD-2-style |
| `utglr-copy` | https://github.com/10-p/utglr-copy | `ed9313fb5e7840611ab2794c93bd287ca3c31405` | 2026-09-27 | none (Epic headers + Dohnal ©) |
| `khg-d3d10drv` | https://github.com/SuiMachine/khg-d3d10drv | `58235d94440791f63abca857584bd2f06c963d60` | 2020-03-13 | MIT (fork's claim; Kentie original unlicensed) |
| `ut432pubsrc` | https://github.com/wrstone/ut432pubsrc | `745fd6918d87426a3a42dee15a70d9d35ab92b4e` | 2014-02-01 | Epic non-commercial pubsrc terms |

Not cloned, HEAD noted via `git ls-remote` / API: `dpjudas/UT99VulkanDrv` `a29e9ac0df1c60ad302d91bc3a51ab026c1a307c`,
`OldUnreal/ICBINDx11Drv` `c9bd99dda1638d3fb6df2e3efdb58f12d42ba2a7`, `dpjudas/SurrealEngine`
`7cc09d6ae8df001fe4f0d2382de067e760e597ab` (zlib; README, LICENSE and code search only).

---

## 7. Sources

- ICBINDx11Drv: https://github.com/metallicafan212/ICBINDx11Drv (README, LICENSE), https://github.com/OldUnreal/ICBINDx11Drv
- dpJudas renderers: https://github.com/dpjudas/UT99VulkanDrv, https://github.com/OldUnreal/UT99VulkanDrv (README, LICENSE.md, D3D11Drv sources, vcxproj)
- XOpenGLDrv: https://github.com/OldUnreal/XOpenGLDrv; FruitCompanyRenderer: https://github.com/OldUnreal/FruitCompanyRenderer
- OldUnreal UT patches / 469 SDK / renderer list: https://github.com/OldUnreal/UnrealTournamentPatches (README, LICENSE.md, releases)
- UTGLR: https://www.cwdohnal.com/utglr/ ; copy https://github.com/10-p/utglr-copy
- Kentie D3D10Drv: https://kentie.net/article/d3d10drv/ and https://kentie.net/article/d3d10drv/page2.htm ; KHG port https://github.com/SuiMachine/khg-d3d10drv
- darknovismc D3D11: https://www.gamepressure.com/download/the-wheel-of-time-directx11-renderer-v162-mod/zf12cc6 ; https://www.gamepressure.com/download/rune-2000-directx11-renderer-for-rune-classic-v162-mod/ze12cb6 ; https://www.gamepressure.com/download/rune-2000-directx11-renderer-v161-mod/zd12afc ; https://www.moddb.com/mods/unreal-directx11-renderer-for-ut-ug-rune-and-dx (403 to fetcher; content via search snippets) ; https://www.dsogaming.com/?p=135508
- Rune renderers and headers: https://playrune.com/guides/updated-renderers/
- UT 432 public source: https://github.com/wrstone/ut432pubsrc ; Meson wrapper https://github.com/wallabra/ut432-headers-meson (MIT, not cloned)
- SurrealEngine: https://github.com/dpjudas/SurrealEngine (LICENSE.md, "NO-AI Code Rule.md", UE1GameDatabase.h, GameFolder.cpp, Docs/Status.md)
- WoT forum context (snippets only; 403 to fetcher): https://www.vogons.org/viewtopic.php?p=1189268 , https://www.vogons.org/viewtopic.php?p=1189339 , https://www.vogons.org/viewtopic.php?p=275121
- Internal: `<repo>\docs\audits\graphics-feasibility.md`, `docs\research\engine-and-tools.md`

## 8. Limits of this research
- Not built, not run, no binaries downloaded. All "works with" statements for third-party DLLs come from their
  pages, not from tests.
- ModDB and VOGONS blocked the fetcher (HTTP 403). No bypass was attempted.
- Rune 1.07 headers (Kentie `games.zip`), the 469 SDK and Kentie's original source zips were not downloaded, so
  Rune's exact `URenderDevice` vtable order and the 469 SDK licence text are UNKNOWN.
- Nothing about WoT's own ABI was measured in this task; §3/§4 give the comparison frame and §5 the measurement
  plan.
