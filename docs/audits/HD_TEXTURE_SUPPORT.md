# HD texture support — audit and experiments (2026-10-13)

Goal: get past the 256×256 limit of the original Direct3D renderer, with evidence of the mip
level actually rendered (not "the import worked"). All runs in the working copy, invisible
desktop. Evidence: `<cache>\evidence\*-b*` and `b3-compare-grid.png`.
Experiment files: `experiments/B-hd-textures/`, `experiments/packages/WoTModB3/`,
`native/wotgl32/`, `native/wotprobedrv/`.

Acceptance is split as requested: **technical feasibility · correct rendering · performance ·
visual improvement**.

## 1. Where the 256 limit comes from — VERIFIED

- `D3DDrv.dll` asserts `Pool->USize<=MAX_TEX_SIZE` / `Pool->VSize<=MAX_TEX_SIZE` in
  `CreateVideoTexture`, and the constant compared just before is **256** (automated scan of a
  private disassembly; no code copied). It is a **compile-time constant** sizing its texture
  pools, and the driver logs "Encountered oversize texture without sufficient mipmaps" when it
  has to skip mips. Not an ini option; not lifted by any D3D7 wrapper (F: GOG wrapper, dgVoodoo
  D3D11/D3D12 all show mip3 for a 2048 texture). Binary-patching it would be fragile (pool arrays
  sized by it) and not redistributable — rejected.
- The engine itself is not limited: SoftDrv shows 2048 mip0 (A), and our own render device
  receives full 2048×2048 `FTextureInfo` (§3).

## 2. Original OpenGlDrv + our `wotgl32` shim — technical stop-gap

| Step | Result | Label |
|---|---|---|
| Crash cause (M0.5 A: `0xC0000005` at start) | the 1999 renderer overflows on the modern `GL_EXTENSIONS` string (crash right after logging it) | VERIFIED |
| Fix | `wotgl32` pass-through `opengl32.dll` (ours, MIT, working copy only) exposing only the 6 extensions it knows that the driver has | VERIFIED — starts on the RTX 5060 Ti, NVIDIA GL 4.6 |
| Headless | the window owns no pixels on the invisible desktop → shim renders into an FBO and blits | VERIFIED |
| Screenshots | the renderer's own `shot` returns garbage → shim captures the back buffer (`ShotGL…`) | VERIFIED |
| Texture size | `OpenGLDrv.MaxLogTextureSize=11`: mip-probe shows **mip0 for the 1024 texture**, **mip1 (=1024) for the 2048 texture**; shim log: largest level-0 upload **1024×1024** (also with `=12`) | VERIFIED — cap moves from 256 to **1024** |
| Frame rate / speed | shim limiter 120 → 119 real fps, game speed 0.99 | VERIFIED |
| Correct rendering | world, HUD, particles, decals render, **but** strong blue colour cast versus SoftDrv/D3D at the same camera, and blood particles drawn as dark squares (modulated blending wrong) | VERIFIED (artefacts) |
| Visual improvement | sharper 1024 textures; overall image worse because of the artefacts | **rejected for players** |

## 3. Our own render device — `WoTProbeDrv` (B2, first step) — VERIFIED

A minimal device written from scratch (no engine headers): registers its class like a native
package, builds its vtable from Engine's exported `URenderDevice` vtable, implements `Exec`,
`Init` → `SetRes` → `Viewport->ResizeViewport`, and draws nothing. It counts calls and checks every
`FTextureInfo` it receives against the Unreal 226 public-header layout.

Run `b2-probedrv10` (`Arena_05?Game=WoTModA.AGame`, 17 s, exit code 0, own log
`WoTProbeDrv.log` in the copy):

| Metric | Value |
|---|---|
| Frames (Lock/Unlock pairs) | 3 372 |
| `DrawComplexSurface` / `DrawGouraudPolygon` / `DrawTile` | 354 061 / 1 082 412 / 149 025 |
| `FTextureInfo` checked / layout OK / mismatches | 1 585 498 / 1 585 498 / **0** |
| Largest texture delivered | **2048 × 2048** (1 383 calls), plus 1024 (1 188), 512, 256 … |

Bring-up issues fixed on the way (all documented in the source): blit flags (`0x10` would make
WinDrv expect DirectDraw; `0x180` as OpenGlDrv), `FExec::Exec` is pure in WoT's `URenderDevice`
(viewport forwards commands on `WM_SETFOCUS` → GPF until implemented). Diagnostics: the device
logs exceptions with module offsets and Core's `GErrorHist`.

Meaning: a new open-source render device **can** be loaded by WoT and is handed full-resolution
textures — the 256 limit can be removed by a new renderer (port plan in
`../research/MODERN_RENDERERS.md`). The probe does not render yet: steps 2–7 of B2 (geometry,
HUD, textures, lights, particles, MP) and the 256–2048 mip probe on a real renderer are the next
milestone.

## 4. B3 — retexturing one Shadar Logoth material (local, no paid/cloud service)

Material: `MordethT.SurfaceFloor.StonStre4801c1` (stone street, used in `Arena_05`), 256×256
P8. Extracted pixels and derived images stay in `<cache>\private\b3\`
and were **not opened in the AI context**; checks are automatic metrics plus in-game screenshots.

Candidate: a technical stand-in (Lanczos 4× → 1024 + mild unsharp mask; adds no real detail).

| Conversion to the game's 8-bit format | ΔE76 mean / p95 vs 24-bit | Identity vs original (mean Lab shift / chroma-hist L1) |
|---|---|---|
| Offline median-cut 256 colours (`wotlab.retex.palettize`) | **0.81 / 1.78** | 0.10 / 0.08 |
| **UCC importing the 24-bit BMP** (engine quantizer) | **4.95 / 8.19** | **4.31 / 1.26** (visible colour drift) |
| UCC importing our **pre-quantized 8-bit BMP** | 0.81 / 1.78 (palette kept exactly) | 0.10 / 0.08 |

→ **Always pre-quantize offline and import 8-bit BMPs**; never let UCC quantize.

In game (same camera, unlit boards side by side and magnified; grid `b3-compare-grid.png`;
Laplacian sharpness of the magnified board):

| Renderer | Original 256 | 1024 candidate | Observation |
|---|---|---|---|
| SoftDrv | 1175 | 464 | software shows the original's raw texels (blocky, high "sharpness"); the candidate looks smoother |
| OpenGlDrv + wotgl32 | 114 | 120 | the 1024 version is really used and is slightly crisper |
| D3DDrv + dgVoodoo D3D11 | 53.3 | 50.3 | **identical blur — both shown at 256** (cap confirmed visually) |

Visual verdict: technically the pipeline works and the look is preserved, but the stand-in is
**not an artistic improvement** (more halo, no new detail). Real improvement needs genuinely
higher-detail sources; test textures and upscales must never be presented as final art.

## 5. Retexturing workflow (design for a later milestone)

1. **Select** a small set (hero surfaces of Shadar Logoth: street, walls, ornaments), keep the
   original as the style reference (palette, value range, motifs).
2. **Source**: hand-painted or AI-assisted upscales/re-paints (Meshy or other tools only with
   explicit owner approval and budget — none in this milestone; check the tool's terms for
   uploading game-derived images first). Blender for geometry-aware bakes (AO/curvature) when a
   surface needs new detail.
3. **AssetPipeline** (read-only reference today; integration later): provenance + approval gates
   for each candidate; style checks.
4. **Style gate** (automatic, `wotlab.retex.identity`): mean Lab shift < 2, histogram distances
   close to the original's, contrast ratio 0.9–1.15 → catches "generic AI stone".
5. **Convert**: offline palettize to 256 colours (later: per-texture palette tuning or, with the new
   renderer, 32-bit/BC formats), generate mips, write 8-bit BMP.
6. **Import**: `#exec TEXTURE IMPORT` into a separate mod package (never edit original packages
   for distribution); for in-place tests `wotlab.texswap`.
7. **Validate in game**: mip-probe to prove the resolution reaches the screen; same-camera
   screenshots versus the original on the target renderer; owner review — only the owner can
   approve art.

## 6. Milestone 2 — HD textures on our own D3D11 renderer (2026-10-14) — VERIFIED

`WoTD3D11Drv` (`native/wotd3d11drv`, results `experiments/M2-renderer/RESULTS.md`) renders the full
mip probe at native size:

| Probe texture magnified | WoTD3D11Drv | original D3DDrv (dgVoodoo D3D11) |
|---|---|---|
| 256 | mip0 | mip0 |
| 512 | **mip0** | mip1 |
| 1024 | **mip0** | mip2 |
| 2048 | **mip0** | mip3 |

Caching (textures created once), palette conversion, orientation, trilinear/anisotropic filtering
and distance mip selection match the original renderer; GPU memory 74.6 MB with the 2048 texture
loaded; 1920×1080 works; every multiplayer client in the M2 co-op tests used the same device.
**The 256×256 limit is solved by the new renderer** (ADR-011 fulfilled).

**True colour (A3):** packages remain 8-bit paletted (ADR-014), so the renderer also loads
`<game>\HDTextures\<Package>.<Group>.<Name>.png` as RGBA8 with gamma-correct mips in place of a
texture's P8 data (ADR-017). Verified with a 1024 RGBA test image over a 256 P8 test texture
(12 842 colours on screen) and with the Track C base colour. This is the delivery path for future
HD/AI-assisted art; the art itself still requires the style gate and owner approval (§5,
`docs/research/AI_MATERIAL_PIPELINE.md`).
