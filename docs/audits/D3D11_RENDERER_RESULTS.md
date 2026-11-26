# D3D11 renderer (WoTD3D11Drv) — audit against the Milestone 2 criteria (2026-10-14)

Full measurements, evidence folders and bring-up history: `experiments/M2-renderer/RESULTS.md`.
Source and licences: `native/wotd3d11drv/README.md`. Decisions: ADR-015 … ADR-017.

M3 follow-up (2026-10-14): `experiments/M3-retexturing/RESULTS.md` records actual Shadar
Logoth surface overrides, observed floor/panel mips, source/A2 1080p/1440p and short memory
checks, with opt-in timestamp/mip diagnostics (ADR-021). It does not revalidate the complete
M2 feature matrix below or imply artistic approval.

All results: working copy, invisible desktop, RTX 5060 Ti; "offline tested" does not apply —
every item below was **observed in the running game** unless labelled otherwise.

## Completion criteria (renderer track)

| Criterion | Result | Label |
|---|---|---|
| Actual geometry renders | BSP world, lightmaps, meshes, sky on 9 fixed viewpoints, identical framing to D3DDrv | VERIFIED |
| HUD renders correctly | icons, health, messages, co-op overlay text | VERIFIED |
| Original textures display correctly | palette colours, orientation, filtering, mip selection identical to D3DDrv | VERIFIED |
| Lighting | matches the original D3DDrv after switching to 1× lightmap modulation: mean abs. error 2.9 / 3.8 (SoftDrv vs D3DDrv: 5.2 / 5.9) | VERIFIED (metric) |
| Particles | WoT's ParticleSystems effects (smoke, flame, sparks, blood, fireworks, splash) | VERIFIED |
| Multiplayer remains stable | 20 dedicated-server sessions, 66 D3D11 client processes, all exit code 0; 4 simultaneous clients at 103–106 fps (netspeed 10000) | VERIFIED (loopback only) |
| At least one HD texture beyond 256×256 renders | **2048×2048 mip0 on screen** (also 512, 1024), original D3DDrv capped at 256 on the same probe | VERIFIED |
| In-game screenshots demonstrate correctness | `evidence\m2-a1-compare-*.png`, `m2-a1-fx2-*.png`, `m2-a2-orient.png` (side by side with D3DDrv/SoftDrv) | VERIFIED |

## Phase status

| Phase | Status |
|---|---|
| A1 correctness | **Done for everything observable**; Mashadar not observed (could not be triggered — UNKNOWN); small differences: screen flash ~2× stronger, blood decal fainter, detail textures drawn (original ini has them off) |
| A2 HD textures | **Done**: 256/512/1024/2048 mip0, caching, palette, orientation, filtering, memory (74.6 MB with a 2048 texture), 1080p; MP clients run the same device |
| A3 improvements | **One improvement shipped**: true-colour `HDTextures` overrides (RGBA8, gamma-correct mips) — the delivery path HD/AI art needs because packages are always 8-bit paletted. Upstream Bloom/HDR/MSAA exist but are unvalidated and off. Normal/roughness/PBR lighting not implemented (no justification before approved HD art; needs engine data the interface does not provide) |

## Risks and open items

- Engine ABI facts still unidentified: 16 extra bytes of WoT's `URenderDevice`; PolyFlags bits 14
  and 24 on meshes/tiles (no visible effect with them ignored).
- Not tested: fullscreen/alt-tab, run-time resolution change, AMD/Intel GPUs, real network,
  Windows versions other than 11 Pro 26300, long sessions (> 90 s).
- The device must keep a frame cap ≤ 200 (engine clock bug; uncapped = ~900 fps device side).
- Network clients are capped by the engine at netspeed/64 fps: `netspeed ≥ 7680` is needed for the
  120 cap (tests used `ConfiguredInternetSpeed=10000`; WoT's default 2600 gives 40 fps).
- Redistribution: the DLL is built against Epic's 226 headers (non-commercial terms) — fine for a
  free mod; legal review before sharing (`docs/LEGAL_CONSIDERATIONS.md`).
