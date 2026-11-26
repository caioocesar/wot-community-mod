# B — HD textures and renderer prototype (Milestone 1, 2026-10-13)

Full write-up: `docs/audits/HD_TEXTURE_SUPPORT.md`.

| Part | Status | Evidence (<cache>\evidence\) |
|---|---|---|
| Root cause of the 256 cap (`MAX_TEX_SIZE` in D3DDrv) | VERIFIED (static) | private disassembly scan |
| OpenGlDrv + `wotgl32` shim (`profiles/ogl-shim*.json`) | EXECUTED-PASS technically (1024 px), visually rejected | `*-b-mipprobe-ogl-*`, `*-b-bench-ogl-shim`, `*-b-cmp-*`, `b-renderer-compare-t3.png` |
| B2 step 1 — own render device `WoTProbeDrv` (`profiles/probedrv.json`) | EXECUTED-PASS (loads, full session, 2048 px textures delivered, FTextureInfo layout 100 %) | `*-b2-probedrv10`, `workcopy\System\WoTProbeDrv.log` |
| B2 steps 2–7 (geometry, HUD, textures, lights, particles, MP on a real renderer) | NOT STARTED — Milestone 2 | — |
| B3 — one Shadar Logoth material (`packages/WoTModB3`) | EXECUTED (conversion metrics + in-game comparison); candidate is a technical stand-in, not art | `*-b3-*`, `b3-compare-grid.png`, `private\b3\metrics.json` |
