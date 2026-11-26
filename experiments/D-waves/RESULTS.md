# D — Enemy waves in multiplayer — EXECUTED-PASS (2026-10-13)

Package: `experiments/packages/WoTModD` (original) — `DGame extends CGame` (wave director).
URL options `?Waves=N?WaveSize=N?WaveInterval=s?Enemy=Pkg.Class`.

## Run 1 — dedicated server + 2 clients (AesSedai, Whitecloak), 3 waves × 4 `TrollocWeak`

Evidence: `evidence\20261013-201640-d-waves-dedicated-2clients\` (`server.log`, `client1.log`, `client2.log`, screenshots).

| Check | Result |
|---|---|
| Runtime spawning in MP | 12 Trollocs spawned server-side at navigation points 1,500–2,300 uu from a player (`wave 1..3 done made=4 failed=0`) |
| AI behaviour | Census shows LegendPawn AI states `SearchingPathable → AcquiredPathable/Reachable → PerformMe(lee)…`; both idle players were hunted and killed (`player died P2 killer=TrollocWeak0`, `player died P1 killer=TrollocWeak3`), after which the AI went `Returning…`/`WaitingIdle` |
| Server authority | Each client sent `ServerRequest("spawn-wave-now")`; the server logged and **rejected** both (`rejected client request … rejected=2`). Only the server spawns |
| Damage path | Server-side `TakeDamage(1000, Player, …, 'WOTMODTest')` on two Trollocs → `Killed()` fired, credited to the player (`killed TrollocWeak7 by Whitecloak0 … kills=1/2`) |
| Replication to clients | Clients' own health replicated (`myhp=100 → 70 → -10`); NPCs visible on clients with health (`npcs-seen=6/hp300`) |
| Performance | Server tick steady at 16 Hz — that is the configured cap (`NetServerMaxTickRate=20`), not load; clients steady 32 fps (software renderer, windowed) |

## Run 2 — stress, 1 client, 4 waves × 10

20 Trollocs alive concurrently; server tick stayed at the cap (16), client stayed at 32 fps.
Waves 3–4 were skipped by design when the only (idle) player was dead (no target).

## Findings

- `Pawn.Enemy` stays `None` for these NPCs; Legend's AI keeps targets in its own goal system — use the WoT AI API (`Grunt.SeeEnemyPlayer`, `AlertedByCaptain`) rather than `Enemy`.
- Test clients never press fire, so they never respawn; a real survival mode needs its own respawn/spectate rules.
- Spawning at `NavigationPoint`s works without editing the map; `Arena_05` has 117 `WotPathNode`s.
