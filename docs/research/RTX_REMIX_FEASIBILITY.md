# NVIDIA RTX Remix — feasibility for Wheel of Time (2026-10-13)

Status: **BLOCKED for the original renderer** (technical reason below); **LIKELY feasible only
through a new D3D9 render device of our own** — a long-term track, not started. Nothing was
downloaded or installed; the validated dgVoodoo configuration was not touched.
Full notes and sources: `notes/rtx-remix-research.md`.

## What Remix supports (VERIFIED, official docs and runtime source)

| Item | Fact |
|---|---|
| Current release | remix-1.5.2 (Runtime/Toolkit 1.5), 2026-06-16 |
| APIs | **Direct3D 9 fixed-function**; D3D8 through a bundled d3d8to9; only very simple vertex shaders (experimental). **No D3D7, no D3D10+** |
| 32-bit games | yes, through the x86 → x64 bridge (now inside `dxvk-remix/bridge`) |
| GPU | any RTX; RTX 4070 recommended — the RTX 5060 Ti 16 GB here qualifies |
| Licences | runtime zlib + MIT, bridge MIT, toolkit Apache-2.0; packaged NVIDIA SDK binaries not reviewed |
| Pre-transformed vertices (`XYZRHW`) | **never ray traced** — skipped or treated as UI (`TODO(REMIX-760)` in `d3d9_rtx.cpp`) |
| Asset replacement | hashes of positions/indices/descriptors: geometry rebuilt in camera space each frame cannot be replaced; skinned meshes cannot be replaced |
| Camera | needs real view/projection transforms to find the camera |

## Why the original path cannot work

`Direct3D 7 → dgVoodoo2 → D3D11/12 → Remix`: impossible — dgVoodoo outputs D3D11/12, Remix only
hooks D3D9 (VERIFIED API mismatch).

`Direct3D 7 → dxwrapper (Dd7to9) → D3D9 → Remix`: dxwrapper does convert D3D1–7 to D3D9
(Deus Ex and Unreal Gold run rasterised that way), **but WoT's `D3DDrv.dll` creates its vertex
buffers with FVF `0x1C4` (XYZRHW | DIFFUSE | SPECULAR | TEX1) and `0x244` (XYZRHW | DIFFUSE |
TEX2) and never calls `SetTransform`** (static analysis of our working-copy DLL: the two FVF
constants are the only ones written into vertex-buffer descriptors; no transform-state strings).
UE1 transforms and projects on the CPU and submits screen-space vertices. Remix would show the
game with no ray tracing at best (everything classified as UI/skipped). This is the same reason
every UE1 Remix project wrote a new renderer.

Label: **BLOCKED** (static evidence; a 1-hour runtime smoke test with dxwrapper + Remix would only
confirm "Skipped drawcall, using pre-transformed vertices" — not worth installing a wrapper chain
blindly, per the brief).

## The path that works for other UE1 games (VERIFIED precedents)

- **D3D9DrvRTX** (James Horsley / mmdanggg2, v1.10.0, 2025-11-15): UT99, Unreal 226/227, Deus Ex,
  **Rune, Undying, Klingon Honor Guard**, Nerf, HP1/HP2. Submits **world-space BSP** batched per
  zone/texture, `D3DTS_VIEW` from `Frame->Coords`, real perspective projection, per-actor
  `D3DTS_WORLD`, map lights through `SetLight`, sky-zone handling, stable stand-in textures for
  procedural textures. **No licence file → reference only, not reusable code.**
- **Deus Ex Echelon Renderer** (Onno Jongbloed, MIT, beta): same approach, Deus Ex only.
- No Wheel of Time + Remix attempt was found.

WoT's engine interface is Unreal-226-shaped (VERIFIED: vtable order and `FTextureInfo` layout,
`../audits/HD_TEXTURE_SUPPORT.md`) — the same family D3D9DrvRTX already targets. That makes a
WoT Remix renderer **LIKELY technically feasible**.

## Proof-of-concept design (not executed — isolated, reversible)

Prerequisite: the D3D11 renderer work (it produces the same world-space batching code).

1. New render device `WoTRemixDrv` (D3D9 fixed function, 32-bit, original MIT code), built on
   the measured WoT interface (`native/wotprobedrv` shows how a device is registered and
   driven) — not on D3D9DrvRTX's unlicensed source.
2. Profile `experiments/A-nvidia/profiles/remix-poc.json` in a **separate working copy**
   (`<cache>\workcopy-remix\`), so the validated dgVoodoo copy is never
   touched; rollback = delete that copy.
3. Remix runtime from the official GitHub release only, vetted per ADR-010.
4. Acceptance in `Arena_05`: the Remix overlay finds the camera; BSP stays stable (hashes do not
   change while moving); one floor material replaced; path-traced lighting from two map lights;
   frame time measured with the 120 fps cap. Screenshots vs dgVoodoo D3D11 at the same camera.

| Criterion | Estimate |
|---|---|
| Effort | weeks (renderer + Remix tuning + asset authoring) |
| Visual gain | potentially the largest of all options (path tracing, PBR) — but every material and light needs authoring, or the result looks worse than the hand-lit original |
| Performance | heavy; DLSS/RR inside Remix compensate on RTX 40/50 |
| Risks | WoT-specific effects (particles, coronas, fog), animated characters not replaceable, Remix compatibility churn |

**Recommendation:** keep RTX Remix as a later, optional track after the D3D11 renderer exists;
do not let it block gameplay or the HD-texture renderer.
