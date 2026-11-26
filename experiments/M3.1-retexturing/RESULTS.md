# M3.1 — artistic reconstruction of the Shadar Logoth floor (2026-10-15)

**Technical milestone: COMPLETE (offline tooling tested on synthetic fixtures; candidates
verified in the working copy). Artistic acceptance: REJECTED by the agent's visual review —
no candidate is a genuinely impressive HD material. The owner may overrule; no approval is
claimed.** Best candidate for owner review: **C2 (balanced)**. No pack, no mass retexturing.

Source: `MordethT.SurfaceFloor.StonStre4801c1`, re-extracted from the working copy: 256x256
P8, 256-colour palette, 9 mips, package SHA-256 `29332671…c0524`, RGB SHA-256
`75ac66e8…e7cc` — identical to M3. All images, masks, histories and captures are private in
`<cache>\private\m3_1\` and `...\evidence\`. The agent reviewed only
engine captures (unlit panels and the lightmapped floor), never the extracted files.

## Owner review package

**Open `<cache>\private\m3_1\review\index.html`** (local, offline,
28 relative images, no external links; never published). Sections: original vs all
candidates on six identical floor cameras, original vs M3 A2/B, 1:1 detail crops, 2x2 and 4x4
tiling (engine + raw sheets + half-period offset views), gameplay distance, Stage A structure
and optional maps, metrics, agent notes, performance. Raw candidate textures:
`C1.png`, `C2.png`, `C3.png` (2048x2048 RGB) in the same folder.

## Stage A — structural guidance — VERIFIED on the source (numbers), visually via engine panels

`tools/wotlab/material_structure.py`, all filters periodic:

| Measurement | Result |
|---|---|
| Joint polarity | **light** network: bright-ridge lines form one component covering 77% of line pixels vs 6% for dark valleys; mean luminance on/off lines 105.7 / 62.2 |
| Stones (periodic basin watershed, fine 0.75 / coarse 2 texels, depth 14) | 61 stones, median 31x32.5 texels, area p10/50/90 = 213/663/1589 texel^2, 59% wider than tall; 95% of cell boundaries lie on lighter-than-median mortar |
| Border strip (edge persistent with one sign in every quarter of the height) | source columns **1..67** (25.8%): dark groove ~1-6, bright curb 8-34, shaded bevel 34-58, groove 58-64 |
| Region fractions at 2048 | stones 63.1%, mortar 11.1%, strip 25.8% |

The source's identity is therefore *dark stones in a pale mortar network*; the "narrow dark
joints" of the brief exist only as the strip grooves and dark rims/pits. The polarity was
preserved rather than inverted. Segmentation is imperfect (a few cells hold two stones or
cut one diagonally, visible in the structure preview); masks only steer detail and colour,
they never redraw geometry. The first ridge-based watershed over-segmented (458 cells) and
was replaced; the first strip detector gave a false positive on synthetic paving and was
hardened (quarter-wise sign persistence).

## Methods tried (Stage B-E) and outcomes

| Trial | Outcome |
|---|---|
| Periodic learned base: Real-ESRGAN x4plus on a 32-px wrap-padded source, centre crop, periodic Lanczos to 2048, < 0.75-texel lock to the source | Base for all candidates. **Removes M3's wrap seam**: border jump 4.46 vs interior p95 4.07 (M3 A2 24.35 vs 4.93; B 23.19 vs 2.71) |
| FLUX.2 klein img2img at native 2048, DifferentialDiffusion per-pixel strength from Stage A (core 1.0, edges 0.75-0.8, joints 0.25-0.3, strip 0.45-0.5), ReferenceLatent at 1024, four half-period offset passes blended by a partition of unity | Ran at 76-117 s per pass. Phase correlation with the base peaks at (0,0) for every pass (no spatial drift) |
| … denoise 0.55 | **Rejected**: too soft, adds almost nothing over the base |
| … denoise 0.78 | Used for **C2** |
| … denoise 0.95 | Used for **C3** |
| 1024-crop study: noise ("grit") injection before img2img at 0.50-0.55 | **Rejected**: the noise survives as noise |
| 1024-crop study: soft-pixel source base at 0.60-0.75 | crisp detail only near 0.75, where the model invents rectangular blocks and pink/green crystals -> only fine bands, mostly luminance, may be transplanted |
| Structure-guided edge reconstruction (sharpen the stone/mortar ramp at the measured boundary) | **Rejected**: flattened the mortar into uniform grey bands with jagged outlines |
| Procedural structure-aware layers (per-stone oriented mineral grain >= 2.5 px, pits, hairline cracks inside single stones, edge wear, grime) | Used at low amplitude; first grain band (1.2-4.8 px) read as speckle and was moved to coarser wavelengths |
| Per-stone / joint / strip colour matching with a contrast floor | Used for all; region mean luminance within 1.4 levels of the source |

No new model or package was downloaded; the official Real-ESRGAN weights from M3 and the
shared Apache-2.0 FLUX.2 klein 4B / Qwen3-4B / FLUX.2 VAE were used read-only via the
isolated loopback ComfyUI 0.38.0 (custom nodes disabled, own dirs, port 8189), stopped
before every performance capture. Exact graphs, prompts, seeds (20261015) and histories:
private `*-graph.json`, `*-history.json`, `diffusion-*.json`. Note: the C2 diffusion masks
were computed with the pre-hardening strip span (0..68, one texel wider); builds use 1..67.

## Candidates

| | C1 conservative | C2 balanced | C3 high-detail |
|---|---|---|---|
| Detail source | periodic Real-ESRGAN + 35% of the source's own texel "grit" | + diffusion 0.78, stones up to 2 texels | + diffusion 0.95, stones up to 3 texels |
| Locked to the source | everything coarser than 0.75 texel | > 2 texels in stones, > 1 texel in joints/strip | > 3 texels in stones (stone means kept), > 1 texel in joints/strip |
| Procedural | light grain/pits | moderate pits, cracks, wear, grime | strongest cracks/wear/grime |
| Mean Lab shift / L / chroma hist L1 | 0.02 / 0.037 / 0.117 | 0.02 / 0.047 / 0.124 | 0.17 / 0.059 / 0.101 |
| Source-scale edge correlation | 0.912 | 0.886 | 0.869 |
| Fine-detail std stones / mortar / strip (source upscale 6.6 / 6.7 / 6.4) | 5.8 / 6.1 / 7.0 | 6.4 / 7.7 / 8.8 | 9.0 / 8.9 / 10.2 |
| Wrap jump x/y vs interior p95 | 3.9/3.4 vs 3.3/3.1 | 4.7/4.4 vs 4.1/3.9 | 5.8/5.4 vs 5.0/4.7 |
| Agent visual notes | identity excellent; a clean cleanup, not new HD material | best balance; slight sandy speckle in mortar | richest grain; fibrous striation and mortar pepper speckle look generated at 1:1 |

Numbers describe preservation, not art. The wrap jumps sit slightly above the interior p95
because the texture border runs through the strip's real dark groove; engine 2x2/4x4 panels
show no seam band, mirroring or duplicated joints. The strip still repeats conspicuously at
the source period, as intended (its geometry was preserved, not erased).

## In-game rendering — VERIFIED (working copy, WoTD3D11Drv, HDTextures, no package edits)

New capture scene `WoTModM31.M31Game`: steps from the INI, pose re-applied every frame,
eye height pinned (the pawn otherwise drops BaseEyeHeight 42 -> 29.4 after the first step).
The world-space locator showed that **M3's "oblique" pose never saw this material**; the
material covers a sunken, cambered street patch at Z ~ -1285 (X -8557..-8100, Y 8290..8717)
partly under rubble. New rig (`rig.py`): gameplay (standing eye), oblique, cross (from the
west), close (~48 units), top-down (160 units), wide, plus unlit panels 1x1, ~1:1 detail,
2x2, 4x4 of the same texture object the floor uses.

- 1920x1080: original, A2, B, C1, C2, C3 — all exit 0, 10 screenshots each, identical step
  logs; image framing correlation with the original >= 0.96 on all floor poses. A first B
  run was mis-framed (correlation <= 0.30) despite correct logs; it was re-run and an
  image-based framing check now guards `review.py sheets`. Cause of the transient UNKNOWN.
- 2560x1440: original, C2, C3 — exit 0, framing >= 0.985.
- Mip selection (false-colour probe, C2): close 95% mip0; oblique 33% mip0 + 6% mip1;
  gameplay 16% mip0 + 7% mip1; top-down 72% mip0/mip1 trilinear blend; wide mip1-mip2;
  unlit detail panel 99.7% mip0, 2x2 mip1, 4x4 mip2. Colour, orientation (U ~ -X, V ~ -Y),
  lightmaps and the detail texture render as in the original; no corruption observed.
- **UV layout (VERIFIED visually, geometry LIKELY):** the patch is four planar facet groups
  (normals tilted ±0.02 / ±0.06 in X) with two texture scales (1.000 and 0.952 texels per
  unit, i.e. 256 vs ~269 units per repeat) and different U/V alignments; a vertical
  texture discontinuity at a facet boundary is visible in the top-down and gameplay views
  of **every** version including the original. Texture work cannot fix it; it needs level
  UV edits. (Locator polygons are view-clipped, so per-facet offsets are approximate.)
- Visual result: under the map's dark blue lighting the candidates are hard to tell apart
  from the original at gameplay distance; differences appear at close/top-down range and on
  unlit panels.

## Performance — VERIFIED, small samples

RTX 5060 Ti 16 GB, 120 fps cap, MSAA/Bloom/HDR unchanged.

| HD loader, C2 2048 override, 3 runs each | reference `powf` mips (M2/M3) | threshold search (M3.1) |
|---|---|---|
| PNG decode (WIC) | 74.7 / 83.2 / 79.2 ms | 88.3 / 71.5 / 80.6 ms |
| Mip generation | 148.5 / 150.4 / 141.2 ms | **68.4 / 64.2 / 65.8 ms** |
| Decode + mips | 223.2 / 233.7 / 220.4 ms | **156.7 / 135.7 / 146.5 ms** |
| CPU create + submit | 9.3-11.3 ms | 9.1-11.4 ms |

`WOT_HD_MIP_VERIFY=1` rebuilt the chain with the reference filter: **1 differing byte of
5,592,404** (a float tie at a rounding boundary), not strict byte identity. The remaining
stall is PNG decode (~70-90 ms) plus mips; a pre-baked mip/BCn cache or async loading would
remove it (documented, not implemented — larger change).

| 1080p identical sequence (~20 s, includes load) | fps | frame p50/p99 ms | final GPU alloc MB | decode / mips ms |
|---|---:|---|---:|---|
| Original | 108.5 | 8.3 / 8.3 | 101.6 | — |
| A2 / B | 108.5 / 109.3 | 8.3 / 8.3 | 123.4 / 122.7 | 84 / 81, 69 / 63 |
| C1 / C2 / C3 | 108.4 / 108.9 / 108.5 | 8.3 / 8.4-8.7 | 126.1 / 123.4 / 123.5 | 67 / 74, 75 / 67, 93 / 76 |

1440p original/C2/C3: 103.0 / 100.1 / 100.6 fps, p50/p99 8.3/8.3 ms, 167 / 189 / 189 MB.
60 s steady state (gameplay pose) original/C2: 119.8 / 119.8 fps, p99 8.3 ms, GPU render
span mean 0.220 / 0.241 ms, final allocation 100.4 / 122.1 MB (+21.7 MB ≈ the 21.33 MiB
mip-chain payload), no continuing growth. Four short 1080p HD runs logged single GPU-span
samples of 154-184 ms (inflating their means to ~3.3 ms); the 1440p and 60 s runs did not;
plausibly the override upload frame — cause UNKNOWN, kept in evidence. No new loading
problem from the candidates; all are the same 2048 RGBA8 size.

## Optional material data

`pipeline.py maps` derives height (16-bit), normal (+Y), roughness and AO from Stage A
structure (stone domes, recessed mortar, strip grooves from persistent dark columns) plus a
small high-pass term — painted shading is not read as depth; no metallic map (dielectric
stone). The maps look structurally plausible in the engine panel but inherit segmentation
imperfections; the renderer does not use them. They stay optional, unapproved outputs.

## Why the art is rejected and what would change it

1. Coarse content (> 1-3 texels) is the 256-texel source by design; at gameplay mips the
   new detail band is largely averaged away.
2. The floor is lit very dark and blue; albedo-only micro-detail barely registers. Relief
   under lighting (normal/height in the renderer) is what makes a stone floor read as HD.
3. The model's crisp detail only appears at denoise levels that also invent layout, so it
   can only be used as a frequency-limited, luminance-dominant layer.
4. The camber-facet UV seam and the source-period strip repetition remain level/source
   properties.

## Validation and boundaries

- Python suite: **77 tests OK** (63 previous + 14 new synthetic structure/detail/pipeline/
  capture-plan/locator tests). Native x86 build succeeded; `WoTModM31` compiled 0 errors /
  0 warnings. The committed renderer source differs from the measured build only in line
  endings; that rebuild was applied and smoke-tested in game (exit 0, mipgen 71 ms, mip
  verify again 1 differing byte; private `final-smoke.json`).
- Original installation re-verified before and after: 276/276 unchanged (211 hashes + 65
  size/date), no extra files, working `MordethT.utx` identical. Working copy: HDTextures
  empty again, INI restored byte-for-byte after every run; WoTModM31.u added (copy only).
- Not done: multiplayer/other GPUs, fullscreen, long sessions, PBR rendering, other materials.
  No AssetPipeline/ProjectMemories/FivePowers edits, no paid or cloud calls, no downloads.
