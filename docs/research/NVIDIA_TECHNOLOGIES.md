# NVIDIA graphics technologies for Wheel of Time — overview (2026-10-13)

Labels: VERIFIED (official source or our own measurement) · LIKELY · UNKNOWN · BLOCKED.
Details: `DLSS_FRAME_GENERATION.md` (DLSS, Frame Generation, Smooth Motion),
`RTX_REMIX_FEASIBILITY.md`, `MODERN_RENDERERS.md`, `../audits/HD_TEXTURE_SUPPORT.md`.
Full research notes with every source: `notes/nvidia-technologies-research.md`,
`notes/rtx-remix-research.md`, `notes/modern-renderers-research.md`.

## A1 — This machine (measured, read-only; no setting changed)

| Item | Value | Source |
|---|---|---|
| GPU | **NVIDIA GeForce RTX 5060 Ti, 16 GB** (16 311 MiB), Blackwell, compute capability 12.0, PCIe gen 4 | `nvidia-smi` (VERIFIED) |
| Driver | **617.42** (Windows driver 32.0.16.1742, 2026-09-29), WDDM 3.2, hardware-accelerated GPU scheduling **on** | `nvidia-smi`, `dxdiag /t` (VERIFIED) |
| DirectX | DirectX 12, feature levels **12_2** … 9_1 | `dxdiag` (VERIFIED) |
| Second adapter | Intel UHD Graphics 750 (iGPU, idle) | `dxdiag` |
| Displays | 2560×1440 @ 120 Hz (primary) and 1920×1080 @ 120 Hz | `dxdiag` |
| NVIDIA software | NVIDIA App 11.0.9.251, ShadowPlay 11.0.9.500, FrameView SDK 1.9, CUDA 12.8, Nsight | installed-programs list (VERIFIED) |
| RTX generation | RTX 50 (Blackwell) | — |
| DLSS Super Resolution / DLAA / Ray Reconstruction | supported (all RTX) | NVIDIA DLSS support table (VERIFIED) |
| DLSS Frame Generation 2× and **Multi Frame Generation 3×/4×** (and DLSS 4.5 6×/Dynamic MFG) | supported (RTX 50 only for MFG) | NVIDIA (VERIFIED) |
| **NVIDIA Smooth Motion** | supported (RTX 50 since its launch; RTX 40 since Aug 2025) for DX11/DX12/Vulkan | NVIDIA (VERIFIED) |
| NVIDIA App per-program settings for WoT | **not inspected/changed** — would be a driver-profile change (needs owner approval) | — |

Evidence: `<cache>\evidence\A1-gpu\` (`nvidia-smi.csv`, `nvidia-smi-q.txt`, `dxdiag.txt`).

## Technology matrix

| Technology | Hardware here | Prerequisites | Works with WoT today? | Effort | Expected visual gain | Performance impact | Licensing | Our test result | Recommendation |
|---|---|---|---|---|---|---|---|---|---|
| **NVIDIA Smooth Motion** (driver frame interpolation) | yes (RTX 50) | DX11/DX12/Vulkan swap chain → dgVoodoo D3D11/12 qualifies on paper; per-program toggle in NVIDIA App | **UNKNOWN — awaiting owner action** (needs a visible desktop and a per-program driver setting) | trivial (settings) | motion smoothness only; no image detail; HUD ghosting likely | displayed fps ×2, latency + ~10 ms; does not change engine timing | driver feature, nothing to ship | baseline prepared: `dgv-d3d11-fps60-smoothmotion` runs at 59 real fps, game speed 1.04 (hidden, SM off) | worth one owner test; low value because the game already runs > 120 fps |
| **DLSS Super Resolution / DLAA** | yes | own renderer providing depth, motion vectors, jitter, exposure, reset flags; D3D11 or D3D12 via Streamline | **no** — impossible through D3DDrv/dgVoodoo (no depth/motion vectors exposed) | high (inside a new render device) | DLAA = best-in-class anti-aliasing; upscaling not needed for performance | small GPU cost | Streamline MIT; DLSS DLLs under NVIDIA RTX SDK licence (ship signed DLLs, attribution, no stand-alone redistribution) | not testable now | later, as an AA option inside our own D3D11/12 renderer |
| **DLSS Frame Generation / MFG** | yes | **D3D12 only**, Reflex mandatory, HUD-less colour + UI buffers, motion vectors, depth | **no** | very high | smoothness only | latency + | same as above | — | not worth it for a game that already exceeds 120 fps |
| **RTX Remix** (path tracing, asset replacement) | yes | **D3D9 fixed-function** with world-space geometry and real view/projection transforms | **BLOCKED** for the original renderer: WoT's D3DDrv submits **pre-transformed (XYZRHW) vertices**, which Remix never ray-traces | very high (own D3D9 renderer, like D3D9DrvRTX for UT/Rune/Undying) | potentially the largest (path-traced lighting, PBR materials) | heavy GPU cost; DLSS/RR included | runtime zlib/MIT, toolkit Apache-2.0; bundled NVIDIA SDK binaries | static analysis of `D3DDrv.dll` (FVF `0x1C4`/`0x244`, no `SetTransform`) | separate long-term track after the D3D11 renderer; not a blocker for anything |
| **NIS / DSR / DLDSR** (driver scaling) | yes | fullscreen or desktop-resolution changes | LIKELY (any windowed/fullscreen app) | trivial | DLDSR = supersampling AA; NIS irrelevant (no upscaling needed) | DLDSR costs GPU | driver | not tested (system-wide setting) | optional for players; not a project feature |
| **Modern UE1 renderer** (our D3D11 render device) | yes | WoT engine interface (now measured) | **feasible — VERIFIED first step**: our own `WoTProbeDrv` loads, runs a full session, receives 2048 px textures | medium–high (port of dpJudas D3D11Drv, zlib) | HD textures, filtering, later bloom/HDR/normal maps | depends | zlib/MIT, clean | see `HD_TEXTURE_SUPPORT.md` | **priority graphics track** |

## Bottom line

1. The best investment is **our own D3D11 render device** (lifts the 256 cap — VERIFIED that the
   engine delivers full-size textures to a render device — and is the only place where DLSS-SR/DLAA,
   better lighting and VFX can live). See `MODERN_RENDERERS.md`.
2. **Smooth Motion** is the only NVIDIA feature usable without engine work; it needs one manual
   test by the owner (procedure in `DLSS_FRAME_GENERATION.md`). Low priority.
3. **DLSS-FG** and **RTX Remix** are not reachable through the original renderer; Remix needs a
   dedicated D3D9 render device and is a long-term option.
