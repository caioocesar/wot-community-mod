# Cooperative Survival 2.0 (Milestone 4.8)

Updated 2026-10-24. ADR-077. Results: `experiments/M4.8/RESULTS.md`; gallery **wot-m4.8**. Nothing here is ART_APPROVED.

## The loop

Prepare (upgrade choice, circles, position) -> Warning (the last 5 s: the next archetype, its direction on the banner) ->
Wave (the director paces groups, the objective runs) -> Completion (objective judged, rewards, healing, the fallen rise) ->
the next Prepare ... -> Victory after the last wave, or Defeat when every defender is down during a wave. Once every living
defender has chosen an upgrade the preparation is cut to the warning.

## The Wave Director (`CoopWaveDirector`, server only)

* **Sequence**: seeded (`?Seed=`), shaped - an opening Standard Assault, a varied middle (never the same archetype twice in a
  row), an objective wave (Siege or Purification) before the end, an Elite Assault (or the Mashadar Event with `?Mashadar=1`)
  last. `?Plan=0,1,...` forces a sequence (designers, tests). Deterministic LCG; M4.8 uses its high bits (its low bits
  repeat with a period of eight: in the first runs every reward was the same ter'angreal).
* **Budget** in points per wave: `(WaveBase + WaveGrowth x (wave - 1)) x 3 x archetype weight x party x difficulty`, never
  below `(2 + wave) x CostWeak` (M4.8: the floor - solo waves of one or two Trollocs were not a fight). Each class has a cost
  (weak 2, medium 3, strong 4, Myrddraal 8): parties change the **composition and count**, never a health multiplier. The
  Elite's leading Myrddraal is not charged to the budget, so its Trollocs come with it.
* **Spawning**: one to three sectors round the defenders (flanking two or three at once), on path nodes 600-2600 units from
  the nearest defender with a path or line of sight to it (spawn validation, M4.7), in groups every 6-9 s or sooner once the
  field is nearly clear, under an active cap of `2 + 2 x players` (Survival `1 + 2 x players`).
* **Completion**: every group sent and every enemy down (Survival: the timer ends and the rest withdraw).
* All rows are `config` defaultproperties (`[WoTCoop.CoopWaveDirector]` in WoTCoop.ini can override them).

| Archetype | What it does | Objective / special rule |
|---|---|---|
| Standard Assault | one direction | - |
| Flanking Attack | two or three directions at once, faster groups | - |
| Elite Assault | a Myrddraal leads (announced, HUD strength bar) | its death: "the Shadowspawn waver" - every defender's blow on the rest x1.35; ter'angreal reward |
| Siege | two directions | **Defend the Seal**: every second Trolloc goes for the Seal (it calls them every 3 s the way the original AI follows a noise); within 220 units they wear it down (Trolloc 6/s, Fade 12/s, x1.5 with no defender within 450, halved by a Spirit Ward over it); HUD bar + "n AT THE SEAL"; broken = failed |
| Darkness | the night closes in (Night 255) | a Myrddraal hunts among them |
| Survival | steady pressure | survive 60 s; the rest withdraw |
| Purification | a taint of Shadar Logoth 350-900 units away | holding the Source within 190 units cleanses it (2.8 %/s per channeler, +1.2 %/s in a circle - never required); not done by the wave's end = failed |
| Mashadar Event | the game's own tentacle wakes on its own path network | contact hurts; immune to Balefire; sinks back at the end |

## Enemy navigation (`CoopGame.Retarget`, once a second)

* Idle Shadowspawn take the nearest living defender (Siege raiders excepted - they are left to go to the Seal).
* **No path (M4.8)**: one hunting a defender farther than 400 units that it neither sees nor finds a path to gets 6 s to find
  its own way, then is repositioned.
* **Stuck (M4.7)**: not moved for 20 s and blind to its enemy -> repositioned.
* **Wandering (M4.8 checkpoint)**: not within 900 units of any defender for 30 s, out of their sight -> repositioned.
* **Repositioning**: to the nearest node out of the defenders' sight, at least 0.6 x SpawnMin from them, from which the
  defender can be reached (M4.8: up to four candidates, nearest first; the enemy stays where it was if none will do). Never
  onto a player. Physical detection stays the original AI's; magical detection (Myrddraal only) is separate (M4.5).

## Progression and rewards

* **Upgrades** (`CoopUpgrades`, 12 data rows in 7 categories): three seeded offers per channeler after every wave, chosen with
  the mouse or 1/2/3 (U opens the screen), server-applied, capped per kind (cost -30 % at most, cooldown -20 %, regeneration
  +75 %, capacity +40, shields/bind +40 %, element +30 %, circle +30 %). Nothing outlives the match.
* **Balefire stays bounded** under every upgrade: its drain is never below 1.6 x the best regeneration (ADR-076).
* **Ter'angreal** (the game's original items, their own charges and rules): set down before a defender after an objective
  held or an Elite / Mashadar wave beaten.

## Accounting

`CoopGame.Killed` -> `CoopWaveDirector.EnemyDown` once per death, whatever the cause (weaves, Balefire's unmaking, items,
Mashadar). A second report of the same death is counted as a duplicate and ignored. Every wave logs `wave director
accounting` (kills, Balefire kills, duplicates, raiders, seal calls, navigation moves, test-guard heals, the Seal's health).

## Tests

`experiments/M4.8/waves_m48.py run --only all` (CoopTest=m48waves, every archetype in order, solo, easy, `?TestGuard=1`: the
scripted channeler is healed below 45 health and the heals counted - so that all eight waves are reached; balance runs leave
it off); `run` (two seeded five-wave defences); `sheets` -> gallery wot-m4.8. Balefire with the director:
`experiments/M4.7.3/balefire_m473.py mash|reg`.
