# M2 Track B — Cooperative survival iteration — results (2026-10-14)

Package: `mod/WoTCoop` (original work; `UCC make` 0 errors / 0 warnings). Map `Arena_05`.
Every run: dedicated `UCC server` + 1–4 `WoT.exe` clients in the working copy, all clients on the
new D3D11 renderer, invisible desktop, **loopback only** (one PC — nothing here proves LAN/Internet
play). P1/P2 Aes Sedai (saidar), P3/P4 Forsaken (saidin). Players act only through real console
commands (`weave …`, `circle …`, `respawn`) sent by client-side scripts → `CoopHUD` exec →
replicated server functions. Damage numbers below are the engine's own `TakeDamage` events logged
from `CoopGame.ReduceDamage` — nothing is simulated except the test helpers named explicitly
(`KillPlayer`, the 40 s safety-net `ClearWave`, `BringPlayerTo`/`MovePlayer` teleports), whose
damage type `WOTMODTest` is excluded from every "real" count.
Evidence: `<cache>\evidence\20261014-2*-m2-coop-*`, `*-m2-regress*`.

## B1 — combat reliability

| Gap from M1A | Change | Result | Label |
|---|---|---|---|
| Target line of sight | `FindTarget`: nearest wave enemy within range **that the caster can see** (`LineOfSightTo`); no target → the weave goes where the player looks | `combat`: 71 aimed casts, 26 casts without a target in sight | VERIFIED |
| Projectile direction | aim from the **eyes** to the target centre (`AimAt`) | lances hit at 41–964 units | VERIFIED |
| Enemy collision / actual damage during waves | hits logged per event | `combat` wave 1: **3/3 Trollocs killed by client lances** (20 dmg per hit, 9 hits); session total 28 real hits; enemies hit players in melee (`sliced`, `cutup`) and at range (`shot`, up to 967 units) | VERIFIED |
| Circle-enhanced damage | — (M1A logic) | `circlecombat2`: circle lance hits real Trollocs for **60** (3 members) / **45** (2 members) vs 20 solo, kills 2; splash 18–42 | VERIFIED |
| Respawn restrictions | WoT's multiplayer `Dying` state never respawns on `fire` (measured: a player killed before the first wave stayed down until our revive) → respawn is explicit: automatic 3 s after a fall outside waves, `respawn` command, refused during a wave, revive at the respite | `respawn2`: fall in Prepare → `RestartPlayer phase=Prepare`, hp 100 at t=15; fall in wave 1 → `respawn refused … (phase Wave)`, client sees hp −1000 at t=20–30; respite → revived, hp 100 at t=35 | VERIFIED |
| Spawn distance | `?SpawnMin/?SpawnMax` (default 600/3000) | tests use 300–1300 | — |

## B2 — circles

Canonical rules (unchanged, `docs/architecture/channeling-and-circles.md`) vs **gameplay
adaptations added now**: link range 1600 units (3 s grace), re-link pause 3 s after leaving or
drifting out of range, invitations expire after 15 s, the leader may pass the lead to any member
(`circle pass <name>`), a link torn by the leader's death leaves the others exhausted 2.5 s
(backlash), per-member contribution tracking, circle HUD panel (total power, boost, each member's
power and contribution), link glow (dynamic light, saidar warm / saidin cold).

| Check (scenario) | Observed (server log) | Label |
|---|---|---|
| Distance (`circlecombat` before gathering) | `rejected: too far apart to link (3375 > 1600)` | VERIFIED |
| Drift out of range (`range2`, P2 moved 5 806 units) | `circle member P2 moved out of link range`; circle continues as 1 woman + 1 man | VERIFIED |
| Re-link pause | `P2 needs a moment before linking again` | VERIFIED |
| Composition | `men may not outnumber women in a circle` (1 woman + 2 men refused) | VERIFIED |
| Leader hand-over | `P1 passed the lead to P3` in combat; P3 then directs shared casts (29 power split 14/14) | VERIFIED |
| Invitation expiry | `invitation from P1 to P4 expired` (P4 never answers) | VERIFIED |
| Member death in combat | `circle member P2 died` → circle continues (valid composition); later `P1 died` → dissolved (too small) | VERIFIED |
| Disconnect, decline, leave, leader release, leader death | M1A timeline re-run (`regress2-circle-decline-P4`): every M1A step reproduced | VERIFIED |
| Shared cost / contribution | `shared cost 29 paid by P1:9 P2:9 P3:9`; `Contributed` replicated to the HUD | VERIFIED (log); HUD panel not screenshot-reviewed |
| Backlash | code path only (leader death in the M1A timeline happens with one member left, who is exhausted) | LIKELY |

## B3 — new weaves (gameplay proposals, not canonical weave names)

Shared base `CoopWeave` (validated and paid by `ChannelerInfo.TryCast`, own cooldown, checks that
cost nothing — cooldown, target in sight — run before paying).

| Weave | Element | Effect | Multiplayer result (`weaves3` unless noted) | Label |
|---|---|---|---|---|
| Lance of Air (M1A) | Air | projectile 20 | hits/kills above | VERIFIED |
| **Earth Shockwave** | Earth | area damage with fall-off + knockback (momentum), 450 units, 4 s cooldown | 7 casts, **1–3 real Trollocs hit per cast**, 17–34 dmg, kills; knockback momentum applied (not measured) | VERIFIED (damage) |
| **Water Bind** | Water | nearest visible enemy slowed to 15 % for 4 s × affinity (no damage) | Trolloc 380→57, TrollocMed 390→58, **Myrddraal 650→97**; bind expires or ends on death; refused without a target in sight (no power spent) | VERIFIED |
| **Air Shield** | Air | 6 s × affinity; ranged blows −75 %, melee −25 % | raised repeatedly; **absorbed 14–27 damage** of real enemy blows per session (three runs) | VERIFIED |
| Fire Stream, Spirit Ward | — | not implemented (kept to three until the system is proven) | — | — |

Visual feedback for the new weaves reuses WoT's own effect classes by name (CrackDecal, Smoke02,
WaterSplash, AppearSprayerCyan) and dynamic lights; **no new art** — not reviewed as art.

## B4 — Shadar Logoth night (prototype)

Replicated `CoopState.Night/Mood`; each client grades its own view through the engine's
`ConstantGlowScale/Fog`. Measured: WoT's view-flash logic drops each fog (tint) component below
about 0.03–0.04 on its own, so tints broke into magenta mid-transition, and tints strong enough to
survive lifted the blacks into a milky veil — **rejected on review** (`evidence\m2-b4-atmo-strip.png`).
Kept: progressive darkening only (mean brightness 11.9 dusk → 8.7 wave 2, lifts back at
victory), renderer-independent, same on D3DDrv (`atmo-dgv`). Result
(`evidence\m2-b4-atmo-strip2.png`): believable but **subtle**; "dawn" reads only as the night
lifting. Fog, ambient tint, skybox changes and Mashadar activity: not achieved. **Needs human review.**

## Regression (M1A scenarios)

| Scenario | Result |
|---|---|
| `waves` (3 waves) | Victory; P2 killed in wave 2 is refused respawn and revived at the respite |
| `defeat` | all four down → Defeat |
| `circle-decline-P4` | full M1A timeline reproduced (after limiting the re-link pause to voluntary leaving/drifting; the first version also blocked re-forming after a member's death — found by this regression) |

All 20 sessions: server and every client exit code 0 (66 client processes).

## Not validated / known gaps

Real network (two machines), more than 4 players, late join mid-wave; Shockwave knockback
distance; backlash with several members; HUD circle panel and link glow not screenshot-reviewed;
atmosphere needs per-channel grading (renderer or zone lighting + light-cache flush) for a real
dawn; Mashadar never spawned in tests; balance.
