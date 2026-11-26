# M3.2 — modern material rendering and scan-guided retexturing: results

Date 2026-10-15. Hardware: RTX 5060 Ti 16 GB, 120 fps cap, windowed, invisible desktop.
Everything below ran in the marked working copy (**verified in the working copy** unless
labelled "offline tested"). Original install re-verified unchanged before and after
(276/276, `private\m3_2\original-verification*.json`). Review gallery (local only, never upload):
`<cache>\private\m3_2\review\index.html` (36 images).

| Track | Status |
|---|---|
| A — normal mapping | **COMPLETE** (all seven criteria; BSP only, meshes not in scope) |
| B — scanned materials | **COMPLETE** (provenance, transfer, three candidates, alignment, seams, no proprietary files in Git) |
| C — artistic validation | **COMPLETE as a review package; candidates SUBMITTED for owner approval** — nothing approved |

Artistic verdict of the agent (not an approval): **clearly better than M3.1 and than the
original under neutral light and at close/oblique range in the real level; modest at normal
gameplay distance under the original dark lighting.** Recommended for owner review: **C2 + normal
map + improved lighting + ridge UV remap**. Not production-quality until the owner says so.

## Track A — normal mapping (renderer)

Design and formulas: `docs/research/MATERIAL_RENDERING.md`.

| Criterion | Evidence |
|---|---|
| 1 Metadata works | `<texture>.material.ini` parsed and logged (`WOTD3D11: material … slot=0 normal=yes …`); albedo-only descriptors, normal + relief, fixed/auto light, projections all used in runs |
| 2 Tangent normals correct | dome normal map on every BSP surface under a known neutral light (`tangent.json`): convex domes lit from the light side everywhere; world-normal view consistent across facets (`diag/tangent_worldnormal.png`) |
| 3 BSP/UV orientations | floor diagnostic albedo (arrows +u, dots +v) on the four camber facets with scales 1.000/0.952 and different phases: identical lighting; walls/pillars of four orientations; `WOT_NM_MIRROR_U=1` mirrors the albedo, lighting unchanged |
| 4 Original lighting intact | no descriptor: new DLL **bit-identical** to the M3.1 DLL on all static views; all BSP forced through the NM path with a flat map: ≤ 1/255 (`regression.json`). Remaining differences = animated actors and a two-state level light in the `top` pose (same magnitude between runs of one DLL) |
| 5 Optional | per-texture descriptors only; `NormalMapping=False` = original path; `@all` exists for diagnostics only |
| 6 Performance measured | below |
| 7 In-game relief | `real-*`, `neutral-*` sheets; relief-factor and light-direction debug views |

Bug found and fixed during validation: the batch's normal map was assigned before the
previous batch was queued, so the last normal-mapped batch before a non-normal-mapped surface
sampled the null texture (flat cyan in the world-normal view). Fixed in `SetDescriptorSet`.

Performance (`steady-60s.json`, `steady-60s-extra.json`, gameplay pose, 60 s each):

| Condition | fps (avg) | GPU render span mean | GPU memory (exit) | NM CPU per frame | one-time load |
|---|---|---|---|---|---|
| original | 119.7 | 0.275 ms | 99.8 MB | 0 | — |
| C2 albedo only | 119.7 | 0.268 ms | 121.5 MB | 0 | albedo 168-180 ms (PNG decode ~101-105 ms) |
| C2 + normal map | 119.7 | 0.262 ms | 144.9 MB | 0.021 ms (4 facets) | + normal map 136-159 ms |
| C2 + normal map + improved lighting | 119.1 (one 345 ms stall) / repeat 119.8 | 1.66 ms (one 342 ms sample) / repeat 0.281 ms | 143.5 MB | 0.021 ms | same |
| every BSP facet normal-mapped (worst case, diagnostic) | 119.8 | 0.268 ms | 101.0 MB | 1.11 ms (102 facets) | — |

The single 342 ms GPU-span sample did not recur in the repeat; same unexplained class as M3.1's
154-184 ms outliers. Normal-map mips are linear + renormalised; mip proof (`probe.json`, C2,
normal-mapped path): close-up 95 % mip0; gameplay 16 % mip0 / 7 % mip1 of the screen; wide
mip1-mip2; top-down a trilinear mip0/mip1 blend.

## Track B — scan-guided reconstruction

Method and provenance: `docs/research/SCAN_GUIDED_RETEXTURING.md`. Primary CC0 scan Poly Haven
`rock_surface`, secondary `worn_rock_natural_01` (C3 erosion). Build: 86 s for three candidates
(`candidates.json`).

| | C1 conservative | C2 balanced | C3 high-fidelity |
|---|---|---|---|
| ΔE stones / mortar / strip | 0.13 / 0.68 / 0.22 | 0.14 / 0.70 / 0.22 | 0.13 / 0.68 / 0.22 |
| low-frequency / edge correlation | 0.998 / 0.991 | 0.987 / 0.931 | 0.967 / 0.830 |
| stone detail std (source upscale 16.6) | 17.6 | 16.4 | 19.3 |
| normal tilt median / p95 | 8.7° / 29.5° | 16.6° / 49.2° | 22.3° / 62.4° |
| albedo↔height alignment | −0.10 | 0.13 | 0.26 |
| wrap jump vs interior p95 (full res) | 6.68 / 6.66 | 9.21 / 10.8 | 12.53 / 15.5 |

Stone placement, mortar network, the strip and even the original purple stain survive in all
three (unlit panels). Tiling at 2×2/4×4 adds no seam; the strip repeats as in the original.
Visual review (engine captures only):
* **C1**: the original painting, sharpened, with subtle relief; safest identity, smallest gain.
* **C2**: crisp scanned rock faces, chipped edges, recessed light mortar; best balance.
* **C3**: richest relief and mineral variation; the granular grain becomes speckle up close.
* Common issues: flat relief in the stained area (segmentation); the scan grain is uniform.

## Track C — artistic validation

Identical six floor cameras (gameplay, oblique, cross, close, top, wide) at **1920×1080** for 19
conditions (`ingame-1920x1080.json`) and at **2560×1440** for 7 (`ingame-2560x1440.json`); all
exit 0, sequence complete, correct screenshot size. A layout guard (48×27 luminance correlation
per pose vs the reference run; measured −0.10 for a transient dead-pawn run, ≥ 0.96 for valid
runs) caught one transient failure and retried it.

* **Condition 1, neutral light** (`WOT_NM_NEUTRAL`): the clearest improvement of the project
  so far; C2/C3 read as real stone paving with relief, the original as a blurred painting.
* **Condition 2, real Shadar Logoth lighting**, controls one variable at a time — original | HD
  albedo | + normal map | + improved lighting:
  - close/oblique: HD albedo alone is already visibly sharper; the normal map adds subtle relief
    under the baked lighting; with the improved lighting the stone relief reads.
  - normal gameplay distance: the patch reads crisper, but the level's darkness dominates.
* **Improved lighting** (relief 1.6, ambient share 0.3, global moonlight fill
  `0.045 0.05 0.065` from (−0.5, 0.35, 0.8)): mean screen luminance in the test views 13→16.5
  (gameplay), 13→16.9 (wide); still a dark level. The same fill on the ORIGINAL texture is in
  the gallery as a control, so lighting and material effects are separable.

### C3 — UV discontinuity

Measured texel phases (`uvphase.json`): outer-left 82.6, inner-left 190.0, inner-right 122.0,
outer-right 251.8 (outer facets 0.952 texels/unit). The curb strip (source columns 1..67)
appears only on the two outer facets; the 68-texel jump at the camber ridge keeps it off the
inner facets — a designed offset that produces the visible ridge seam.

| Variant (renderer material coordinates; no map edit) | Result |
|---|---|
| global planar projection (u = −X + 190) | removes all seams but draws the curb strip through the middle of the street — **rejected** (composition) |
| ridge remap (inner-right facet = mirrored continuation of inner-left, u = X + 200) | ridge seam gone, no strip on inner facets — **recommended** |
| outer-facet seams (scale 0.952) | not changed; aligning them moves the curb ~22 units inward (owner decision) |

**Level edits are not required** for the visible improvement or for the main seam.

## Remaining blockers / limitations

* The dark original lighting limits gameplay-distance visibility; the fill option does not
  reach meshes (characters/props) and is a process-only experiment, not an INI setting yet.
* Mesh normal mapping, shadow-aware light directions, per-facet light lists (CPU), map
  compression — not done.
* Weave/VFX dynamic lights not validated with relief (included by design, not observed).
* Owner approval pending for everything visual.

## Evidence index (private)

`<cache>\private\m3_2\`: `regression.json`, `tangent.json`, `locate.json`,
`uvphase.json`, `uv-variants.json`, `candidates\` (C1-C3 albedo/normal/height/roughness PNGs and
2×2/4×4), `candidates.json`, `scan-convention.json`, `ingame-*.json`, `panels.json`, `probe.json`,
`steady-60s*.json`, `final-smoke.json`, `diag\`, `review\`. Runs: `<cache>\evidence\*m32-*`.
