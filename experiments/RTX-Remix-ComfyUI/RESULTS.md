# M2 Track C — RTX Remix 1.6 + ComfyUI research and local PBR prototype — results (2026-10-14)

Research: `docs/research/RTX_REMIX_COMFYUI.md` (C1/C5), `docs/research/AI_MATERIAL_PIPELINE.md`
(C2–C4). This file records what was **run**. Outputs (images) stay in
`<cache>\scratch\c3\` and `evidence\` — not in Git (original test material,
but kept with the other evidence).

## Constraints respected

No downloads, no installs, no paid/cloud services, no game texture used as AI input, AssetPipeline
repository not modified, shared ComfyUI used read-only (0 files written into its install, checked
after the run), GPU used only after checking that the other projects' GPU jobs (FivePowers in
Unreal, an AssetPipeline reconstruction run) had finished; the instance was stopped right after
(VRAM 13.2 GB → 1.5 GB). Hardware: RTX 5060 Ti 16 GB, driver 617.42 (`nvidia-smi`).

## Runs

| Step | Command / tool | Result | Label |
|---|---|---|---|
| Procedural original fixture | `python -m wotlab pbr --out …\c3\fixture2 --name wotm2_flagstones_fixture --no-tile` | 1024² BC/H(16-bit)/N(DX)/R/M/AO; seam score BC **1.04**, N 1.13; BC↔height alignment 0.74; 24 s | VERIFIED |
| Same with the generic cross-fade | `… --out …\c3\fixture` | joints **ghosted** (doubled lines) — cross-fade must not be used on structured, already-tileable images | VERIFIED (visual) |
| Blender preview | `blender --factory-startup -b -P blender_preview.py -- <dir> <name> preview.png 48` (CPU Cycles, 8 s) | maps load with the right colour spaces; DX normal flipped to GL correctly; 2×2 tiling without seams for the fixture | VERIFIED |
| AI base colour | isolated ComfyUI (shared install v0.38.0, port 8189, `--disable-all-custom-nodes`, own dirs) — FLUX.2 [klein] 4B (bf16, distilled), Qwen3-4B, FLUX.2 VAE; 1024², 4 steps, cfg 1, seed 20261014, original prompt (ancient flagstones; `scratch\c3\ai\request.json`) | image in **46 s** | VERIFIED |
| AI set | `python -m wotlab pbr --albedo albedo_raw.png …\c3\ai\set` | alignment **0.85**; seam score raw **1.51** → after cross-fade **1.65** (worse) | VERIFIED |
| AI preview | Blender as above | believable stone detail, but visible doubled joints in the blend band, regular square grid, lighter/bluer than Shadar Logoth | VERIFIED (visual) |
| In engine | base colour as `HDTextures\WoTModA.Tests.T1024.png`, `HDGame` on WoTD3D11Drv | `HD override WoTModA.Tests.T1024 1024x1024 (11 mips)`; true-colour detail on screen (`evidence\m2-c3-ingame.png`) | VERIFIED |

## Visual verdict (lead's review — not an art approval)

| Candidate | Technical | Artistic |
|---|---|---|
| Procedural fixture | valid, seamless | CG-looking (pinched bevels at stone corners) — **test fixture only** |
| FLUX.2 klein text-to-image | valid, aligned maps | **not acceptable**: tiling ghosts, generic grid layout, off-style colour |

Both are clearly test material; nothing here is proposed as game art. **Owner review required.**

## What it would take to reach acceptable quality (next steps)

1. Generate *from the original texture* (reference edit / low-denoise img2img), not from text, so
   layout and identity are preserved; the original never leaves the machine.
2. Seam repair by inpainting the offset seam cross, not cross-fading.
3. PBRify (CC0, ≈ 167 MB, needs owner approval to download) in a separate ComfyUI install for
   AI normal/roughness/height, compared with the `wotlab.pbr` baseline.
4. Style gate (`wotlab.retex.identity`) + Blender and in-game same-camera previews + owner review.
5. Per-pixel use of normal/roughness requires renderer work (see AI_MATERIAL_PIPELINE.md); today
   only the base colour reaches the screen.

## RTX Remix

Remix 1.6 is not released (announced for 2026-10-23); nothing Remix-related was installed or run.
The runtime path for WoT remains BLOCKED for the original renderer and needs a future 32-bit D3D9
render device (no second renderer was started in this milestone).
