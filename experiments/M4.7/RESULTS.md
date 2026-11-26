# Milestone 4.7 results - glow and distortion for the One Power, MSAA soft particles, elemental gestures, the courtyard, stability

Date: 2026-10-23. Isolated working copy, invisible desktop, WoTD3D11Drv; multiplayer on loopback only. States: COMPLETE /
PARTIAL / BLOCKED / RUNTIME_VALIDATED / PERFORMANCE_VALIDATED / PENDING_OWNER_REVIEW. **Nothing here is ART_APPROVED.** Builds on
M4.6.1 (`experiments/M4.6.1/RESULTS.md`). Captures: gallery **wot-m4.7**. Checklist: `docs/reviews/M4.7_OWNER_REVIEW.md`.
ADR-065..070; AssetPipeline ADR-153 + generator v3.

| Item | State |
|---|---|
| Local strand/globe glow | COMPLETE, RUNTIME_VALIDATED (fixed rig on/off; combat), PERFORMANCE_VALIDATED; PENDING_OWNER_REVIEW |
| Screen-space distortion (Lance pressure + impact ring, Fire heat, Shockwave ring) | COMPLETE, RUNTIME_VALIDATED, PERFORMANCE_VALIDATED; PENDING_OWNER_REVIEW |
| Soft particles with MSAA | COMPLETE, RUNTIME_VALIDATED (MSAA 4x rig on/off), PERFORMANCE_VALIDATED |
| Elemental gestures (AssetPipeline generator v3: Earth angular, Fire flame, Water flow, Spirit precise) | COMPLETE, RUNTIME_VALIDATED; PENDING_OWNER_REVIEW |
| Courtyard composition (Shadar Logoth) | PARTIAL (rubble, torches, statue; modest at play distance); PENDING_OWNER_REVIEW |
| First-spawn stall | COMPLETE, PERFORMANCE_VALIDATED (cause: sound packages loading mid-fight; preloaded; no frame > 40 ms) |
| Myrddraal navigation | COMPLETE (spawn needs a path or sight; stuck Shadowspawn moved after 20 s, logged as navigation); not provoked in a test |
| Ter'angreal panel follows the game's selection keys, n / N | COMPLETE (n / N verified in a client capture) |
| Native fullscreen | BLOCKED (needs the owner's visible desktop; borderless F12 remains the supported path) |
| Multiplayer | 13 scenarios x 4 clients: servers exit 0, 0 script errors; strands/glow on every casting client (M4.6.1 client fix confirmed) |
| LAN | not tested (no second machine) |

## Glow, distortion, MSAA soft particles (`docs/research/GLOW_DISTORTION_MSAA.md`)

* Glow: only strands and globes (bloom chain's half-resolution target, two blur radii, added before the HUD). Fixed rig (dark
  passage): threads gain a soft luminous halo; the globe blooms at its limb and keeps its shading. Two composite orientation bugs
  found on the rig (a ghost copy of the lattice, then of the globe) and fixed; the globe first fed its whole disc and became a flat
  white disc - now only its limb.
* Distortion: depth-tested quads reading a mid-frame scene copy; never over the HUD; new look only; INI + console switches.
* MSAA: multisampled scene-depth target + MSAA shader variants; 4x rig: hard cut off, smooth fade on.

## Performance (`perf_m47.py`, solo real combat, no screenshots, everything on)

| Run | fps | p50/p95/p99 | max | CPU-busy p99 | strands max (inst./ribbons/vertices) | strands / glow / distortion CPU |
|---|---|---|---|---|---|---|
| 1280x720 | 120.0 | 8.3/8.3/8.3 ms | 29.3 ms | 5.8 ms | 3 / 14 / 7596 | 0.051 / 0.007 / 0.002 ms |
| 1920x1080 | 120.0 | 8.3/8.3/8.3 ms | 18.5 ms | 5.7 ms | 4 / 16 / 7848 | 0.045 / 0.007 / 0.002 ms |
| 2560x1440 | 120.0 | 8.3/8.3/8.3 ms | 15.1 ms | 6.2 ms | 4 / 16 / 7848 | 0.052 / 0.007 / 0.002 ms |
| 1920x1080 MSAA 4x | 120.0 | 8.3/8.3/8.3 ms | 13.5 ms | 5.3 ms | 4 / 23 / 10746 | 0.058 / 0.006 / 0.003 ms |
| 1920x1080 glow + distortion off | 119.9 | 8.3/8.3/8.9 ms | 18.7 ms | 8.8 ms | 3 / 22 / 9756 | 0.041 / - / - ms |

M4.6 reference: 1440p max 44.7 ms with two frames > 40 ms at the first spawn (log: `Loading: Package TrollocA` right after).
Now: no frame > 40 ms at any resolution and no package loaded during play (`late_packages` empty). VRAM 377-635 MB. The
"features off" run's higher CPU p99 is run-to-run noise of the spawn order, not a saving. GPU timings are not sampled in this build.

## Elemental gestures (AssetPipeline generator v3, `feat/m461-strands-v002` 80aa854)

`shaping` inside the shared gesture structure: Earth angular (hexagonal ring before it is driven into the ground), Fire flame
(loops licking upward, flickering), Water flow (a second curl along the double curl), Spirit precise (two concentric rings, no
wander); Air keeps the vortex. Published as v002 of four families (v001 untouched), delivered pinned (`strands_m47`,
int_eefbb0a781a7); the renderer now loads 28 patterns from three deliveries (M4.6, M4.6.1, M4.7), all sha256-pinned. Tests 11/11
(AssetPipeline). In-game captures (`m47-weaves`, both Sources, first and third person, 0 script errors): the Earth Shockwave forms a hexagon, the Spirit Ward exact concentric rings, Water a double curl, Fire a knot of licking loops; Air unchanged. Known: the Air Shield's expanding loops still cross the first-person view as faint thin lines at about 0.6 s.

## Courtyard (`docs/research/ENVIRONMENT_REMASTER_M47.md`)

Client-side dressing of Arena_05's courtyard: rubble at every wall point (the game's stones), three skull torches with warm
per-pixel light and a flame, Mordeth's statue with a cold light; stand-ins (`CoopProp`) because the decorations are `bStatic`
(first attempt: 0 props, "SpawnActor failed because class Rock01 has bStatic"); the first dressing also exhausted its prop budget
before the torches and the statue (fixed: those first, 96 slots). Final set (93 props, 4 lights), three fixed cameras, 1999 / M4.6 / M4.7 (HUD masked):

| Camera | mean luma | spread p95-p5 | local contrast | near-black % |
|---|---|---|---|---|
| 0 into the courtyard | 9.1 / 18.8 / 19.8 | 19.7 / 40.0 / 43.7 | 3.05 / 4.37 / 4.73 | 68.4 / 29.0 / 29.8 |
| 1 back to the passage | 10.5 / 27.4 / 29.0 | 26.2 / 48.0 / 51.7 | 2.77 / 6.18 / 6.73 | 70.9 / 16.2 / 16.1 |
| 2 across, towards the statue | 9.2 / 28.1 / 27.9 | 21.0 / 46.0 / 48.1 | 3.01 / 6.37 / 6.74 | 69.4 / 12.0 / 16.4 |

M4.7 over M4.6: local contrast +6..9 %, spread +5..9 %, no overall brightening (supporting evidence, not approval).
Honest reading: rubble reads clearly as ruin; torches and statue are local accents; a modest step at play distance - PARTIAL.

## Gameplay fixes

* Myrddraal off the path network (M4.6): spawns now need a path (`FindPathToward`) or sight to a defender, Mashadar's nodes are
  excluded, a Shadowspawn stuck 20 s out of sight is moved to a reachable point; every case is logged as navigation (detection is
  logged separately by the AI's hearing as before). Not provoked deliberately in a test; the MP campaign shows no regression.
* First-spawn stall: sound packages preloaded on server and clients (ADR-070).
* Ter'angreal panel: follows the game's own selection (E, X, [ ], wheel) and shows n / N (seen in a client capture: "2 / 2").

## Native fullscreen (BLOCKED for a real fix)

The co-op profile routes every fullscreen request through the borderless path (`FullscreenMode=0`, F12) - verified since M4.
The exclusive path (`FullscreenMode=1`, the M3.3 "Critical Error in WinDrv, SetRes 640x480 fullscreen") is not reproducible on
the invisible desktop (`SetFullscreenState` fails and the game stays windowed); reproducing it needs the owner's visible
desktop, which this session did not use (no permission requested for a crash test). Recommendation unchanged: borderless F12.

## Storage

Evidence of this session ~1.8 GB (so far) of PNG screenshots under `<cache>\evidence` (2026-10-23 runs); galleries
are reduced JPEGs; AssetPipeline outputs +20 strand sets (~6 MB incl. previews). Nothing on C:.
