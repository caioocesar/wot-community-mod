# M3 — source-preserving HD material experiments (2026-10-14)

**Technical experiment: EXECUTED. Artistic acceptance: PENDING; no production-quality
success is claimed.** A2 and B are submitted for owner review, not approved art. The
stronger native-2048 reference edit B2 is rejected. No HD pack or batch conversion is justified.
Continuation checkpoint was `5d3c48c` on `main`; delivery revision is the commit containing
this report. The final delivery message records its hash and confirmed push result.

## Source and extraction — VERIFIED

- `MordethT.SurfaceFloor.StonStre4801c1`, exported locally with the existing
  `wotlab.texswap.read_texture` / `texture_layout`, reading the working copy's package only.
- 256x256 P8, 256-entry palette, nine mips. Package SHA-256:
  `29332671ade3495445331f14c30fbe29be27e39965e78f18385fa6012d3c0524`.
- Local RGB PNG SHA-256:
  `75ac66e846e5a170fdf56355f6ef5325c44095be33d7be65b66c34920ab3e7cc`.
- Mean RGB 75.31 / 68.95 / 66.52: dark, slightly warm neutral stone. Mean-channel
  brightness percentiles 5/50/95: 22.33 / 67 / 127. This is not the blue lighting tint
  seen in the game. Base colour must not bake that game lighting tint in again.
- Review through engine panels: irregular small stones in horizontal runs, narrow dark
  joints, cracked/worn grain, a distinctive broad strip along one side. The strip and
  existing cracks must remain; replacing this with a regular square grid changes identity.
- Imported by `Arena_05`; **actual lightmapped surface** verified near PlayerStart0.
  Final rig: origin `(-8328.1, 8472, -1197.6)`, yaw `49600`, top-down and oblique views.
  Early balcony/nearby-street captures used other floor materials and are exploratory only.
- Renderer locator confirms the material has a lightmap and detail texture. Engine UVs,
  map scale, original packages and the `OneXBlending` lightmap mode are preserved.
  Detail textures remain at the existing D3D11 profile settings for every comparison.

All proprietary images, references, derived textures, history JSONs and captures are local:
`<cache>\private\m3\` and `...\evidence\`.
Extracted textures were not opened in the agent transcript or sent to a cloud service;
visual inspection used in-game screenshots as required by this repository's policy.

## Methods and model provenance — VERIFIED

Three distinct approaches, with two additional trials inside those approaches:

| Trial | Workflow | Native / delivered size | Runtime / outcome |
|---|---|---|---|
| A | Official Real-ESRGAN x4plus restoration, source image consumed by the model | 1024 / 2048 (last 2x is Lanczos) | 4.86 s; softer, changed colour; raw candidate not recommended |
| A2 | A plus periodic Gaussian low-frequency source correction, radius 12 delivered pixels | 1024 learned / 2048 delivered | Retains A's high frequencies; best colour-controlled restoration trial; review candidate |
| B | FLUX.2 klein with VAE-encoded original as both reference conditioning and initial latent; Euler/simple, 8 steps, CFG 1, denoise 0.25 | 1024 / 2048 (last 2x is Lanczos) | 49.86 s; strongest AI structural retention; conservative visual improvement; review candidate |
| B2 | ReferenceLatent + empty native-2048 latent; official Flux2Scheduler, Euler, 4 steps, CFG 1 | 2048 / 2048 | 55.49 s; substantial colour/layout drift despite consuming the reference; **REJECTED** |
| C | Periodic, band-limited multiscale mineral grain; source-derived joint/edge mask; seed 20261014, strength 4 | Procedural 2048 | Structural baseline; adds grain, cannot recover authored material detail; not a production-art claim |

All diffusion trials: seed 20261014, batch 1. Exact prompt, graph and ComfyUI execution
history are saved privately as `<trial>-graph.json`, `-submission.json`, `-history.json`.
The prompt asks to preserve each stone, all joints/cracks, the warm grey/brown palette,
and add only mineral surface detail. B2 demonstrates why a prompt plus reference alone
does not guarantee preservation. No text-only material generation was repeated.

ComfyUI 0.38.0, embedded Python 3.13.14, torch 2.14.0+cu130. Existing runtime used read-only,
custom nodes disabled, own directories and loopback port 8189. No dependency installation,
no AssetPipeline edits, no shared model/configuration overwrite, no paid calls. Servers
were stopped before performance captures. No PBRify/Remix nodes installed.

| Resource | Exact SHA-256 | Licence / verification |
|---|---|---|
| RealESRGAN_x4plus.pth, official v0.1.0 release, 67,040,989 B | `4fa0d38905f75ac06eb49a7951b426670021be3018265fd191d2125df9d682f1` | Upstream BSD-3-Clause; downloaded into the WoT cache only; official HTTPS origin, no independent published checksum |
| flux-2-klein-4b.safetensors | `ec3d4e733a771f61c052fb4856c48b336c55eaf2c65487c2a1faeb9bbda7a343` | Apache-2.0; local hash matches the existing per-file licence registry |
| qwen_3_4b.safetensors | `6c671498573ac2f7a5501502ccce8d2b08ea6ca2f661c458e708f36b36edfc5a` | Apache-2.0; same verification |
| flux2-vae.safetensors | `868fe7b343cc8f3a19dbcfcafbc3d5f888802be3f89bd81b65b3621a066ce8f3` | Apache-2.0; same verification |

Sources: [official Real-ESRGAN release](https://github.com/xinntao/Real-ESRGAN/releases/tag/v0.1.0),
[upstream licence](https://github.com/xinntao/Real-ESRGAN/blob/master/LICENSE).
Shared resource permissions were read from `<local licence register>`; their
hash checks are in private `model-verification.json`. No model binaries enter Git.

## Colour, structure and tiling

| Trial | Mean Lab shift | L/chroma histogram L1 | Contrast ratio | Source-scale horizontal edge correlation |
|---|---:|---:|---:|---:|
| A | 4.02 | 0.219 / 0.911 | 0.913 | 0.904 |
| A2 | 0.04 | 0.087 / 0.163 | 0.930 | 0.903 |
| B | 1.42 | 0.120 / 0.357 | 0.947 | 0.963 |
| B2 | 17.36 | 1.075 / 0.450 | 0.794 | 0.153 |
| C | 0.01 | 0.039 / 0.030 | 0.987 | 0.968 |

Correlation measures preservation, not artistic detail or an exact crack-by-crack match.
A2 corrects only broad drift; a synthetic test confirms it retains new high-frequency
variation. C's good metrics do not make added noise an artistic success.

The original itself has nonzero boundary jumps: 21.91 RGB levels horizontally / 22.05
vertically, versus interior neighbour changes 16.95 / 16.85 at 256 pixels. Comparing that
directly with adjacent-pixel changes at 2048 would exaggerate seam ratios. Raw edge jumps
at 2048: A2 24.50/17.94, B 23.27/22.29. These numbers do not establish seamlessness.

Generated local 2x2, 4x4, half-offset and enlarged-crop sheets. Inspected actual-engine
2x2/4x4 panels: the inherited border strip repeats conspicuously at the source period;
no mirrored/repeated extra seam band was introduced. Existing repetition and boundary
transitions remain visible, so **strict seamless artistic quality is not established**.
No naive mirroring, offset-image cross-fade or duplicated-joint repair was applied.
Periodic filtering keeps C's added grain and A2's correction continuous across boundaries;
it deliberately does not redraw or erase the architectural border to hide repetition.

## In-game rendering and performance — VERIFIED, limited sample

Final comparison: six sequential 1920x1080 runs, identical four-pose sequence, same
resolution/settings/scale/lighting, 22 game seconds each, exit 0, six screenshots each.
All five HD trials logged the exact override at 2048x2048 / 12 mips, no original package edit.
`summarize.py` refuses camera mismatches. Comparison panes separate real lightmapped
floor views from unlit tiling/detail panels; neither alone is an artistic approval.

False-colour diagnostic: top-down floor **mip1 (1024)**, enlarged panel **mip0 (2048)**,
observed in actual screenshots. It proves there is no 256 cap on this override; it does
not claim the natural floor always samples mip0. Diagnostic disabled for artistic captures.
The original geometry/other materials remain visible in both source and HD versions.

120 FPS cap retained; MSAA/Bloom/HDR settings unchanged. RTX 5060 Ti 16 GB, driver 617.42.
GPU timestamps are sampled every 30 frames, disjoint intervals rejected, polled without
flush/wait, spanning renderer work before Present/cap. GPU span includes submission/starvation
effects; it is not exclusive shader time. Reported frame statistics include screenshots
and one-time loading, so averages are not steady-state gameplay throughput benchmarks.

| 1080p, 22 s | Average FPS | Frame p50/p99 ms | GPU mean render span ms | Final process-local GPU allocation MB |
|---|---:|---:|---:|---:|
| Original | 115.6 | 8.3 / 8.6 | 0.302 | 103.2 |
| A | 114.8 | 8.3 / 8.3 | 0.228 | 121.4 |
| A2 | 114.8 | 8.3 / 8.4 | 0.226 | 126.1 |
| B | 114.7 | 8.3 / 8.4 | 0.262 | 123.1 |
| B2 | 114.8 | 8.3 / 8.3 | 0.203 | 124.1 |
| C | 114.9 | 8.3 / 8.3 | 0.296 | 124.1 |

Do not infer an HD GPU speedup from these small, noisy samples. RGBA8 mip-chain payload
is about 21.33 MiB per 2048 override (22,369,620 bytes exactly). DXGI process allocation
includes other textures/scene buffers and allocator noise; it is not isolated texture VRAM.

A2 1080p PNG decode+mips **233.890 ms**, CPU texture creation+submission **8.309 ms**;
largest frame **246.2 ms**. Other trials: decode+mips 224.7–261.8 ms, CPU submission
7.25–11.75 ms. These are one-load observations, not disk-cold load distributions.
**GPU transfer-only latency remains unmeasured**: D3D11 creation/submission is asynchronous.
The measured stall is a reason to preload/cache overrides before any larger pack.

1440p original/A2: **111.7 / 111.5 FPS**, frame p50/p99 **8.3/8.3 ms** for both;
GPU mean **0.341 / 0.523 ms**, final GPU allocation **167.4 / 189.7 MB**. A2 decode+mips
229.277 ms, CPU creation/submission 8.138 ms. One run each, no claim of significance.

60-second 1080p observation: source/A2 **118.6 / 117.5 FPS**, p50 **8.3 / 8.3 ms**,
p99 **8.3 / 8.4 ms**. Final allocations **103.1 / 125.6 MB**, with all last six periodic/
exit readings unchanged for each run: no continuing GPU allocation growth observed.
This is only a one-minute GPU-memory check, not a CPU heap or long-session leak proof.
A2's sampled GPU mean was 0.698 ms with an **89.394 ms outlier** (source 0.281 ms,
max 5.760 ms); the short samples/system scheduling do not establish its cause. It is
retained in evidence rather than discarded. A2's largest frame interval was 144.7 ms.

## Review artifacts and recommendations

Private root: `<cache>\private\m3\`:

- Start with `ingame-A2-floor.png`, `ingame-A2-detail.png`, `ingame-A2-2x2.png`,
  `ingame-A2-4x4.png`; compare the corresponding `ingame-B-*` files.
- Equivalent `ingame-A-*`, `ingame-B2-*`, `ingame-C-*` show the other trials.
- `comparison-A.png`, `comparison-B.png`, `comparison-C.png`, `detail-*.png`,
  `<trial>-2x2.png`, `<trial>-4x4.png`, `<trial>-offset.png` are local raw-image sheets
  for the owner, not uploads/agent inputs. `source-reference-sheet.png` combines the source,
  its 2x2 repeat, palette swatches and identifiers; `reference-nearest.png` is the enlarged source.
- `captures-1920x1080-22s.json`, `captures-2560x1440-22s.json`,
  `captures-1920x1080-probe-22s.json`, `captures-1920x1080-60s.json` link actual evidence
  directories and exact override hashes. `performance-summary.json` indexes the main set.

**Best technical structural method: B. Best restoration trial for artistic review: A2,
with B as the alternative. No final artistic winner and no production quality pass.**
A2 retains the source layout/palette with smoother reconstruction; B retains more of the
source's rough grain but its refinement is conservative. C is a preservation baseline,
not a convincing independent HD reconstruction. B2 is rejected for hallucination/drift.
The actual-game improvement is modest, lighting is dark, original repeated structure is
still prominent, and 1024 learned output expanded to 2048 is a real limit for A2/B.

Next: owner review, then one artist-guided refinement of this same surface with explicit
stone/joint masks and edge treatment. Validate increased detail without smooth/waxy stones
or sharpening halos. Do not start a batch pack, PBR renderer or another game system.

Future material data can share the source UVs: reviewed height/normal/roughness/AO are
possible, but painted shadows/joints make blind albedo-to-height conversion unreliable.
No new maps were invented here, ordinary stone is dielectric (no metallic map needed),
and today's renderer consumes base colour only. Parallax would need height and renderer
work later; it is not part of this delivery.

## Validation and boundaries

- Fresh Python repository suite: **63 passed**, 0.550 s; includes five new synthetic
  structure/periodic-filter/frequency-lock/output-protection tests. Focused tests also passed. Historical
  baseline before M3: 58 tests. Existing Pillow `getdata` deprecation warning remains.
- Native x86 MSVC build succeeded; original `WoTModM3` compiled with **0 errors / 0 warnings**
  in UCC's compiler summary (the wrapper also lists expected missing-old-package warnings
  from the package rebuild).
- After measurements, the byte counter was corrected from the rounded mip-chain estimate
  (one byte high) to the exact payload sum; query closing also handles non-presenting frames.
  The final build/targeted smoke checks these diagnostics; measured artistic paths/inputs
  remain unchanged, so their previous captures are reused rather than repeating the matrix.
  Final source/A2 6 s smoke: both exit 0, actual 1920x1080 screenshots, normal mip colours,
  exact 22,369,620-byte payload logged. Evidence index: `captures-1920x1080-6s.json`.
- Actual game validation covers affected single-player renderer/material paths, not a
  repeat of the prior multiplayer/renderer feature campaign. No broad network/other-GPU
  regression, fullscreen, long gameplay session or PBR validation was run.
- Original installation verification: 276/276 existing inventory entries unchanged
  (211 hashes + 65 size/date entries), no extra files; working MordethT package matches it.
  Final verification is preserved privately by `workflow.py verify`.
- No proprietary/model/image/binary files in the commit; only original tools, tests,
  diagnostic renderer source and docs. Original installation never launched.
- No edits to AssetPipeline/ProjectMemories/FivePowers. No cloud upload or paid call.
