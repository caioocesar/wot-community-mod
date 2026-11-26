# M4 — complete co-op experience, One Power VFX, visual remaster: results

Dates 2026-10-15/16. Hardware: RTX 5060 Ti 16 GB, 120 fps cap. Everything below ran in the marked
working copy on the invisible desktop (**verified in the working copy** unless labelled
otherwise); nothing has been played by the owner yet. Original install re-verified: 276/276
(211 SHA-256-identical, 65 size+mtime-identical). Review gallery (local only, never upload):
`<cache>\private\m4\review\index.html`.

Driver of the milestone: the owner's verdict on M3.3 — "não deu pra perceber, e não fez diferença,
e faltam indicativos visuais e de ui".

| Track | Status |
|---|---|
| A — front end and gameplay UI | **COMPLETE technically; PENDING_OWNER_REVIEW** (mouse in menus unverified) |
| B — saidin, saidar and One Power VFX | **COMPLETE technically; PENDING_OWNER_REVIEW** |
| C — visual remaster and lighting | **PARTIALLY_COMPLETE; PENDING_OWNER_REVIEW** (one area: floor, wall, carved pillar, border; day/night progression not done) |
| D — gameplay, multiplayer, stability | **PARTIALLY_COMPLETE** (fullscreen fixed on the invisible desktop only; LAN untested — no second machine; Mashadar network visibility untested) |

## Track A — front end and HUD

* Launch: `Play Cooperative Survival.cmd` (from `wotlab coop-profile`) starts WoT with its own
  `WoTCoop.ini`/`WoTCoopUser.ini`; the player's `WoT.ini`/`User.ini` stay untouched.
* Journey without console: main menu entry -> Cooperative Survival (host/join, saidin|saidar with
  emblems and one-line descriptions, name) -> Host (map, players 1-4, difficulty, waves, Mashadar,
  local network/port) or Join (address typed in the menu, progress/errors on screen) -> lobby
  (4 cards: emblem, name, source, ready, host) -> Prepare/waves -> victory/defeat -> results
  (kills, damage, damage turned aside, falls, weaves) -> fight again / back to the lobby / leave.
* HUD (graphical, `docs/research/COOP_HUD.md`): power bar + emblem, state line, 6 ability slots
  (icon, real key binding, cost, cooldown), shield bar + seconds, health, wave banner + enemies,
  party frames (health, power, link, crown, host, ready, fallen), link offer prompt with keys,
  fallen screen with cause, victory/defeat, controls panel (F1). Original OFL fonts, generated art.

| Evidence | Observed |
|---|---|
| `m4-menu-host` | menus -> listen lobby (URL with all host choices) -> source change, ready, waves 5->1 in the lobby -> start -> Victory -> results -> fight again -> Victory -> results -> back to the lobby |
| `m4-menu-join` | join to an unreachable address: "Connecting..." then "No answer from 127.0.0.1:7790. Is the lobby open and the port reachable?" |
| `m4-menu-join-ok` | join from the menu to a dedicated lobby: server logs the player (saidin, Forsaken), the client opens the lobby screen |
| `m4-mp-lobby` (4 players) | refused: P3 start (not host), P4 option (not host), P1 start with 0/4 ready; accepted: P2 source change, host waves/difficulty, all ready, start (4 and 7 Shadowspawn on Hard), Victory, P2 after-match refused, back to the lobby, P3 leaves, P1 (host) leaves -> host is P2 |
| `m4-ui-saidar`, `m4-ui-saidin` | HUD states at 1920x1080: idle + controls, holding, shield + cooldowns, wave, behind view, help, fallen, defeat |

Difficulty / party scaling: wave size x0.45 / 0.65 / 0.85 / 1.0 for 1-4 players, x0.7 / 1.0 / 1.3
for Easy/Normal/Hard; blows on players x0.6 / 1.0 / 1.35 (solo Easy wave 1: 1 Shadowspawn; 4 players
Hard: 4, 7). Not verified: mouse hover/click in the menus (implemented on the game's HUD cursor;
no input on the invisible desktop), 1280x720 window (same scaling code, owner session), long names
in the lobby (fitted with an ellipsis in code; not exercised).

## Track B — One Power VFX

Spec and details: `docs/research/ONE_POWER_VISUAL_IDENTITY.md` §7.
* First person: source-white edge glow and threads, hand motes (saidin crackle, saidar glide),
  activation flare, release, cast burst, hit marker, Air Shield currents + absorb flash — the
  centre stays clear. M3.3's hidden-in-first-person problem is gone; own 3D effects show in behind view.
* Third person: aura rise/flare, threads at both hands, stronger light; weaves: Lance (gather,
  air core + source helix, impact), Air Shield (rings up, absorb ripple, end), Earth Shockwave
  (dust ring to radius, thrown chips, flash, hit puffs), Water Bind (stream + water coils + source
  knots, slackening, splash), Circle Lance (bigger); circles: stream member->leader, leader ring,
  invitation thread, link/unlink bursts.
* Network: one `CoopFxEvent` per event, simulated per client; no per-particle replication.

| Evidence | Observed |
|---|---|
| `m4-mp-vfx2` (4 players) | observer view of saidar/saidar/saidin at 420 uu: distinct motion; Air Shield; circle stream and leader ring; real wave: circle lance 45/60 dmg, bind, shockwave, lance hits |
| `m4-ui-*` | first-person states for both sources |

Not done: Fire and Spirit effects (no such weaves — spec only); exhaustion has text + state line,
no dedicated particle effect.

## Track C — lighting and remaster

* Moonlight sweep (courtyard, mean luma): original 12.4 -> 0.065: 15.6 -> 0.15: 19.5 -> 0.30: 26.0;
  covered passage unchanged. Co-op profile: **0.20**. F7 = original/remastered look, F8 = moonlight
  0.065-0.30, at run time (`WOTLOOK`, verified in the log: moon/normal maps/overrides off and on).
* Representative area: the Arena_05 courtyard, chosen by measured screen coverage
  (`c3-textures.json`): floor `TileFlor4341` 50-53 % of every view, carved pillars
  `PlasWall4390v6` 4-14 %, walls `StonWall4333v1` up to 10 %, border `StonBord4081` 1-2 %.
  Scan-guided reconstruction (M3.2 pipeline, CC0 Poly Haven `rock_surface` + `worn_rock_natural_01`,
  periodic Lanczos base, original low/mid frequencies kept; carved pillar: original detail kept
  whole, gentle grain/relief), 2048² albedo + aligned normal maps, BC7/BC5 caches (5.6 MB each).
  Descriptor relief re-balanced (ambient 0.55) after the first captures darkened the moonlit floor.

| Courtyard camera (mean luma) | original | moonlight 0.20 | remaster (moon + set) | neutral light |
|---|---|---|---|---|
| court-wide | 12.38 | 21.69 | 21.36 | 85.45 |
| court-close | 10.85 | 18.44 | 18.17 | 66.86 |
| court-side | 13.85 | 16.29 | 16.15 | 83.85 |
| court-back | 13.40 | 25.68 | 25.07 | 84.41 |
| floor close-up | 14.32 | 24.00 | 23.41 | 87.97 |
| pillar close-up | 14.61 | 17.36 | 17.27 | 83.53 |

Agent view (not approval): the moonlight is the large, immediately visible change at gameplay
distance (lit flagstones, crisp moon shadows, characters lit, sky and covered places dark); the
remastered set adds stone grain and sharper joints that read at close and mid range and is subtle
at the wide gameplay camera. "Original 1999 appearance" here is WoTD3D11Drv's original path
(OneXBlending, measured equal to D3DDrv within 2.9-3.8 mean error in M2), not the 1999 D3DDrv itself.
Not done: day/night/fog progression (C6), more materials, mesh normal maps for characters.

## Track D — stability, Mashadar, multiplayer

* **Fullscreen**: borderless mode in the renderer (`FullscreenMode=0`), no DirectDraw, no mode
  switch; start fullscreen 2560x1440 and F12 window <-> fullscreen verified on the invisible
  desktop (`m4-fs-borderless`, `m4-fs-f12`). The owner's original crash path could not be
  reproduced there; **visible-desktop verification pending** (`docs/research/FULLSCREEN_COMPATIBILITY.md`).
* **Off-screen window**: solved by the profile (`UseDirectDraw=False`, window sized to the primary
  monitor's work area: 1920x1080 on the owner's 2560x1440 monitor).
* **Mashadar** (`docs/research/MASHADAR.md`): validated in the co-op mode (wakes, grows 22-32
  segments, hunts, Spirit damage, kills, sinks at wave end) — 2 of 3 placements woke it; the other
  stayed asleep (defender ~620 uu away).
* **Multiplayer regression** (dedicated + 4 loopback clients, co-op profile, `mp-campaign.json`):
  all 11 scenarios ran, server ready, every client exit 0 (lobby: P1/P3 left on purpose), **0
  script errors**.

| Scenario | Observed (server log) |
|---|---|
| weaves | 57 real hit lines, 81 casts ok, Air Shield absorbed 37 times, 3 binds; wave 2 still running at the time limit |
| combat | 54 hit lines, 78 casts, 33 absorbs; wave 2 running at the limit |
| respawn | 17 respawn refusals during waves, restarts, **Victory** |
| circlecombat | circle formed, lead passed, circle lances; all 4 fell to the wave-2 Myrddraal -> **Defeat** (real fight) |
| range-noanswer-P4 | 3 rejected invites (range/composition), lead pass, invitation expiry |
| waves | P2 down during wave 2, 8 respawn refusals |
| defeat | all four down -> Defeat |
| circle-decline-P4 | 4 joins, decline, P2 disconnect, circle continues |
| vfx / vfx2 | effects replicated; vfx2 **Victory** |
| lobby | see Track A, **Victory** then back to the lobby |

Compared with M3.3 the scripted fights ended earlier in the fight: the preparation countdown now
waits until all test players have joined (8-10 s of the fixed time budget), and fights are real
(M3.3 weaves 8 kills in its window, M4 3). Lance accuracy is comparable (M3.3 26 hits / 35 aimed
casts, M4 20 / 30). Loopback only — no LAN or Internet claim.

## Performance (WoTD3D11Drv exit lines, `perf.json`)

| Run | Resolution | fps | frame p50/p95/p99 | max | CPU-busy p99 | GPU memory | private RAM |
|---|---|---|---|---|---|---|---|
| solo, real combat with every weave, moon + remaster + HUD (`m4-perf-solo-1920`) | 1920x1080 | 119.6 | 8.3/8.3/8.3 ms | 125 ms | 3.0 ms | 206 MB | 115 MB |
| same (`m4-perf-solo-2560`) | 2560x1440 | 119.3 | 8.3/8.3/8.3 ms | 231 ms | 3.9 ms | 260 MB | 133 MB |
| 4 channelers + circle + wave, clients 2-4 (`m4-mp-vfx2`) | 1920x1080 | 119.4-119.5 | 8.3/8.3/8.3 | 199-239 ms | 2.9-6.2 ms | 190-207 MB | 106 MB |
| client 1 of the same run (a screenshot every second) | 1920x1080 | 108.9 | 8.3/8.3/16.6 | 478 ms | 16.4 ms | 212 MB | 122 MB |

Spikes, not hidden: each solo session has two frames above 100 ms — the first Shadowspawn spawn of
the session (wave 1 start: their meshes/skins upload; 173 -> 125 ms at 1080p after preloading the
enemy classes, 231 ms at 1440p) and one at ~65 s (**unexplained**, 121-208 ms, no log event
nearby). Screenshot frames cost 115-125 ms each and F12 device re-creation ~650 ms (test
scripts only). GPU-timing percentiles were not sampled in these runs (no `WOT_GPU_TIMING_EVERY`).

## Storage

M4 evidence 0.68 GB after removing 393 BMP duplicates (2.47 GB); private `m4` 124 MB (remaster set
with DDS caches, gallery, JSON); scratch 0.05 GB; OFL fonts 1 MB. No new game copies, no models.
Asset registry: `docs/assets/registry.json` (83 entries, metadata only); captures index
`private\m4\captures.json`.
