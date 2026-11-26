# Scan-guided, structure-preserving retexturing (M3.2 Track B)

Target: `MordethT.SurfaceFloor.StonStre4801c1` (256×256 P8, Shadar Logoth street patch in
Arena_05). Code: `tools/wotlab/material_scan.py`, `tools/wotlab/material_normals.py`,
`experiments/M3.2-materials/track_b.py`. Results: `experiments/M3.2-materials/RESULTS.md`.
All game-derived inputs and outputs stay in `<cache>\private\m3_2\`.

## Why a different strategy

M3.1 (rejected) added detail by super-resolution/diffusion **inside** the original image, so
new detail was microscopic and vanished at gameplay distance. M3.2 changes two things:
1. detail comes from a **real scanned stone surface** (CC0) at medium and high frequencies
   (up to ~6 source texels), not from a model hallucinating inside an 8× upscale;
2. the scan's **height and normal maps** drive a normal map the renderer can now light
   (`MATERIAL_RENDERING.md`), so relief survives the mip chain as shading, not as speckle.

## CC0 sources (B1) — provenance

Downloaded 2026-10-15 19:34 UTC into `<cache>\materials\`
(91 MB total; MD5 verified against the Poly Haven file API; SHA-256 recorded in
`materials\downloads.json`). Licence: **CC0** — "Our assets are all licensed as CC0. … You do
not need to give credit" (https://polyhaven.com/license, checked 2026-10-15). Asset
metadata was looked up once through the public API (https://api.polyhaven.com), which asks
for a "Powered by Poly Haven" credit when building on the live API — given here:
*material lookup powered by Poly Haven*. Not redistributed by this repository.

| Asset | URL | Authors | Physical size | Maps used (2K PNG) | Role |
|---|---|---|---|---|---|
| Rock Surface (`rock_surface`) | https://polyhaven.com/a/rock_surface | Amal Kumar | 2.0 × 2.0 m | diffuse, nor_gl, displacement, rough (AO downloaded, unused) | primary: weathered mineral stone faces, mortar grain, strip surface |
| Worn Rock Natural 01 (`worn_rock_natural_01`) | https://polyhaven.com/a/worn_rock_natural_01 | Dimitrios Savva (photo), Rob Tuytel (processing) | 2.0 × 2.0 m | displacement (others downloaded, unused) | secondary (C3 only): pitted/chipped erosion that breaks stone edges |

Rejected after inspecting previews: ambientCG Rock035/043L/044/047/048/062 (cliff faces with
moss and large geological features), Poly Haven `dark_rock_02` (stratified, would invent large
structures), `monastery_stone_floor`/`stone_pathway` (contain their own joints).
Convention check: `nor_gl` decoded as OpenGL matches normals derived from the same asset's
displacement (correlation 0.94 for x and y, both assets).

## Method (B2/B3)

1. **Structure** (`material_structure.analyse`, M3.1, unchanged): 61 stones (periodic basin
   watershed), light mortar network, border strip at source columns 1..67; distance-to-boundary
   per stone. Base image: M3.1's seam-free periodic upscale (`base.png`).
2. **Frames**: every stone samples the scan through its own frame — circular-mean centre on
   the torus, quarter turn plus ±12° jitter, random offset, 2 scan pixels per output pixel
   (a stone ≈ 31 source texels ≈ 0.5 m of scan). Mortar and strip use one global frame with an
   integer scale so the 2048 output still tiles. No two stones share a patch; nothing repeats
   inside the texture. The scan normal is rotated with each stone (unit-tested against the
   rotated height).
3. **Relief**: stone plateau with a smooth bevel into the joints (bevel width/rise per
   candidate), bevel chipped where the scan surface is low near the edge (C2/C3; C3 adds the
   second scan's erosion), small per-stone height offsets, band-passed scan height on the
   stone faces, recessed mortar with fine grain, strip profile from the source's persistent
   column structure (grooves low, curb high). Normal = height normal ⊕ (RNM) rotated scan
   normal. Painted shadows are not read as depth.
4. **Albedo**: per pixel `low(base, 48 px) · (1 + scan detail) + kept original bands`. Scan
   luminance bands (< 6 px and 6..48 px) are normalised to the stone's original detail
   contrast, with a per-stone gain (0.8..1.2). Original bands are reduced **only inside
   stones** (mortar lines and strip grooves live in the mid band and define the composition).
   Cavity darkening from the final height on stones/strip only (mortar keeps its light
   identity). Finally per-region colour matching (`material_detail.match_colour`).

## Candidates (B4)

| | C1 conservative | C2 balanced | C3 high-fidelity |
|---|---|---|---|
| original detail kept in stones (high / mid) | 100 % / 100 % | 50 % / 60 % | 15 % / 30 % |
| scan detail (high / mid) | 0.35 / 0.25 | 0.6 / 0.6 | 0.9 / 0.9 + 25 % scan chroma |
| relief: bevel / rise / chipping / scan relief | 8 / 3 px / none / 0.8 | 10 / 5 px / 0.6 / 2.0 | 12 / 7 px / 1.0 + 2nd scan / 3.0 |
| scan normal share (RNM) | 0.35 | 0.6 | 0.85 |
| normal tilt median / p95 | 8.7° / 29.5° | 16.6° / 49.2° | 22.3° / 62.4° |
| ΔE (Lab) stones / mortar / strip | 0.13 / 0.68 / 0.22 | 0.14 / 0.70 / 0.22 | 0.13 / 0.68 / 0.22 |
| low-frequency correlation with source | 0.998 | 0.987 | 0.967 |
| albedo↔height alignment on stones | −0.10 | 0.13 | 0.26 |

## Known limitations

* The painted purple stain disturbs the M3.1 segmentation locally: no stones are found there,
  so the relief is flat in that area.
* `rock_surface` is a fairly uniform granular stone; in C3 the grain reads as speckle up close.
* Coarse composition (and its painted shading) is the source by design; the strip still
  repeats every 256 units exactly like the original.
