# M3.3 — renderer scalability, unified lighting, One Power visuals, co-op front end: results

Date 2026-10-15. Hardware: RTX 5060 Ti 16 GB, 120 fps cap, windowed, invisible desktop. Everything
below ran in the marked working copy (**verified in the working copy** unless labelled "offline
tested"). Original install re-verified unchanged before and after (276/276). Review gallery (local
only, never upload): `<cache>\private\m3_3\review\index.html` (20 sections).

| Track | Status |
|---|---|
| A — scalable materials | **COMPLETE**: baseline measured, light selection 4× cheaper, background loading + baked BC7/BC5 cache (no load stall left), 1/10/50/100-material stress, original path preserved |
| B — unified lighting | **COMPLETE technically**; moonlight INI option with shadow maps on world + characters, consistency demonstrated; mesh normal mapping = working prototype with documented limits. **Artistic approval pending** |
| C — One Power visuals | **COMPLETE technically** (spec, saidin/saidar auras, Air Shield with both sources, MP replication); **artistic approval pending** |
| D — co-op front end | **COMPLETE as feasibility**: integrated menu entry works end to end in game; Milestone 4 plan written |

## Track A

Design: `docs/research/RENDERER_SCALABILITY.md`. Gameplay pose, 40 s each (`profile.json`, quiet machine):

| Condition | fps | frame p99 | CPU-busy p50 / p99 | GPU span p50 / p99 | GPU memory | NM CPU / frame (light selection) |
|---|---|---|---|---|---|---|
| original (new DLL) | 119.7 | 8.6 ms | 0.9 / 2.3 ms | 0.19 / 1.10 ms | 101.2 MB | 0 |
| every BSP facet normal-mapped, **M3.2 DLL** | 119.7 | 8.3 | — | — | 101.1 | **0.886 ms** |
| every BSP facet normal-mapped, **new DLL** | 119.7 | 8.3 | 1.1 / 2.1 | 0.22 / 0.69 | 101.9 | **0.223 ms** (0.072) |
| C2 review config (M3.2 fill) | 119.7 | 8.3 | 0.8 / 1.8 | 0.23 / 0.63 | 142.9 | 0.009 ms |
| moonlight (BSP + meshes + shadow maps) | 119.6 | 8.3 | 1.3 / 2.1 | 0.32 / 0.77 | 164.6 | 0 (mesh light 0.18 ms) |
| all-BSP NM + moonlight | 119.5 | 8.3 | 1.8 / 2.6 | 0.34 / 0.71 | 169.6 | 0.317 ms (0.106) |

* Light-cache A/B (`light-cache-ab.json`): cached vs direct evaluation within 1/255 on every static
  view (differences only on animated actors); 99 % hit rate after the first frames.
* Remaining once-per-run 120–175 ms frame in every condition (also the original): the `shot`
  console command (synchronous screenshot + BMP write), ~16 frames before exit — this also
  explains the "unexplained" 154–184 / 342 ms outliers of M3.1/M3.2.

**Loading (A3)**, C2 albedo + normal map 2048², two runs each (`loading.json`):

| Path | albedo | normal map | worst frame at load |
|---|---|---|---|
| M3.2 DLL (PNG, sync) | decode 105–109 + mips 68–73 + create 9–10 ms | 142–156 ms | **342 ms** |
| PNG, synchronous (new) | decode 109–113 + mips 71–74 + create 9 ms | decode 92–96 + mips 44–47 + create 5–7 ms | **349–351 ms** |
| PNG, background | same work on the worker | same | none above the screenshot frame (create 8–16 ms in the frame) |
| DDS BC7+BC5, synchronous | read 1.7–1.8 + create 5–7 ms | read 2.0–2.4 + create 3.1–3.3 ms | none (load 5–6 ms total) |
| DDS BC7+BC5, background | read 1.8–2.3 + create 3.4–4.2 ms | read 2.0–2.8 + create 0.7–3.1 ms | none; ready 12–14 ms after first use |

GPU memory with the C2 material: RGBA8 141.8–147.7 MB vs BC7+BC5 110.0–111.6 MB.

**Stress (A4)**, `WOT_NM_STRESS=1`, N synthetic 2048² materials drawn side by side (`stress.json`):

| N | fps | p99 | CPU-busy p99 | GPU p50 / p99 | GPU memory | NM CPU | worst frame |
|---|---|---|---|---|---|---|---|
| 0 (baseline) | 119.6 | 8.3 | 1.8 | 0.20 / 0.73 | 99.7 MB | 0 | screenshot |
| 1 (BC5) | 119.4 | 8.3 | 2.0 | 0.22 / 0.64 | 104.9 | 0.227 ms | screenshot |
| 10 (BC5) | 119.5 | 8.3 | 2.4 | 0.26 / 0.80 | 153.9 | 0.233 | screenshot |
| 50 (BC5) | 119.6 | 8.3 | 2.3 | 0.26 / 0.68 | 364.5 | 0.276 | screenshot |
| 100 (BC5) | 119.7 | 8.3 | 2.6 | 0.27 / 0.81 | 608.4 | 0.223 | screenshot |
| 100, PNG, background | 119.6 | 8.3 | 6.7 | 0.25 / 0.64 | 2131.8 | 0.221 | screenshot |
| 100, PNG, synchronous | 114.7 | 8.3 | 2.5 | 0.29 / 0.81 | 2002.9 | 0.284 | **908 ms** at start (8 spikes) |
| 100 + 28 HD albedo (BC7) | 119.7 | 8.3 | 2.8 | 0.29 / 0.83 | 631.4 | 0.235 | screenshot |
| 100 + 28 HD albedo + moonlight | 119.7 | 8.3 | 2.5 | 0.41 / 0.77 | 691.2 | 0.220 | screenshot |

Stable in every condition (all runs exit 0). Arena_05 has only 28 distinct BSP textures, hence the
per-facet stress assignment; 100 descriptors use 100 separate files and GPU textures.

Regression: no descriptor = M3.2 DLL on static views (identical; animated actors only);
C2 config new vs M3.2 within 1/255 (`regression.json`); `NormalMapping=False` now really disables
the path (0 facets, `normalmapping-switch.json`).

## Track B

Design + results: `docs/research/UNIFIED_LIGHTING.md`. Summary (`b4-consistency.json`, identical
cameras, frozen Trolloc / Myrddraal / Forsaken / Sister / Warder):

| View | original | moon BSP only | moon BSP + characters | M3.2 unshadowed fill |
|---|---|---|---|---|
| courtyard wide | 12.36 | 15.54 | 15.56 | 16.42 |
| courtyard close | 10.84 | 13.26 | 13.46 | 13.81 |
| covered passage, top (indoor) | 14.17 | 14.17 | 14.17 | **18.10** |

Character pixels in the moonlit courtyard: 13.3 → 15.0 (wide), 11.7 → 13.4 (close), same proportion
as the floor. Mesh normal mapping (`b3-meshnm.json`): prototype works with a diagnostic map on the
Trolloc skin (consistent on mirrored halves; per-triangle tangent discontinuities; UV-island cuts);
off by default. Found and fixed: config booleans could never be switched off (engine bit masks,
ADR-027) and the engine wrote them back as False after the first fix — both resolved and verified.

## Track C

Spec + results: `docs/research/ONE_POWER_VISUAL_IDENTITY.md` (`c-vfx.json`, `c-colour.json`).
Saidin ≈ 4750 K warm white + turbulent crackle; saidar ≈ 6300 K neutral white + smooth spirals; Air
as a pale secondary layer. Distinct in time-lapse; saidin adds Δ(R−B) ≈ +0.07–0.08 over saidar on the
same model; no clipped pixels. First version (sphere-like core glow) rejected in self-review and
replaced. Multiplayer `vfx` scenario: every client spawned all 4 auras and both shields.

## Track D

`docs/research/COOP_FRONTEND_FEASIBILITY.md`: "Cooperative Survival" appears in the original main
menu (original font/layout), opens the original arena server screen with `GameClass = CoopGame`,
and the original `StartMap` launches a co-op session. `MenuHUD` ignores `MainMenuType` (measured);
the replacement happens in `CoopMenuHUD.CreateMenu`. Milestone 4 plan in the same document.

## Multiplayer regression (dedicated server + 4 loopback clients, all on the M3.3 renderer)

`mp-campaign.json`, evidence `evidence\*m33-mp-*`; every server ready, every process exit 0, no
script errors in any log.

| Scenario | Observed |
|---|---|
| weaves | Victory (2 waves), 27 hits on real enemies, 8 kills, Air Shield absorbed 28 damage, binds applied |
| combat | 31 real hits, 4 kills incl. a Myrddraal by a client lance; wave 2 in progress at the 80 s limit |
| respawn | refused during waves ("until the respite"), restarts outside waves, Victory |
| circlecombat | circle formed, circle lance 45/60 dmg, lead passed P1→P3, Victory |
| range-noanswer-P4 | too far to link, re-link pause, "men may not outnumber women", lead pass, invitation expiry |
| waves | Victory after 3 waves; a fallen player refused respawn during the wave |
| defeat | all four down → Defeat |
| circle-decline-P4 | full M1A timeline: P2 joins/leaves/rejoins, P4 declines, P2 disconnects on purpose (circle continues), P4 joins; first run diverged because the test helper could not place two players next to P1 (wall) → helper now tries 16 positions; re-run reproduces the timeline |
| vfx (new) | 4 auras + 2 shields replicated to all 4 clients; screenshots |

Loopback only — no LAN/Internet claim.

## Owner play session (after the report, real desktop)

Windowed 1280×720 on the owner's monitor needed `UseDirectDraw=False` (window parked off-screen
otherwise, also with SoftDrv — WinDrv on this 2-monitor/125 %-DPI setup); solo co-op on Arena_05
with moonlight: 120.0 fps, p99 8.3 ms, max 20 ms, no spikes; aura and Air Shield spawned. Starting
the front end in fullscreen crashed in WinDrv (SetRes 640×480 fullscreen) — open defect for M4.

## Storage

M3.3 evidence 0.7 GB after removing 549 BMP duplicates of PNG screenshots (M3.3 runs only);
private `m3_3` 30 MB (incl. 26 MB gallery); scratch fixtures cleaned after the run; working-copy
`HDTextures` empty; no new game copies or models.
