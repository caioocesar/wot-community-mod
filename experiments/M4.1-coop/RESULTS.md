# M4.1 - player experience, visual remaster and co-op polish: results

Date 2026-10-20. Hardware: RTX 5060 Ti 16 GB, 120 fps cap. Everything below ran in the marked working
copy on the **invisible desktop** (verified in the working copy unless labelled otherwise). **The owner
has not played M4 or M4.1 yet** (newest working-copy logs before this session were M4's own,
2026-10-16 00:04); every visual result is **PENDING_OWNER_REVIEW**. Original install re-verified at
the end: 276/276 (211 SHA-256-identical, 65 size+mtime-identical, no extra files; private
`m4_1/original-verification.json`).

Review: play checklist `docs/reviews/M4.1_OWNER_REVIEW.md`; captioned captures in the gallery
`<cache>\private\galleries\wot-m4.1\` (`index.html`, and `gallery.json` for
AssetPipeline's dashboard - see "AssetPipeline dashboard" below). Local only, never publish.

| Track | Status |
|---|---|
| A - co-op experience, menus, HUD | **PARTIAL** - HUD feedback and lobby explanations done and verified; menu journey with the mouse, 720p/1440p HUD checks and the owner's play session still open |
| B - One Power VFX | **PARTIAL** - Fire Stream and Spirit Ward complete (gameplay + VFX + HUD + MP); existing weaves and circle visuals unchanged from M4 |
| C - environment, lighting | **PARTIAL** - night-mist progression implemented in the renderer and driven per wave; remaster NOT extended (waits for the owner's verdict on the M4 courtyard) |
| D - Mashadar, MP, stability, performance | **PARTIAL** - frame spikes explained; 11-scenario MP regression passes; Mashadar proximity warning added (not re-validated in game); fullscreen/alt-tab on the owner's desktop and LAN still need the owner |
| Artistic approval | **PENDING_OWNER_REVIEW** for everything |

## B5 - new weaves (gameplay proposals, not canonical weave names)

| | Fire Stream (key 6) | Spirit Ward (key 7) |
|---|---|---|
| What | a cone of flame poured for 2.4 s, follows the caster's aim, press again to stop | a woven ring on the ground at the caster's feet for 9 s, radius 300 uu |
| Rules (server) | 9 Fire damage per 0.2 s tick x Fire affinity (saidin 1.15, saidar 0.9) to every Shadowspawn in a ~28 deg cone within 760 uu that the caster can see; stops on fall, release, exhaustion, link under another leader | defenders inside: every blow x0.6 (any kind, distinct from the Air Shield's mostly-ranged reduction) and +3 health per 0.5 s; Shadowspawn inside: 5 Spirit damage per 0.5 s; one ward per channeler |
| Cost / cooldown | 28 / affinity, 7 s | 30 / affinity, 16 s |
| Network | one replicated actor (caster, source, compressed aim, end flag); flames, embers and source threads simulated per client; warm dynamic light | one replicated actor (source, radius, time left); knots, rising Spirit motes and the source's dome threads per client; pale light |
| Feedback | slot pulses while pouring, start/hit bursts (fire, smoke, embers), the game's own fireball sounds | ward timer bar, silver rim at the bottom of the screen while inside, absorb ripple and SpiritShield sounds |

Verified in game (solo, real Shadowspawn): saidin run - 4 Fire Streams, 7-15 hits each, 3 kills
including the Myrddraal (310 hp), Victory; ward refusal on cooldown and the ward's damage cut
(10 -> 6) and healing logged. First captures were rejected by the agent and redrawn: flames read as
pale tan spikes (fire colour lost its saturation in the sRGB encode) and the ward glyphs read as
floating badges; the second version uses linear-light fire colours and ring-less woven knots.

## A2 - HUD

* 8 ability slots (Source + 7 weaves; keys from the real bindings), Fire/Ward icons (atlas 512x1024).
* **Refused casts are visible**: the pressed slot pulses red and the reason shows above the bar
  ("NOT ENOUGH POWER (12/28)", "NOT READY YET", "EXHAUSTED - THE SOURCE IS OUT OF REACH",
  "NO SHADOWSPAWN IN SIGHT", "LINKED - ..."), replicated per player (`FailSerial`/`FailReason`).
* Exhaustion: dimmed view (25 %), sagging grey threads at the bottom, an exhaustion icon. The first
  version used `CoopUI.Shade` with the wrong meaning (it takes the light KEPT) and blacked out the
  screen - caught in the captures and fixed.
* Mashadar proximity warning (icon, distance in metres, dark pulse at the edges) when a Mashadar
  trailer is within 1100 uu. **Not re-validated in game this session** (no Mashadar run).
* F1 controls list the new keys (6, 7, F9).

## A3 - solo and group balance

* Damage taken by players x0.8 solo, x0.9 duo (on top of difficulty); wave sizes unchanged (M4 party
  scaling x0.45/0.65/0.85/1.0).
* Every respite heals living defenders to full (logged: "respite heals P1 68 -> 100").
* Observed: with an inflated test wave (WaveBase 5-6) a scripted saidar player lost wave 2 on Easy;
  the scripted saidin player won. Scripted players do not dodge; balance needs the owner's play.

## A4 - lobby

The lobby says why the defence cannot start ("Cannot start yet - not ready: P2, P4"), or who is
expected to start ("waiting for P1 (host)"), and shows the last arrival/departure; a disconnect is
announced to everyone with the new host. Verified on the final build (`m41-mp-lobby`, 4 clients):
the remaining clients receive "P3 has left the defence. P1 is the host." and then "P1 has left the
defence. P2 is the host."; refusals unchanged (P3 start refused - not the host; start refused 0/4
ready). **The new on-screen lines have not been captured in a lobby screenshot yet.**

## C4 - night mist (atmosphere between waves)

* Renderer (`WoTD3D11Drv`): exponential distance fog in the scene pixel shader, by blend mode
  (opaque blends to the fog colour, additive fades, modulated goes neutral), console command
  `WOTLOOK FOG <density> [start] [max] [r g b]`, off in the original look (F7). The material
  constant buffer is now also refreshed once after every feature is switched off (no stale state).
* Game (`CoopHUD`): moonlit, untinted grey mist that thickens wave by wave (density 0.00045 ->
  0.0012, opacity 0.45 -> 0.75), heavier while Mashadar hunts, lifts at dawn, dark after a defeat;
  the moon eases from 0.20 to 0.15 over the waves; eased over seconds. F9 = mist on/off (only the mist).
* The M2 view darkening (-0.62 in the last wave) buried the moonlight; with the renderer mist it is
  -0.18. Other renderers keep the old darkening.
* A first version used a mist darker than the scene and was imperceptible (luma 22.6 -> 20.2); a
  red-fog diagnostic proved the path (frame mean 242/0/0), then the mist was made lighter.

| Same camera (corridor), mean luma | frame | far end | far-end contrast (std) |
|---|---|---|---|
| mist off | 10.5 | 9.1 | 8.7 |
| wave 1 | 16.5 | 21.3 | 4.9 |
| last wave | 26.9 | 34.2 | 2.6 |
| Mashadar | 29.4 | 35.7 | 2.2 |
| original look (F7) | 7.1 | 6.8 | 5.6 |

Agent view (not approval): the progression is visible at normal brightness; the Mashadar mist washes
the far corridor out strongly (reduced once already). Remaster of new areas: **not done** - the M4
courtyard has no owner verdict yet and the brief forbids scaling art before its quality is shown.

## D3 - frame spikes

| Run (1920x1080, solo, real combat) | fps | p50/p95/p99 | max | CPU-busy p99 | frames > 40 ms |
|---|---|---|---|---|---|
| `m41-perfquiet-1920` (3 waves, 21 casts, 4 Fire Streams, **no screenshots**) | 120.0 | 8.3/8.3/8.3 ms | **15.5 ms** | 7.5 ms | **0** |
| `m41-solo-saidin` (11 logged screenshots) | 118.0 | 8.3/8.3/8.3 ms | 140.2 ms | 4.7 ms | 11 |

The spikes are the screenshot command (11 spikes = 11 logged `screenshot requested` lines, 124-140 ms
each). **Both M4 ">100 ms" frames are explained**: the test clients take an automatic screenshot at
the start of the first wave (M4 attributed that frame to the first spawn) and at `ClientExitTick - 2`
= 65 s with `ExitAfter=70` (M4's "unexplained ~65 s" spike). Wave spawns, weaves and the mist cost no
visible frame time. Tool: `spikes_m41.py`; scenario `CoopTest=perfquiet`.

## D4 - multiplayer regression (dedicated + 4 loopback clients, co-op profile)

All 11 M4 scenarios on the M4.1 build: server ready, every client exit 0 (lobby: P1/P3 leave on
purpose), **0 script errors on the server and on all 44 clients**. `weaves` now also casts the new
weaves: 2 Fire Streams (9 fire hits) and 3 Spirit Wards (3 sears), 78 real hits, Victory. Others:
combat 41 hits/86 casts; respawn, circlecombat, vfx2, lobby reach Victory; defeat reaches Defeat.
Loopback only - **no LAN or Internet claim**. The lobby text and solo balance were compiled after this
campaign, so `weaves` and `lobby` were repeated on the final build: all clients exit 0 (lobby: P1/P3
leave on purpose), 0 script errors; `weaves` 4 Fire Streams with 27 fire hits, 78 real hits, no ward
this time (no Shadowspawn came within the test player's 600 uu trigger), wave 2 still running at the
time limit; `lobby` Victory and back to the lobby. Summary: private `m4_1/mp-campaign.json`.

## Not done / open

* Owner play session: all ten review areas (checklist); fullscreen, alt-tab, second monitor, DPI and
  mouse in the menus on the real desktop (needs permission to open a window there).
* LAN between two machines; Mashadar seen by network clients; Mashadar warning in game.
* Remaster beyond the courtyard; mesh normal maps; HUD at 720p/1440p captured.
* Existing weave polish (Lance/Shield/Shockwave/Bind) and circle visuals: unchanged from M4.

## AssetPipeline dashboard

On the owner's explicit authorization (2026-10-20, exception to "do not modify AssetPipeline") a
generic, read-only "external evidence galleries" view was added to AssetPipeline (separate commit
there: ADR-123, commits `5c94ced`, `51093e7`, `b900da0` on its main, pushed); it reads `gallery.json`
manifests (`evidence-gallery/1`) from folders listed in its gitignored `workspace.local.yaml`. This
repository only writes the manifest and reduced JPEGs into the private cache (`gallery_m41.py`).
Verified over HTTP on the live server (127.0.0.1:8770 only): gallery `wot-m4.1` valid, 5 sections,
33 images, images served as image/jpeg, an unlisted file is 404. Open
`http://127.0.0.1:8770/#/galleries` (Ctrl+F5 once). Not checked in a browser by the agent.

## Storage

M4.1 evidence 298 MB after removing 162 BMP duplicates of PNG screenshots (was 1.3 GB); gallery
9.9 MB; build assets 7.4 MB; M4 renderer backup 0.5 MB (`backup/m41`). No new game copies, worktrees
or models.
