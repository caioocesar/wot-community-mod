# Milestone 4.6 results - mouse in every menu, the Light Orb as a globe, the weaves re-woven, AssetPipeline strands

Date: 2026-10-22. Everything below ran in the isolated working copy on the invisible desktop (WoTD3D11Drv,
1920x1080 unless stated), multiplayer on loopback only. States: IMPLEMENTED / RUNTIME_VALIDATED /
PERFORMANCE_VALIDATED / PARTIAL / BLOCKED / PENDING_OWNER_REVIEW. **Nothing is ART_APPROVED.** Captures:
AssetPipeline dashboard, gallery **wot-m4.6**. Checklist: `docs/reviews/M4.6_OWNER_REVIEW.md`. ADR-055..060.

| Track | State |
|---|---|
| A mouse navigation | RUNTIME_VALIDATED (36/36 at 3 resolutions, WinDrv messages at 125 % DPI, lobby/results by mouse); real desktop (cursor visibility, Alt+Tab, fullscreen) PENDING_OWNER_REVIEW |
| B Light Orb | RUNTIME_VALIDATED, light measured (+25 % on the stone); PENDING_OWNER_REVIEW |
| C One Power VFX | RUNTIME_VALIDATED (every weave, saidin/saidar, first/third person, new vs M4.5); PENDING_OWNER_REVIEW |
| D AssetPipeline + advanced rendering | strands: RUNTIME_VALIDATED + PERFORMANCE_VALIDATED (AssetPipeline export consumed through a pinned delivery); soft particles RUNTIME_VALIDATED; distortion not implemented |
| E environment | PARTIAL: east quarter scouted, seven materials added (small share there); the quarter's visible gain over 1999 comes mostly from the earlier sets |
| Lighting regression | RUNTIME_VALIDATED (M4.5 values kept; two single-shot outliers explained) |
| Multiplayer | see below (loopback only, LAN not tested) |

## A - mouse (`docs/research/MOUSE_UI.md`, ADR-055)

`WoTCoop.CoopConsole` over every menu (original and co-op): hover selects, click = Enter or value step, right click
= back, wheel; hit boxes from the menus' own per-entry layout. Windows cursor windowed, drawn cursor in fullscreen;
camera never turns in a menu; the click that closes a menu never casts. `M46MouseTest` 36/36 at 1280x720, 1920x1080,
2560x1440; real `WM_MOUSEMOVE`/`WM_LBUTTONDOWN` (125 % DPI mapping through WinDrv) hover + click; `lobbysolo` clicks
the lobby (source, ready, waves 5 -> 1, start) and the results (fight again, return to the lobby). The original
`menuOptions.DrawValues` "Accessed None" spam is pre-existing (same with the mouse layer off).

## B - Light Orb (`docs/research/LIGHT_ORB_SPEC.md`, ADR-056)

A globe (true-colour 512 px, sphere shading kept), threads only while forming, no rays/arcs/trail/bursts,
contraction on dissipation; light 2.0 / 145 / 1200 (was 1.5 / 130 / 1000). Same corridor pose, per Source:
orb light alone on the stone +25 % (saidin 54.1 -> 67.4, saidar 56.9 -> 71.8); visible gain over no orb 19.5 -> 26.7
and 19.3 -> 27.1 luma (+37..40 %). Gameplay unchanged.

## C/D - the weaves and the woven strands (`docs/research/WOVEN_STRANDS.md`, ADR-057..060)

Diagnosis: M4.5 forms were small, brief, low-right sprites; five weaves still M4; saidin's arcs read as lightning.
Now: GPU ribbons in WoTD3D11Drv from 16 AssetPipeline strand sets (`assetpipeline.strand_set/1`, delivered by
`asset-cli integrate` int_4a8f12ca9395, sha256-pinned, read in place); every weave has its own woven shape
(braid + helix trail, lattice, ground threads, coil, sigil, threads in the flame, link braid, orb formation);
saidin smooth warm threads instead of arcs. First-person formation 22 units ahead, below the crosshair; end-on
helices replaced by a knot in first person. Captures: `weaves_m46.py` (saidin/saidar x new/M4.5, 29 tagged moments
each, real combat). Soft particles: fixed sprite half sunk into the floor - hard cut off, smooth fade on.
Distortion: investigated, not implemented (needs a mid-frame scene-colour copy; proposed for M4.7).

## E - environment (`experiments/M4.6/remaster_m46.py`)

East quarter of Arena_05 (cameras from the map's navigation points): its walls and floors mostly use the earlier
sets already (+49..167 % local detail over the original look); seven originals still visible there were remastered
(street walls, paving, the M3.2 street, planter sand, window and arch stone; DDS-cached) - +0..3 % over M4.5 on these
views. Honest reading: the observable improvement of this area comes from the remaster as a whole, not from M4.6's set.

## Lighting regression (`lighting_m46.py`)

Same rig as M4.5: median ratios of the same surfaces 0.985-1.010 (original renderer 0.986-1.000); one capture per run
differed locally with an unchanged mean (a texture still streaming in, as M4.5 recorded) - the repeat run gives the
M4.5 values in that pose (passage: 1.1-1.4 % of pixels > 25 % off). Soft particles and strands off: identical.

## Performance (`perf_m46.py`, solo real combat, no screenshots)

| Run | fps | p50/p95/p99 | max | CPU-busy p99 | strands (max inst./ribbons/vertices) | strand CPU |
|---|---|---|---|---|---|---|
| 1280x720 | 119.7 | 8.3/8.3/8.8 ms | 35.7 ms | 6.7 ms | 5 / 23 / 10098 | 0.057 ms |
| 1920x1080 | 120.0 | 8.3/8.3/8.4 ms | 19.1 ms | 5.7 ms | 5 / 23 / 10098 | 0.036 ms |
| 2560x1440 | 119.8 | 8.3/8.3/8.6 ms | 44.7 ms (2 frames > 40 ms: one texture-upload burst at the first spawn) | 5.0 ms | 3 / 19 / 7866 | 0.055 ms |
| 1920x1080, strands + soft particles off | 120.0 | 8.3/8.3/8.3 ms | 22.7 ms | 3.5 ms | - | - |

M4.5 reference (1080p): 120.0 fps, p99 8.3 ms, max 16.2 ms. The 120 fps cap holds at every resolution; the
new look adds ~2 ms CPU-busy at p99 (script effects + render-target switches), well inside the 8.3 ms frame.
GPU-span timings are not reported by this build's exit line (GPU timestamps were not sampled in these runs).

## Multiplayer regression (`mp_m46.py`, dedicated server + 4 loopback clients, the M4.5 campaign)

weaves, combat, respawn, circlecombat, range-noanswer-P4, waves, defeat, circle-decline-P4, vfx, vfx2, lobby, orb,
m45mp: **every server exit 0, 0 script errors on servers and all 52 clients**. Every client drew woven strands in
every scenario where weaves are cast (respawn/defeat/lobby cast none; m45mp's P4 only uses a ter'angreal) - the
strands of the other players' weaves are spawned locally from replicated state; nothing new crosses the network.
Orb: 7 orbs, 7 clean ends. lobby: clients 1 and 3 end by the harness timeout, as in M4.4/M4.5 (they stay in the
lobby) - not a regression. **LAN: not tested** (no second machine).
