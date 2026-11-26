# Milestone 0.5 — Controlled proof of concept — results

Date: 2026-10-13. All runs in the isolated working copy
`<cache>\workcopy` (276/276 files SHA-256-identical to the original
before any change); the original `<game-dir>` was never written to or executed.
Evidence (logs, screenshots, `session.json`) lives in `<cache>\evidence\`
and is summarised per experiment in `experiments/<X>/RESULTS.md`. Our UnrealScript sources are
in `experiments/packages/` (original work; header enforced by the commit guard).

## Status per experiment

| Exp. | Goal | Status | Key evidence |
|---|---|---|---|
| B0 | Compile + load + execute our own UnrealScript | **EXECUTED-PASS** | `UCC make` → `Success - 0 error(s)`; `WoT.exe` ran our game type, our HUD message on screen, our code took the screenshot and quit |
| A | Texture replacement, formats, resolution, palette | **EXECUTED-PASS** (limits found) | 11 Arena_05 floor textures replaced in place and seen in game; imports to 2048 px; mip-probe: SoftDrv uses 2048, **D3DDrv caps at 256** |
| C | Server + clients on Arena_05, replication, 4 players | **EXECUTED-PASS** (loopback) | dedicated and listen servers; `humans=4` with all four classes; RPCs both ways; mutators active |
| D | Server-side enemy waves in MP | **EXECUTED-PASS** | 12–20 AI Trollocs spawned in waves, hunted and killed players; client spawn requests rejected; damage/kills replicated |
| E | New weave | **EXECUTED-PASS** (standalone + MP) | new launcher + projectile classes; 25 damage/hit, kill credited with `Axxxx`; charges 5→1 with cooldown; projectile replicated to the client |
| F | Renderers (original D3D, dgVoodoo2 D3D11/D3D12, darknovismc DX11) | **EXECUTED** for D3D + dgVoodoo2 D3D11/D3D12; **darknovismc DX11 BLOCKED** (acquisition) | matrix in `experiments/F-renderers/RESULTS.md`: dgVoodoo2 D3D11/12 work (also headless, MP, up to 4K, AF/MSAA); 256 px cap persists (it is in `D3DDrv`); game runs too fast above 200 fps → frame limiter fixes it |

## Answers to the owner's questions

1. **What worked**: B0, A, C, D, E — all with in-game logs and screenshots.
2. **What failed / blocked and why**:
   - F (darknovismc DX11 only): official sources (ModDB, PCGamingWiki) block automated access and GamePressure's download does not fire for automated browsers; no licence/source/checksum. dgVoodoo2 D3D11/D3D12 were tested successfully instead.
   - OpenGlDrv crashes at startup on this system (`0xC0000005`).
   - GlideDrv did not draw our sprite boards (cause UNKNOWN; world textures did draw).
   - D3DDrv needs fullscreen (solved with the GOG wrapper's `display=windowed` in the copy).
   - Not tested: two physical PCs over LAN/Internet, firewall/NAT, master-server listing.
3. **New classes and weaves**: **yes**. New game types, replicated actors, a wave director and a
   new weave (`ProjectileLauncher` + projectile subclasses) compile with the shipped `UCC`,
   load from new packages, run in single player and multiplayer, without touching original classes.
4. **Multiplayer for our co-op mode**: **yes, on loopback**. Dedicated (`UCC server`) and listen
   servers, 4 simultaneous players, our game type, server-authoritative spawning and damage,
   replication to clients. Remaining risks: real-network conditions, discovery (GameSpy dead),
   respawn/spectate rules, NPC count vs bandwidth.
5. **Modify textures**: **yes** — in-place replacement of existing textures in a package copy,
   and new textures through compile-time import.
6. **Graphics limits identified**:
   - 8-bit palettized textures only (24-bit sources are quantized to 256 colours).
   - The GOG build's hardware renderer (UT-derived D3DDrv via the GOG DX1–7 wrapper) shows
     **at most 256×256**, although the engine and software renderer handle 2048×2048.
   - Lightmaps are baked; BSP surfaces carry their own UV transforms (flips).
   - 16-bit colour by default; renderer FPS in our windowed tests: software 32 fps.
   - OpenGL renderer unusable here.
7. **What needs native (C++/DLL) work**:
   - A modern renderer (HD textures, 32-bit, shaders, PBR/normal maps, better VFX, RTX Remix
     hooks) — the stock render devices are the bottleneck.
   - Real-time relighting/dynamic day-night of BSP lightmaps.
   - Anything inside native classes (particle system internals, netcode internals).
   - **Not needed** for gameplay: game modes, waves, weaves, replication, HUD logic and linking
     are all reachable from UnrealScript (verified).
8. **Recommended next milestone**: Milestone 1 — co-op survival vertical slice in script
   (`docs/ROADMAP.md`), using the recommended renderer setup (dgVoodoo2 → D3D11 with a frame
   limiter); in parallel, vet the darknovismc DX11 renderer once the owner downloads it.

## Experiment F extension (renderers)

See `experiments/F-renderers/RESULTS.md`. Recommendation: **dgVoodoo2 v2.87.5 → D3D11**, emulated
GeForce Ti 4800 (windowed-capable), `FPSLimit` ≤ 200, 16× AF, 8× MSAA. It fixes nothing about
the 256 px texture cap or modern effects — those need a new render device.

## Tooling added

- `wotlab init|build|run|mp|renderer` — working-copy harness (guards, timeouts, evidence).
- Invisible desktop (`CreateDesktop`) for all game/server processes; `--visible` only for
  hardware-renderer checks.
- `wotlab.texswap` — in-place texture/palette replacement and mip probes.
- `wotaudit verify-copy`, `defaults` (redacted defaultproperties from a private batchexport),
  function parameter lists in `scan-scripts`.
- 41 unit tests.
