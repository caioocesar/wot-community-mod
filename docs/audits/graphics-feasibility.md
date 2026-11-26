# Graphics modernization feasibility (Milestone 0)

Date: 2026-10-13. Method: read-only package/config/log analysis + web research
(`docs/research/engine-and-tools.md`). **Nothing was rendered**; every visual-quality
statement below is a prediction until Milestone 0.5 runs in the working copy.

Labels: **VERIFIED** · **LIKELY** · **UNKNOWN** · **BLOCKED**.

## 1. Current pipeline (what is actually installed and configured)

| Item | Finding | Label / evidence |
|---|---|---|
| Render devices shipped | `SoftDrv`, `GlideDrv`, `D3DDrv`, `OpenGlDrv`, `MeTaLDrv`, `SGLDrv` (+ `Render.dll` scene renderer) | VERIFIED — inventory |
| Saved configuration | `WoT.ini [Engine.Engine] GameRenderDevice=SoftDrv.SoftwareRenderDevice`, `RenderDevice=GlideDrv.GlideRenderDevice`, `WindowedRenderDevice=SoftDrv…` | VERIFIED — `WoT.ini` |
| What the last session used | `WoT.log` (2026-05-25): starts on the saved device, then `Bound to D3DDrv.dll` mid-session (renderer switched from the menu) | VERIFIED — `WoT.log` lines 36–148 |
| D3DDrv | DirectDraw/Direct3D 6/7-era driver; `D3DDrv.dll` linked 2000-04-25 (newer than the rest → LIKELY the "Direct3D Update" for 333b); options `UsePalettes=True`, `Use32BitTextures=False`, `UseMultitexture=False`, `UseTrilinear=False`, detail textures | VERIFIED (config) / LIKELY (update) |
| GOG wrappers | `System/ddraw.dll` = "GOG.com DirectX 1-7 wrapper" 4.7.0.700 (2022); `dxcfg.ini`: `display=desktop`, `scaling=fit`, `aspect=enabled`, `anisotropic=af_16x`; nGlide 2.10 Glide wrapper (`glide*.dll`) | VERIFIED |
| Resolution | `FullscreenViewportX/Y=1920×1080`, `WindowedViewport 1024×768`, **16-bit colour** (`FullscreenColorBits=16`) | VERIFIED — `WoT.ini [WinDrv.WindowsClient]` |
| `WoT.exe` | Relinked 2022-11-15 (GOG/Nightdive modified build) | VERIFIED — PE header |

## 2. Asset formats and limits

| Asset | Finding | Label |
|---|---|---|
| Textures | 3,581 `Texture` + 83 procedural (`FireTexture` 32, `WetTexture` 43, `IceTexture` 5, `WaveTexture` 3); **all P8 (8-bit paletted)**, 2,789 `Palette` objects | VERIFIED |
| Texture sizes | Mostly 256² (1,369), 128² (700), 64² (632), 32² (516); max 512×512 (5 textures) | VERIFIED |
| Texture compression | No S3TC/DXT in this engine build | LIKELY (no DXT format found locally; S3TC arrived in UT 428+) |
| Other texture formats | The importer converts 24-bit sources to P8. Max size: engine/SoftDrv render 2048×2048; **D3DDrv caps at 256×256** (mip-probe test) | VERIFIED (M0.5 A) |
| Detail textures | `WOTDetail.utx` (19), detail-texture options in renderer sections | VERIFIED |
| Meshes | 228 `Mesh` + 16 `LodMesh` — UE1 **vertex-animated** meshes (every animation frame stores all vertex positions); **no skeletal meshes** | VERIFIED (counts) / VERIFIED (UE1 format property) |
| Mesh tools | umodel lists WoT meshes as "-" (unsupported) | VERIFIED → mesh export UNKNOWN |
| Particles | `ParticleSystems.ParticleSprayer` (native, 67 classes) + `Engine.Effects`; replicated | VERIFIED |
| Lighting | Baked lightmaps on BSP; dynamic lights (no shadow maps); volumetric fog (`ZoneInfo.bFogZone`, `VolumetricLighting=True`); coronas/lens flares (`LensFlareT.utx`) | VERIFIED (config + classes) |
| HUD | UnrealScript Canvas drawing: `uiHUD` ← `BaseHUD` ← `MainHUD`/`BattleHUD`; custom `WOT.WOTCanvas`; fonts `UWindowFonts.utx` (26 `Font`s overall) | VERIFIED |

## 3. Modernization paths

| Path | Assessment | Label |
|---|---|---|
| **A. GOG wrapper as-is** | Already translates DX1–7 to a modern API with 16× AF and scaling. Baseline to measure against | VERIFIED present; quality UNKNOWN (not run) |
| **B. darknovismc DirectX 11 renderer v1.6.2 (WoT edition)** | Only modern renderer claimed for WoT (FHD, SSAO, SSR, HDR, tessellation). Closed source, no licence found, unsigned DLL from a download site → must be malware-scanned and tested only in the working copy; cannot be redistributed by us | LIKELY works — **highest-value first test** |
| C. dgVoodoo2 (DX path) | v2.87.5 D3D7 → D3D11/D3D12 measured: works, 1080p–4K, AF/MSAA, needs a frame limiter (game speed); 256 px cap remains (M0.5 F, ADR-009) | VERIFIED — recommended setup |
| D. Kentie D3D10 / UTGLR | Not compatible | VERIFIED negative / LIKELY negative |
| E. DirectX 12 | No native DX12 renderer exists. dgVoodoo2 can output D3D7 → D3D12: it runs (also in MP, headless) but shows exactly the D3D11 image and the 256 px cap — no visual benefit (M0.5 F) | VERIFIED |
| F. RTX Remix | Requires a purpose-built fixed-function D3D9 render device compiled against WoT's 225-era `URenderDevice` ABI (no public headers). Animated (vertex) meshes cannot be replaced in Remix even where it works (Deus Ex experience). Large reverse-engineering project | **BLOCKED** (no SDK/headers); revisit only after A/B are measured |
| G. DLSS | No path without Remix or a renderer that integrates it | BLOCKED / not applicable |
| H. Our own render device DLL | Would need engine headers for this build (`URenderDevice`, `FSceneNode`, `FTextureInfo` layouts of the 225 branch). Possible via reverse engineering of `Engine.dll`/`Render.dll` + `D3DDrv.dll` exports, but legally and technically heavy | UNKNOWN feasibility; not recommended for now |

## 4. Texture replacement possibilities

1. **Replacement packages (preferred, LIKELY):** a new `.utx` with original-authored or
   privately-upscaled textures, plus a new map/mod package or `defaultproperties`
   overrides pointing at them. Original packages stay untouched.
2. **Same-name package override (LIKELY, risky):** UE1 resolves packages by name through
   `[Core.System] Paths`; putting a modified `NatureT.utx` earlier in the path list in a
   *working copy* would replace textures globally, but package GUIDs mismatch → network
   clients with original files will fail to connect ("package version mismatch"). Private
   SP testing only.
3. **Renderer-level override:** some third-party renderers load external `.dds`
   replacements by texture name (Kentie D3D10 does, but not for WoT). Whether the
   darknovismc renderer does for WoT is UNKNOWN.
4. **Community ESRGAN pack (810 MB) exists** — useful as a reference for what upscaling
   achieves; it is third-party and redistributes upscaled proprietary textures, so it
   stays out of this project.

## 5. AI-assisted retexturing workflow (evaluation)

Proposed: original asset → private extraction (umodel, working copy) → Blender → Meshy/AI →
texture conversion → test package → in-game validation.

| Concern | Assessment |
|---|---|
| UV preservation | Mandatory: textures are applied by the original mesh UVs / BSP surface mapping. Tools that regenerate UVs (typical AI 3D "texture" features) break the mapping. Only **2D image-to-image upscaling/refinement on the existing texture layout** is compatible. Meshy's value here is LIKELY limited to 2D texture refinement, not its 3D retexture workflow |
| Geometry/animation | Vertex-animated meshes store each frame's vertex positions; any geometry change means re-baking every animation frame. Keep geometry and animation untouched; retexture only |
| Mesh extraction | umodel does not support WoT meshes ("-"); mesh extraction path UNKNOWN. Texture extraction via umodel is LIKELY fine |
| Palettes | Every texture is 8-bit paletted with its own `Palette`. Upscaled output must be re-quantised to 256 colours (or the engine must accept RGBA8 — UNKNOWN). Re-quantisation loses much of an AI upscale's gain; palette choice should be per-texture, not the original palette |
| Texture memory | 1999 budgets: 256² P8 = 64 KB + mips. 4× upscale (1024²) P8 ≈ 1 MB + mips ≈ 1.33 MB per texture; ×3,664 ≈ 4–5 GB if done blindly. Must be selective (characters, hero surfaces) and depends on the max size the renderer accepts (UNKNOWN) |
| Original colour palettes | Respect art direction: keep hue/value structure; validate side-by-side in game |
| Material limitations | No PBR: UE1 surfaces are diffuse + baked lightmap + optional detail texture, masked/translucent/modulated flags, environment map (`bMeshEnviroMap`). Normal/roughness maps have no consumer unless a new renderer (e.g. the DX11 renderer's POM/SSR) adds one — UNKNOWN for WoT |
| Actual visual quality | Unknown until rendered. Upscaling P8 sources tends to amplify dithering/banding; must be judged in game, not in an image viewer |
| Legal/AI services | Uploading extracted game textures to Meshy/fal/any AI service is **not allowed** without the owner's explicit, per-item permission and a check of the service's data terms (`docs/LEGAL_CONSIDERATIONS.md`). Prefer local upscalers with known licences |

## 5b. Milestone 0.5 measurements

See `experiments/A-textures/RESULTS.md`: in-place world-texture replacement works; imports
up to 2048 px work; SoftDrv samples 2048 mip0; D3DDrv (UT-derived, via GOG wrapper) never
samples above 256×256; OpenGlDrv crashes at startup; GlideDrv did not draw our sprites.
HD textures therefore require a different hardware renderer.

## 6. Recommendation (graphics track)

1. Experiment A first with an **original** test texture: build a tiny `.utx` in the working
   copy, measure accepted formats (P8 vs RGBA8) and maximum size (512, 1024, 2048) per
   renderer (GOG D3D wrapper, Glide/nGlide, DX11 renderer).
2. Test the darknovismc DX11 renderer in the working copy (after malware scan): stability,
   resolution, 32-bit colour, whether it loads external textures.
3. Only then decide the HD texture strategy (in-package P8/RGBA8 vs renderer overrides).
4. Park RTX Remix and DX12 as BLOCKED until a render-device SDK path exists.
