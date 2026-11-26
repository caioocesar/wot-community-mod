# Milestone 4.8 results - Cooperative Survival 2.0

Date: 2026-10-24. Isolated working copy, invisible desktop, WoTD3D11Drv; multiplayer on loopback only. Design:
`docs/research/SURVIVAL_2_M48.md`, ADR-077; threads AssetPipeline ADR-161 (delivery `integrations/assetpipeline/strands_m48`);
M4.9 preparation `docs/research/WORLD_REMASTER_M49_PLAN.md`. Gallery **wot-m4.8** (and **wot-m4.7.3** for Balefire). Nothing
here is ART_APPROVED.

| Item | State |
|---|---|
| Eight archetypes in one real defence (`waves_m48.py run --only all`) | RUNTIME_VALIDATED: Victory, 8/8 waves, 29 kills, 0 script errors |
| Siege / Defend the Seal | RUNTIME_VALIDATED: 2 raiders reached the Seal (2 at once), 20 calls, Seal held at 51 % |
| Purification | RUNTIME_VALIDATED: cleansed (98 s wave) |
| Elite Assault | RUNTIME_VALIDATED: Myrddraal announced + 3 Trollocs, killed, "waver" applied, reward |
| Survival | RUNTIME_VALIDATED: 60 s timer, the rest withdrew |
| Darkness, Flanking, Standard | RUNTIME_VALIDATED |
| Mashadar Event | RUNTIME_VALIDATED: woken, wave completed, sunk back; Balefire immune (below) |
| Upgrade screen | **crash fixed** (`b6b8356`): it closed the game when it opened after a wave; now shown and chosen (captured) |
| Rewards | RUNTIME_VALIDATED: Shield, Fire Shield x3, Air Shield (before the RNG fix: the same item every time) |
| Navigation | repositioning to reachable points works (16 in the eight-wave match, all to a reachable node; 0 "no path" cases) |
| Balefire regressions | RUNTIME_VALIDATED: /release, linking under another leader, Mashadar immunity, wave accounting with the director |
| Balance 1-4 players | see below |
| Performance | PERFORMANCE_VALIDATED at 720p/1080p/1440p (below) |
| Silk threads | technically COMPLETE; look PENDING_OWNER_REVIEW |
| LAN | not tested |

## Found and fixed in play

1. **The upgrade screen crashed the game** the moment it opened (normal play opens it after every wave): `CoopMenu.PostBeginPlay`
   iterated actors from a `PlayerOwner` the HUD had not set yet. Bisected with four short matches (no screen / screen without the
   capture / screen with its tick skipped / the crash line in the log).
2. Solo waves of one or two Trollocs -> budget floor `(2 + wave) x CostWeak`.
3. The Elite Assault came as the Fade alone -> the leader is not charged to the budget (3 Trollocs with it now).
4. The Seal was barely attacked (91 %) -> raiders called to it; 51 % now.
5. Every reward was the same ter'angreal -> the director's LCG returns its high bits.

## Balefire (M4.7.3 regressions and the owner's new look)

* `/release` while channelling: "the Source was released". Accepting a link into a woman's circle while channelling: "linked
  under another leader" (a link must be formed by a woman - the game's rule; the first test had it backwards).
* Mashadar Event with the director: 4 s of beam on the tentacle - nothing unmade, nothing counted; then 3 Trollocs unmade,
  `accounting kills=3 balefire=3 duplicates=0`, the wave ended, the beam ended "the defence is over".
* Look: a crisp-edged bar of incandescent fire (white-hot heart, gold mantle, thin orange rim), ~1.5x thicker; struck bodies kindle
  white-hot for 0.42 s and flash before they are gone. Bursts regenerated in wot-m4.7.3. PENDING_OWNER_REVIEW.

## Performance (`perf_m48.py`, solo real fight, no screenshots, GPU timestamps every 10th frame)

| Run | fps | frame p99 | GPU span p50 / p99 | effects pass p99 |
|---|---|---|---|---|
| 1080p, AO/shadows/spell lights off | 120.0 | 8.3 ms | 1.40 / 3.23 ms | 1.90 ms |
| 1080p, full renderer, the usual weaves | 120.0 | 8.3 ms | 3.71 / 6.14 ms | 3.84 ms |
| 1080p, Balefire held the whole wave | 120.0 | 8.3 ms | 3.46 / 4.95 ms | 2.11 ms |
| 720p, Balefire | 120.0 | 8.3 ms | 1.73 / 2.65 ms | 1.76 ms |
| 1440p, Balefire | 120.0 | 8.3 ms | 7.09 / 8.24 ms | 2.05 ms |
| 1080p MSAA 4x, Balefire | 120.0 | 8.3 ms | 1.15 / 2.35 ms | 2.02 ms |

0 frames over 40 ms in every run. **The M4.7.3 "93.5 fps" was not a regression**: it was the average of the Balefire *capture*
run (screenshot bursts of ~100 ms frames, GPU timing every 6th frame). Under controlled conditions Balefire costs less than the
ordinary weave mix. The MSAA 4x run is cheaper because the renderer switches ambient occlusion off under MSAA (its log: "ambient
occlusion off with MSAA (4x)"), so it is not a like-for-like image. Open: 1440p GPU p99 8.24 ms is at the edge of the 120 fps
budget (8.33 ms). Not measured here: four-player client frame times with silk threads (the 1-4 player runs log them).

## Silk threads (F4: silk -> organic -> M4.7 gestures)

26 silk sets (AssetPipeline ADR-161) delivered sha256-pinned; the strand file holds 80 patterns. Captured in play once per look,
every weave, both Sources, first and third person (`silk_m48.py`): third person reads as bundles of many fine golden filaments
with depth and keeps flowing past the cast; first person is clearly visible in front of the hands. Found: the held Air Shield's
lattice covered the whole view from inside when struck (fixed: silk dimmed in its owner's view). To judge: the formations' knot
can wash out to white where many filaments meet. PENDING_OWNER_REVIEW.

## Balance (seed 399: Standard, Flanking, Darkness, Siege, Elite; normal; no test guard) - PARTIAL

Scripted defenders (they fight with the weave script, stand still, never dodge or take cover), loopback multiplayer.

| Players | First pass (M4.8 curve) | After the tuning (fewer archers early; solo floor one head lower) |
|---|---|---|
| 1 | Defeat, wave 2 | Defeat, wave 2 (wave 1 won; before the solo tweak it fell in wave 1) |
| 2 | Defeat, wave 2 | Defeat, wave 2 |
| 3 | Defeat, wave 3 | Defeat, wave 4 (Standard, Flanking, Darkness won) |
| 4 | Defeat, wave 2 | Defeat, wave 5 - the last (Siege held) |

0 script errors in every run. Almost every fall in the first pass was a medium Trolloc's ranged attack from three sides in the
Flanking wave; the composition now has 40 % medium Trollocs in wave 2 (was 75 %). Reading: larger parties now get deep into the
defence; small parties still fall early **against scripted defenders that cannot move** - the next tuning needs the owner's
play (normal difficulty), not more bot runs. Easy difficulty with the scripted channeler reaches the end (all-archetype run).
A run of 2026-10-24 00:39 was voided: the computer slept for 11.7 h inside one frame.

## M4.9 preparation

Audit (identifiers + in-game captures) and plan: `docs/research/WORLD_REMASTER_M49_PLAN.md`. The courtyard shows almost no sky
and no mountains; the open area near (-10300, 4512) shows both. Prototype: an original night sky (HD override, kept;
PENDING_OWNER_REVIEW); a procedural mountain range tried four times and rejected (worse than the original in game).

## Threads - comparison candidates

AssetPipeline `feat/m48-silk-strands` also holds 12 comparison candidates (A visibility, B + motion, C + volume) for the Air Lance
and Air Shield families, beside the integrated silk sets (D) - offline previews in the AssetPipeline dashboard.

## Evidence

`<cache>\evidence\*-m48-*`, `*-m473-{reg,mash,solo}`, summaries `private\m4_8\{waves,perf}.json`,
`private\m4_8\silk\silk.json`; galleries `private\galleries\wot-m4.8`, `wot-m4.7.3`.
