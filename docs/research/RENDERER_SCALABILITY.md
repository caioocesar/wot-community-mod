# Renderer scalability — profiling, light selection, texture loading, stress (Milestone 3.3, Track A)

Status: implemented in WoTD3D11Drv and measured in the working copy (2026-10-15). Hardware: RTX
5060 Ti 16 GB, 120 fps cap, windowed, invisible desktop. Numbers: private `m3_3\profile.json`,
`loading.json`, `stress.json`, `light-cache-ab.json`, `spike-isolation.json`; tables in
`experiments/M3.3-renderer/RESULTS.md`.

## A1 — Profiling (what the renderer now reports)

Periodic and exit `WOTD3D11:` lines: frame interval p50/p95/p99/max; **CPU-busy** p50/p95/p99
(frame interval minus the time blocked in `Present` and in the frame limiter); **GPU render span**
p50/p95/p99 (timestamp queries, `WOT_GPU_TIMING=1`, every frame with `WOT_GPU_TIMING_EVERY=1`);
draw calls per frame; process private memory / working set; GPU memory (DXGI); normal-mapped facets,
vertices, CPU time and the light-selection share; static-light cache hits/misses; moon mesh-light
CPU; texture jobs (queued/done/from cache/failed/discarded, worst creation time) and one line per
load (`HD load ... wait/read/decode/mips/create`); **spikes** (> 40 ms) with busy/wait split, draws,
GPU creations and uploads in that frame. Descriptor scan time is logged once.

Baseline before the changes (M3.2 DLL): every BSP facet normal-mapped cost 0.77–1.11 ms CPU per
frame (102–115 facets, all 121 lights tested at every vertex); a 2048² override 135–150 ms on the
render thread (PNG decode 64–74 ms, mips 63–70 ms, create 8–13 ms); a normal map 136–159 ms.

## A2 — Light selection

1. **Per-facet culling**: the lights whose sphere reaches the facet's bounding sphere are selected
   once per facet (buffer of 256, no truncation in Arena_05's 121 lights); vertices evaluate only
   those. (A 64-entry buffer truncated the selection and gave view-dependent results — found by
   the cache A/B test and fixed.)
2. **Static-light cache**: the dominant-direction sum of static lights depends only on the world
   position and normal of a BSP vertex; it is computed once over all static lights (world space,
   64K-entry open-addressing table) and transformed to camera space per frame; lights on non-static
   actors are added every frame. Cleared when the level or the static-light set changes (signature).
3. **Moving lights**: light actors that are not `bStatic` are re-read every frame through validated
   pointers (`UObject::GetIndexedObject(Index) == Actor`, `bDeleteMe`, `XLevel`); a full gather
   (~0.3 ms) runs every 250 ms to pick up new lights (latency ≤ 0.25 s for a newly spawned light).

Result: all-BSP worst case 0.27 ms CPU per frame (115 facets, 1149 vertices; light selection
0.08 ms; cache hit rate 99 %), cache vs direct evaluation identical within 1/255 on static views.
No deferred renderer, no shader-side light lists: not needed for this target.

## A3 — Texture loading (ADR-025)

* Worker thread for decode + mips (WIC, VirtualAlloc buffers, no engine calls, no device calls);
  render-thread creation at `Lock` within 4 ms; HD albedo swapped into the engine's texture cache
  when ready (the original texture is drawn until then); material maps enable the normal-mapped
  path when ready. `AsyncTextureLoading=False` = same work synchronously.
* Baked cache: `python -m wotlab texcache <HDTextures>` writes `<name>.dds` (BC7 mode 6 for colour,
  BC5 for normal maps — z rebuilt in the shader — BC4 roughness, or RGBA8), full mip chains with
  the renderer's exact filters, and the PNG's size + write time. The runtime verifies those and the
  device's format support (`CheckFormatSupport`: BC7/BC5/BC4 supported on this GPU); anything else
  falls back to the PNG. Quality on the M3.2 C2 maps: albedo BC7 49.5 dB PSNR; normal BC5 mean
  1.5°, p99 4.9° angular error. 2048² sizes: RGBA8 + mips 22.4 MB, BC7/BC5 5.6 MB.
* Not built: streaming, eviction, residency budgets (not needed below ~100 materials, see A4).

## A4 — Stress test

Diagnostic `WOT_NM_STRESS=1` assigns the N loaded descriptors to BSP facets by world position, so N
distinct synthetic materials (original 2048² fixtures, `synthetic.py`, 4 base patterns copied under
N names → N separate files and GPU textures) are drawn side by side in one view; Arena_05 has only
28 distinct BSP textures, so N > 28 is impossible by texture name. Conditions: N = 1, 10, 50, 100
(BC5 DDS, background); 100 PNG-only background and synchronous; 100 + all 28 BSP albedo overrides
(BC7); the same + moonlight. Results: RESULTS.md.

## Measurement caveat

From mid-session onwards the machine showed periodic 2.3–2.9 s stalls (every ~8.5 s) and later
GPU-span p99 of ~20 ms in every configuration — including the M3.2 DLL with no features
(`spike-isolation.json`). They are external to the renderer (other workloads on the PC); A/B
conditions were therefore run back to back and medians are reported next to the tails.
