# Milestone 4.6.1 results - the owner's M4.6 playtest corrected: opaque Light Orb, first-person weaves, third-person camera

Date: 2026-10-23. Everything below ran in the isolated working copy on the invisible desktop (WoTD3D11Drv, 2560x1440 window
unless stated), multiplayer on loopback only. States: COMPLETE / PARTIAL / BLOCKED / RUNTIME_VALIDATED / PERFORMANCE_VALIDATED /
PENDING_OWNER_REVIEW / ART_APPROVED. **Only the mouse menus are ART_APPROVED (by the owner, M4.6 playtest).** Captures:
AssetPipeline dashboard, gallery **wot-m4.6.1**. Checklist: `docs/reviews/M4.6.1_OWNER_REVIEW.md`. ADR-061..064.

| Item | State |
|---|---|
| Light Orb (opaque globe) | COMPLETE, RUNTIME_VALIDATED (3 backgrounds x FP/TP x saidin/saidar, formation, dismissal); PENDING_OWNER_REVIEW |
| First-person weave composition | COMPLETE, RUNTIME_VALIDATED (every weave, both Sources, real combat); PENDING_OWNER_REVIEW |
| Third-person camera (V) + Controls screen | COMPLETE, RUNTIME_VALIDATED (camera rig incl. walls; mouse test 44/44); camera feel PENDING_OWNER_REVIEW |
| Third-person weaves | COMPLETE, RUNTIME_VALIDATED; PENDING_OWNER_REVIEW |
| AssetPipeline strand generation v002 | COMPLETE (12 gesture sets, pinned delivery int_b8cd734ad8bf); LICENSING_REVIEW_REQUIRED |
| Renderer fix: white/cyan/green blocks (AO below black) | COMPLETE, RUNTIME_VALIDATED (A/B with AO on/off) |
| Renderer fix: network clients drew no strands/globes | COMPLETE, RUNTIME_VALIDATED (dedicated client trace); full MP: see M4.7 RESULTS |
| Mouse UI regression | RUNTIME_VALIDATED (44/44 at 1280x720, 1920x1080, 2560x1440; same pre-existing `menuOptions.DrawValues` log spam as M4.6) |
| Multiplayer | 13 scenarios x 4 clients: servers exit 0, **0 script errors**, all 52 players on the new co-op classes; strands were NOT drawn on clients in that run (bug found by it, fixed, re-validated in the M4.7 campaign) |
| LAN | not tested (no second machine) |

## Light Orb (`docs/research/LIGHT_ORB_SPEC.md`, ADR-061)

The M4.6 globe was an additive sprite: the wall behind it showed through, and more light only clips it to a flat white disc.
Now WoTD3D11Drv draws `CoopGlobe` as a sphere impostor in screen space (always round - a true-perspective sphere at the edge of a
90-degree view was an egg in the first attempt), premultiplied alpha: opacity 0.96, white heart, the Source's colour at the rim,
a slow +-4 % drift, a restrained halo; the first attempt clipped to 255 inside the disc (std 0) - the shading was lowered to
0.5..1.1. Light unchanged (2.0 / 1200). A/B on the same orb: `WOTGLOBES 0|1` (`orb_m461.py`: dark passage wall, moonlit
courtyard, pale stone; first and third person; both Sources; 0 script errors).

## First-person weaves (`docs/research/FIRST_PERSON_VFX.md`, ADR-062)

Diagnosis on the M4.6 captures: the Air Shield's lattice was drawn round the body (= the camera), ribbons 5-20 units from the eye
became bars hundreds of pixels wide; the Bind's thread started under the camera; helices end-on read as springs; formations were
pinned to the screen. Now: one gameplay event, two presentations (`CoopPresent`); every weave is a two-handed gesture at a focus
44 units ahead and 7 below the crosshair, following the view with a short lag; the shield's lattice is not drawn for its owner;
the bind thread starts at the focus; the fire's threads stretch along the flame. Renderer: ribbons fade between 10 and 34 units
from the camera and never exceed 2.2 % of the view height; cores run to white. Third person: the gesture forms beside the right
shoulder (the first try formed it in front of the chest - hidden by the body from behind). Iterations: 3 (arcs too wide -> hands
moved in, flatter bow, earlier retraction; shield expansion faded before it is wide).

## Strand generation v002 (AssetPipeline `feat/m461-strands-v002` db417f5, ADR-153 there)

Composition `gesture` (emerge, converge, interlace, release; motifs ring / knot / spiral; releases forward / expand / down / hold),
12 generic recipes (six gestures x turbulent/fluid), behind-the-hands previews, 5 tests; v001 sets untouched. Published to the
AssetPipeline outputs root, delivered text-only and sha256-pinned (`integrations/assetpipeline/strands_m461`, int_b8cd734ad8bf);
`wotlab strands` now takes several deliveries (M4.6 + M4.6.1, all 28 patterns pinned).

## Third-person camera (`docs/research/THIRD_PERSON_CAMERA.md`, ADR-063)

Audit: only the engine's console `behindview` (centred, rigid, no key); WoT's `NextView`/`PrevView` are zone views. Implemented:
`CoopAesSedai`/`CoopForsaken` (only `PlayerCalcView`) + `CoopHUD.ShoulderCamera`: 140 units behind the right shoulder, box-traced
(backed against a wall: 140 -> 26 and 13 units, never inside the stone; the player goes see-through when that close), height eased,
aim exact, never replicated. V toggles (decline a link moved to N), F1 lists it, an aim marker shows where the eyes' aim lands.
Cooperative Survival > Controls: key capture (keyboard or mouse; the click that starts it never binds), distance, shoulder,
smoothing, restore defaults. The co-op profile also repairs unbound movement keys (the working copy had A unbound and the left
mouse button on strafe-left) and the original key-binding screen ignores a second click right after choosing an action.

## Renderer fixes found on the way

* **White/cyan/green blocks around Myrddraal fights** (pre-existing since M4.3; green spots in the M4.6 captures): AO subtracted
  darkening below zero over dark smoke drawn after the opaque scene; NaN after gamma. Isolated with a fixed rig: white pixels at the
  smoke ~2000 with AO on, 6 with AO off; after the fix 6 with AO on. The present pass clamps at black; modulated polygons are never lit.
* **Network clients drew no strands, globes or co-op spell lights** (found by this milestone's MP campaign: 0 strands on 52
  clients, while a listen host was fine): the renderer cached the co-op classes found in the front end; the map change reloads the
  package. Lookups now re-check the class once a second. Dedicated client after the fix: strands, glow and distortion drawn.

## Multiplayer (`mp_m461.py`)

weaves, combat, respawn, circlecombat, range-noanswer-P4, waves, defeat, circle-decline-P4, vfx, vfx2, lobby, orb, m45mp: every
server exit 0, **0 script errors** on servers and all 52 clients, every player spawned as CoopAesSedai/CoopForsaken (circles,
ter'angreal, detection, respawn, lobby unchanged). Clients drew no strands in this run (the bug above); repeated on the final build (M4.7 RESULTS): 0 script errors, strands and
glow on every client in every scenario that casts. Lobby: clients 1 and 3 end by the harness timeout as in M4.4-M4.6 (not a regression).
