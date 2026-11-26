# The courtyard of Aridhol as one composition (Milestone 4.7)

Updated 2026-10-23. Art: **PENDING_OWNER_REVIEW**; technical state **PARTIAL** (see "Honest reading"). ADR-068.

## Why a new approach

M4.6's east-quarter materials moved local texture detail by 0-3 % over M4.5 - invisible in play. M4.7 stops chasing that metric
and treats one area - the courtyard of Arena_05 (Shadar Logoth / Aridhol), where every wave is fought - as a composition: the
remastered materials and lighting stay, and the area gets structure, light sources and a focal point.

## What is there (`mod/WoTCoop/Classes/CoopEnvironment.uc`, `CoopProp.uc`)

* Built on every client from the same deterministic traces (40 rays from the courtyard's centre find its walls; a fixed hash
  replaces randomness): nothing is replicated, nothing collides, the level file is never touched.
* **Ruin**: rubble at the foot of the walls - 2-4 stones per wall point (the game's own Rock01-05 and SplitRock meshes, scale
  0.7-1.6), so the courtyard reads as a dead city rather than clean floor.
* **Light hierarchy**: the cold moonlight stays the key; three skull torches left by the defenders (the game's SkullTorchWith mesh,
  a flame from the AssetPipeline Fireball v005 frames) throw warm flickering per-pixel pools (1.3 at the torch, 520 units); a cold
  light picks out Mordeth's statue where the courtyard reaches furthest. Corners stay dark: nothing brightens the whole area.
* The game's decorations are `bStatic` (cannot be spawned in play): `CoopProp` stand-ins wear their mesh and skins.
* F7 (original look) hides it; `ToggleEnvironment` switches it for an A/B with the M4.6 look of the same place.

## Comparison (`experiments/M4.7/env_m47.py`, same camera, same session)

Three fixed cameras, each as 1999 / M4.6 / M4.7. Measured on the 3D view (HUD masked; supporting evidence, not approval):

| Camera | mean luma 1999 / M4.6 / M4.7 | spread (p95-p5) | local contrast | near-black % |
|---|---|---|---|---|
| 0 into the courtyard | 9.1 / 21.8 / 21.7 | 19.7 / 38.9 / 39.8 | 2.98 / 3.92 / 4.13 | 68.3 / 14.7 / 17.2 |
| 1 back to the passage | 10.6 / 29.1 / 29.2 | 26.1 / 48.7 / 51.0 | 2.71 / 6.00 / 6.36 | 70.2 / 11.7 / 14.7 |
| 2 towards the statue | 8.8 / 23.8 / 24.2 | 18.8 / 44.2 / 46.2 | 2.44 / 4.80 / 5.15 | 77.6 / 22.1 / 24.4 |

(First capture set, before the prop-budget fix that had dropped the torches and the statue; the final set in
`experiments/M4.7/RESULTS.md`: local contrast +6..9 % over M4.6, no overall brightening.) The big step remains 1999 -> M4.6
(lighting and materials); M4.7 adds structure and contrast, not light.

## Honest reading

The rubble is clearly visible and reads as ruin; the torch pools and the statue are local accents that some views miss. It is a
modest improvement in play, not a transformation - new architecture (geometry), new materials for the remaining surfaces and
authored props (AssetPipeline) are the next steps if the owner wants this direction. Readability of enemies: unchanged lighting
on the open floor; the torches add warm rim light near walls.
