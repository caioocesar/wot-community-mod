# Mashadar (Milestone 4, Track D4)

## What the game has (identifier-level, no script text read)

* `WOTPawns.MashadarGuide` (a `SeekingProjectile`, 1903 lines): the tentacle's head and brain.
  States `Waiting` (Tick, SeePlayer, Trigger) and `Seeking`; Activate/Deactivate, Chase,
  Retract/UnRetract, HurtMashadar, AddNewSegment, GuideToHidingPlace; vars TriggerRadius,
  SearchRadius, Team, bActive, NumSegments, Manager, RestTimeAfterDeath.
* `MashadarTrailer` -> `MashadarSegment` / `MashadarTip`: the body (TakeDamage, Touch, fades);
  `MashadarManager` (per-level health pool, MaxActiveMashadar), `MashadarPathNode` (its own path
  network), crack decal, pain sprayer, Arena helpers (summoned by the Guardian angreal).
* Mission_04 places 23 guides; `Trigger6` near the start -> dispatcher -> `MashadarAtStart` wakes
  one a few seconds into the mission (radii 768/1024). **Arena_05 has no guide** (11 path nodes, a
  manager) - why M2 never saw one. Arena_05 is LIKELY built on Mission_04's level.

## Integration in the co-op mode

`CoopGame` (option `?Mashadar=1`, host/lobby option "Mashadar: in the last wave / off", default on):
in the last wave a guide is spawned at the Mashadar path node nearest to the defenders (Mission_04's
radii, Team 3), triggered; it sleeps until a defender comes close, then hunts with its own code. It
sinks back when the wave ends; a death by it reads "Consumed by Mashadar".

## Validation (VERIFIED in the working copy, `m4-mash-arena*`)

| Run | Observed |
|---|---|
| defender placed 420 uu from the guide (3 runs) | 2/3: wakes after ~5 s (Waiting -> Seeking), grows 5 -> 22 -> 32 segments, nearest segment 420 -> 34 uu, damage type `xxxxS` (Spirit) 1 per touch at ~20/s, the defender falls (solo -> Defeat), the guide and 22 segments are removed at the phase change; 1/3: placed ~620 uu away (no free spot at 420), the guide stays asleep - the original sleeper behaviour |
| guide at Mission_04's spot, defender 420 uu (first test) | same: wakes, 25 segments, kills in ~8 s of contact |
| forcing `Activate()` + `Chase()` from script | guide goes Seeking, then drops to inactive / retracts - not used |
| Mission_04 with the original trigger chain | blocked: the mission transition screen waits for a key (no input on the invisible desktop) |

Screenshots: a pale mist tendril crawling along the street and, on contact, the game's own
teal-grey Mashadar fog over the view; drawn by WoTD3D11Drv without artefacts. Network: the guide
replicates (it is a projectile with simulated functions; clients saw nothing in these solo runs -
**multiplayer visibility of Mashadar not yet verified**).
