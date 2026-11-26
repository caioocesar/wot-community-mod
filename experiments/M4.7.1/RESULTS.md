# Milestone 4.7.1 results - organic weaving, real fire, the Fireball, hit reactions

Date: 2026-10-23. Isolated working copy, invisible desktop, WoTD3D11Drv; multiplayer on loopback only. States: COMPLETE /
PARTIAL / BLOCKED / RUNTIME_VALIDATED / PERFORMANCE_VALIDATED / PENDING_OWNER_REVIEW / LICENSING_REVIEW_REQUIRED. **Nothing here is
ART_APPROVED.** Design and details: `docs/research/ORGANIC_WEAVING_M471.md`; ADR-071..074 (AssetPipeline ADR-157, was 156). Captures:
dashboard gallery **wot-m4.7.1** (regenerated after every capture set). Checklist: `docs/reviews/M4.7.1_OWNER_REVIEW.md`.

| Item | State |
|---|---|
| AssetPipeline strand generator v4 (organic bundles, behaviours, profiles, `filaments/1`) | COMPLETE (26 sets, tests 20/20, delivery `strands_m471` int_1f92b0e6a56d); LICENSING_REVIEW_REQUIRED |
| Renderer: filaments (WOTSTRD2, instanced), Source-coloured cores | COMPLETE, RUNTIME_VALIDATED (rig A/B, combat, both Sources); PENDING_OWNER_REVIEW |
| Organic threads on every weave, aura, links, Lance tether/wake | COMPLETE, RUNTIME_VALIDATED; PENDING_OWNER_REVIEW |
| Saidin / saidar told apart (colour + motion) | COMPLETE, RUNTIME_VALIDATED (side-by-side rig, motion strip); PENDING_OWNER_REVIEW |
| Procedural flame volumes (WoTFlames, half resolution) | COMPLETE, RUNTIME_VALIDATED; PERFORMANCE: see below; PENDING_OWNER_REVIEW |
| Fire Stream rebuilt | COMPLETE, RUNTIME_VALIDATED (FP/TP, both Sources, release); PENDING_OWNER_REVIEW |
| Fireball (tap / hold, separate keys, HUD pip) | COMPLETE, RUNTIME_VALIDATED (blast hits, burning, knockback); tap feel PENDING_OWNER_REVIEW |
| Hit reactions (CoopReact) | COMPLETE, RUNTIME_VALIDATED (log + captures); feel PENDING_OWNER_REVIEW |
| Loose dots / 8-bit motes removed in the new look | COMPLETE (impact sparks, aura motes, HUD hand motes, Lance rings) |
| GPU timing of the effects pass | COMPLETE (WOT_GPU_TIMING=1: render span + effects pass) |
| Multiplayer | see below |
| LAN | not tested (no second machine) |

## Threads (`fx_m471.py rig|fx`, gallery sections 1, 5, 6)

* Fixed rig, saidin left / saidar right, same patterns: saidin warm white with a golden undertone and restless crossing loops,
  saidar neutral-cool white in a smooth ordered spiral; filaments on/off shows the density they add (each strand + 5 finer threads).
* Iterations on the way (all found in the captures): previews blown to white (soft tonemap in AssetPipeline previews); approach paths
  as straight spokes (S-bend, swirl, inward vortex); a coil as a regular lattice (per-bundle shape variety, members sharing the
  spine - a test caught them running parallel 3.6 cm apart); profiles differing too little in motion (tempo `motion_rate`, loops
  rounded to whole turns); first-person formations a white tangle (55 % in first person, intensity 1.0, filament opacity 0.38); the
  Fireball's sphere of threads read as a wire ball (now the ignite family); the core running to white erased the Sources' colours
  (now brightened in their own colour); the Lance's gesture finishing after the Lance had left (gesture x1.7 faster, a braided
  tether from the hands to the flying Lance, organic wake; the M4.6 pressure rings - bright dots along the path - dropped).
* Combat runs: both Sources, first and third person, 50 shots each, **0 script errors**; every weave drew its organic pattern
  (`filaments=6` patterns 30..55 loaded; 26 organic + 28 earlier, all from pinned deliveries).

## Fire (gallery sections 2, 3)

* Stream: turbulent orange flame with a yellow core and licks rising, cut by the floor and walls; `WOTFLAMES 0` A/B in the same run
  shows the rejected flipbook look. Release: the stream cools and collapses (`ends (the key was released)` in the log).
* Fireball: ignition threads low at the hand, a ball of fire in flight, the burst rolling and cooling; `fireball blast hit 1` in
  every run (the scripted target); burning bodies (CoopBurn) on fire hits.
* Hit reactions: Shockwave and Lance pushes logged by CoopReact (stagger and the recovery window), dust/pressure ring at the feet.

## Performance (`perf_m471.py`, solo real combat incl. Fire Stream and Fireballs, no screenshots, GPU timestamps every 10th frame)

| Run | fps | frame p95/p99 | max | GPU span p50/p99 | effects pass GPU p50/p95/p99/max | strands (ribbons incl. filaments) | flame volumes |
|---|---|---|---|---|---|---|---|
| 1280x720 (before half-res flames) | 120.0 | 8.3/8.3 ms | 19.3 ms | 2.1/5.2 ms | 0.25/2.96/3.28/4.87 ms | 306 | 5 |
| 1920x1080 | 119.9 | 8.3/8.3 ms | 53.4 ms (one frame) | 4.1/6.3 ms | 0.07/1.74/2.06/3.59 ms | 378 | 4 |
| 2560x1440 | 119.6 | 8.3/9.8 ms | 22.8 ms | 7.1/9.9 ms | 0.98/2.75/3.81/5.16 ms | 468 | 4 |
| 2560x1440, flames low (8 steps) | 120.0 | 8.3/8.3 ms | 25.7 ms | 7.1/8.5 ms | 0.26/1.53/1.82/1.98 ms | 504 | 5 |
| 2560x1440, filaments + flames off | 120.0 | 8.3/8.3 ms | 21.1 ms | 6.7/8.7 ms | 1.07/1.93/2.35/2.72 ms | 48 | - |

The first full-resolution flame march cost up to 11 ms p99 / 17 ms max of GPU at 1440p (frame p95 14.4 ms, 113.7 fps); a cheap reject
outside the flame's reach and the half-resolution march brought it to 3.8 ms p99. Filaments cost little (468 vs 48 ribbons: the
effects pass p99 3.8 vs 2.3 ms incl. flames). CPU of the strand pass 0.08-0.13 ms. VRAM 403-580 MB. Measured on the owner's RTX 5060
Ti only - not a claim for other hardware; `FlameQuality=1` and `StrandFilaments=0` are the quality steps. The one 53 ms frame at
1080p (frame 2020: 35 ms busy, 331 uploads so far, no GPU creation, no weave cast that second - Bind and Shockwave refused) is the
only frame over 40 ms in the five runs; not attributed to the new effects.

## Multiplayer

`mp_m471.py` - the 13 M4.7 scenarios, dedicated server + 4 loopback clients, M4.7.1 build (the scripted fights now pour streams
and throw Fireballs): **every server exit 0, 0 script errors on the servers and all 52 clients**, all 52 players on the co-op
classes; the organic patterns with filaments loaded on every client; strands and glow drawn on every client of every scenario that
casts (respawn/defeat/lobby cast none); in `weaves`: 10 Fireballs, 3 blasts that hit, 5 Fire Streams (one released by the key),
27 fire hits, flame volumes drawn on 3 of the 4 clients (the fourth never saw a fire volume in view). Lobby: clients 1 and 3 end by
the harness timeout as in M4.4-M4.7 (not a regression). LAN not tested.

## Storage

Evidence of this milestone ~0.9 GB of PNG screenshots under `<cache>\evidence` (2026-10-23 m471 runs);
gallery JPEGs 7.5 MB; AssetPipeline outputs +26 strand sets (outputs/shared/strands now 28 MB). Nothing on C:.
