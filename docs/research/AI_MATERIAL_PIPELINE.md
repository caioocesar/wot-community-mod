# AI material pipeline — AssetPipeline compatibility, prototype, future WoT workflow (M2 Track C2–C4)

Date: 2026-10-14. Companion of `RTX_REMIX_COMFYUI.md` (C1/C5). Labels: VERIFIED · LIKELY · UNKNOWN · BLOCKED.
Results of the prototype run: `experiments/RTX-Remix-ComfyUI/RESULTS.md`.

## C2 — The existing AssetPipeline (read-only inspection)

| Item | Finding | Label |
|---|---|---|
| Repository | `<assetpipeline-repo>` (not `<assetpipeline-repo>`), HEAD `d955c95`; Python ≥ 3.11, no torch in the repo — generation runs in external tools through providers | VERIFIED |
| ComfyUI | `<comfyui-portable>`, **v0.38.0**, embedded Python 3.13, **torch 2.14.0+cu130** (runs on the RTX 5060 Ti / sm_120), port 8188, models in `a local shared folder` with a licence registry (`LICENSES.md`) | VERIFIED |
| Custom nodes | Impact-Pack, KJNodes, controlnet_aux (no checkpoints), UltimateSDUpscale, rgthree, WAS. **No RTX Remix / PBRFusion4 nodes** | VERIFIED |
| Texture conventions | map suffixes `_BC _N _R _M _AO _H _ORM _E _A`, data maps linear, DX↔GL normal flip, ORM packing (Pillow/numpy); Depth Anything V2 Small worker in an isolated interpreter | VERIFIED |
| PBR/material workflows | **none** (FLUX txt2img/img2img/inpaint and FLUX.2 klein reference-edit templates only) | VERIFIED |
| Blender | `<blender>\blender.exe` 5.2.1 LTS, used headless | VERIFIED |

**Can RTX Remix material generation be an optional workflow?** Yes — **as a separate ComfyUI
install, never inside the AssetPipeline one** (VERIFIED reasons: `ComfyUI-RTX-Remix` pins
`pydantic==2.11.5` while the shared install has 2.13.5 and other packs depend on it; it adds
OpenEXR; AssetPipeline pins templates/models by hash and requires a licence-registry row per model
file; its decision log rejected extra node packs). Plan (nothing downloaded):
`<cache>\comfyui-remix\` = ComfyUI v0.40.0 portable (cu13x build, **not**
`_cu126`, ≈ 2.0 GB) + ComfyUI-RTX-Remix (Apache-2.0) + **PBRify_Remix models (CC0, ≈ 167 MB)** on
port 8189, own caches, never running at the same time as the pipeline's ComfyUI (16 GB card).
Optional later: PBRFusion4 (Apache-2.0, ≈ 11.4 GB extra reusing local FLUX.2 files; brings an
openrail++ SDXL model and a CC-BY upscaler). **Owner approval is needed for these downloads.**

What the local models allow today (VERIFIED, names/sizes only): FLUX.2 [klein] 4B + Qwen3-4B +
FLUX.2 VAE (the same family NVIDIA's PBRFusion4 uses for albedo, Apache-2.0), FLUX.1 schnell,
Depth Anything V2 Small. Missing: any upscaler, any normal estimator, PBRify, PBRFusion4.
**Metallic**: neither PBRify nor PBRFusion4 produces it — dielectrics get 0, metals need a mask.

## C3 — Prototype (what was run; details in the experiment results)

1. **Base colour, AI, local**: one FLUX.2 [klein] 4B text-to-image generation (original prompt, no
   game image as input), 1024², 4 steps, 46 s, through the shared ComfyUI used **read-only**: port
   8189, `--disable-all-custom-nodes`, own output/temp/input/user folders and caches, run only after
   checking that no other project was using the GPU, stopped right after (VRAM back to 1.5 GB);
   **0 files written** into the ComfyUI install (checked).
2. **Maps, local, deterministic**: `python -m wotlab pbr` (`tools/wotlab/pbr.py`) derives height,
   DirectX normal, roughness, metallic 0, AO; seam and alignment metrics; AssetPipeline naming.
3. **Rendered preview**: headless Blender (CPU Cycles) — 2×2-tiled floor + sphere under a grazing
   light (`experiments/RTX-Remix-ComfyUI/blender_preview.py`).
4. **In engine**: base colour through WoTD3D11Drv's `HDTextures` override on a test board.

Outcome (VERIFIED): the chain works end to end locally, maps are aligned (edge correlation
0.85) and load correctly in Blender and in our D3D11 renderer (base colour only). **Visual verdict
(lead's review, not art approval): not acceptable as art** — the generic offset/cross-fade tiling
ghosts structured joints (seam metric 1.51 → 1.65, doubled lines visible), the AI layout is a
regular square grid ("generic AI stone"), and its colour is lighter/bluer than Shadar Logoth.
The procedural fixture is seamless (1.04) but CG-looking. **Human review is required.**

## C4 — Future Wheel of Time workflow (design)

```
Original game texture (P8, in the working copy)
  │  private local extraction: wotlab.texswap.read_texture → <cache>\private\
  │  (never committed, never sent to external services or into an AI agent's context)
  ▼
Style reference pack (per surface family)
  │  palette, value range, mean Lab, chroma histogram, motif scale — wotlab.retex.identity metrics
  ▼
Local, style-preserving generation (separate ComfyUI install, local models only)
  │  - upscale/refine FROM the original (img2img / FLUX.2 klein reference edit with the original as
  │    reference 1, low denoise) — preserves layout and identity; NOT text-to-image from scratch
  │  - tiling: offset-by-half + inpaint the seam cross (FLUX inpaint) instead of cross-fading
  │  - PBR maps: PBRify (normal/roughness/height, CC0) compared with the wotlab.pbr baseline
  ▼
Automatic gates (all must pass)
  │  style identity vs original: mean Lab shift < 2, histogram distances close (ADR-014 gate),
  │  contrast 0.9–1.15; seam score < 1.2 on every map; BC↔height alignment > 0.7;
  │  map value ranges (roughness not flat, metallic 0 unless masked); no text/watermarks
  ▼
Rendered previews
  │  Blender: tiled plane + sphere, grazing light (blender_preview.py)
  │  In game: WoTD3D11Drv HDTextures override, same-camera screenshots vs the original
  │           (RGame/HDGame tour), mip probe to prove resolution
  ▼
Human review (owner) → only then the surface is accepted
  ▼
Delivery for the D3D11 renderer
     <game>\HDTextures\<Package>.<Group>.<Name>.png  (base colour, RGBA8, today)
     _N/_R/_H next to it (future: needs per-pixel lighting in the renderer, see below)
```

Rules: a handful of hero surfaces only (street, wall, ornament), never mass retexturing; every
candidate keeps provenance (model, seed, prompt, source texture hash) in a sidecar JSON; licences
recorded per model (CC0/Apache-2.0 preferred; no CC-BY-NC); game-derived images stay private.

**Renderer side**: WoTD3D11Drv already consumes the base colour. Normal/roughness/height need a
per-pixel lighting term the engine does not provide (UE1 lighting is baked lightmaps; WoT passes
no surface tangent frames). Options for a later milestone: (a) "detail lighting" — modulate the
lightmap with a normal-map-derived term from a fixed light direction per zone (cheap, stylised);
(b) RTX Remix through a D3D9 device, where PBR maps are first-class (see `RTX_REMIX_COMFYUI.md`).

## Answers in short

| Question | Answer | Label |
|---|---|---|
| Can the AI pipeline enhance WoT without Remix running WoT? | Yes: generation is offline; delivery through our own D3D11 renderer's override folder | VERIFIED (prototype) |
| Is the RTX Remix ComfyUI integration usable today? | Node pack yes (WIP per its README), Remix 1.6 / "ComfyUI Version 2" not released until 2026-10-23 | VERIFIED |
| Can it share AssetPipeline's ComfyUI? | No — dependency pins conflict; separate install | VERIFIED |
| Quality of the first local prototype | technically valid, artistically not acceptable (tiling ghosts, generic layout, off-style colour) | VERIFIED (lead review; owner review pending) |
