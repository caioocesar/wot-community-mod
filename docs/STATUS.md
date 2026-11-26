# Status

Updated: 2026-10-24 (Milestone 4.8; 4.7.3, 4.7.2, 4.7.1 below). Labels: VERIFIED · LIKELY · UNKNOWN · BLOCKED; experiments:
EXECUTED-PASS / EXECUTED-FAIL / BLOCKED.

## Milestone 4.7.3 - Balefire / Fogo Devastador

**COMPLETE + RUNTIME_VALIDATED (solo, boss rule, 4 loopback clients); look PENDING_OWNER_REVIEW; LAN not tested; perf measured at
1080p only.** The weave is command-only (`/cast balefire|fogodevastador`, `/stop`) and embraces the Source automatically. It drains
Power continuously and always ends: verified on stop, exhaustion, death, disconnect and the end of the defence. It is a thin white
liquid beam (flame volume kind 3, AssetPipeline profile ADR-158) with formation threads, and it stops at walls. Ordinary enemies
are unmade (white fade, no corpse, counted and attributed); bosses are burnt, and the last of their health is unmade; Mashadar is
immune. Every client draws every beam. Effects pass p99 1.76 ms at 1080p. Report `experiments/M4.7.3/RESULTS.md`; gallery
**wot-m4.7.3**. Also fixed for M4.8: an Elite Assault now always has its Myrddraal.

## Milestone 4.7.2 - multiplayer chat and slash commands

**COMPLETE + RUNTIME_VALIDATED (solo at 720p/1080p/1440p, 4 loopback clients); look PENDING_OWNER_REVIEW; LAN not tested.**
Translucent chat bottom left (Enter / Escape / history / Tab / wheel), gameplay keys suspended while typing (verified: typing 1 8
V G Q casts nothing), server-validated delivery (all, team, circle, whisper; rate limit), a 12-command registry routed to the
keys' own server functions, no console execution from chat. Report `experiments/M4.7.2/RESULTS.md`; gallery **wot-m4.7.2**.

## Milestone 4.8 - Cooperative Survival 2.0

**Gameplay COMPLETE + RUNTIME_VALIDATED (solo; Balefire regressions with 2 loopback clients); balance PARTIAL (see RESULTS);
PERFORMANCE_VALIDATED (720p/1080p/1440p, MSAA); silk threads and the new Balefire look PENDING_OWNER_REVIEW; LAN not tested.**
All eight archetypes in one real defence ended in Victory (Siege raiders took the Seal to 51 %, Purification cleansed, the Elite
came with support and its death made the rest waver, Mashadar woken and sunk, Survival timed out). **Fixed a crash**: the upgrade
screen closed the game whenever it opened after a wave (`b6b8356`). Rewards now vary; solo waves have a floor; navigation keeps
only reachable repositioning points; one death = one count (duplicates logged). Balefire: /release, linking under another leader,
Mashadar immunity and director accounting verified; now an outlined bar of incandescent fire, struck bodies kindle and flash.
Performance: 120 fps capped in every controlled run - the M4.7.3 "93.5 fps" was the capture run, not a regression. Threads: the
AssetPipeline silk sets (ADR-161) with F4 A/B against the M4.7.1 organic ones. M4.9 audit + plan, in-game world captures. Report
`experiments/M4.8/RESULTS.md`; galleries **wot-m4.8**, **wot-m4.7.3**.

## Milestone 4.7.1 - organic weaving, real fire, the Fireball, hit reactions

**Every item COMPLETE + RUNTIME_VALIDATED; flame cost PERFORMANCE_VALIDATED after the half-resolution march; everything visual
PENDING_OWNER_REVIEW, nothing ART_APPROVED; AssetPipeline sets LICENSING_REVIEW_REQUIRED; LAN not tested.** Verified in the working
copy (invisible desktop, loopback):
* **Organic threads**: AssetPipeline generator v4 (26 sets, delivery `strands_m471`, int_1f92b0e6a56d); WoTD3D11Drv draws each strand
  as six filaments (WOTSTRD2, instanced); every weave, the aura, links, the Lance's tether and wake; saidin warm/turbulent vs saidar
  neutral/harmonious side by side; F4 A/B. ADR-071.
* **Fire Stream** = ray-marched flame volumes (`WoTFlames.cpp`, half resolution, `WOTFLAMES 0..3`); **Fireball** tap / hold (or
  separate keys), server projectile with its own blast. ADR-072/073.
* **Hit reactions** (`CoopReact`): mass-scaled push, short stagger, 1.3 s recovery immunity. ADR-074.
* Perf (solo combat with stream + Fireballs, GPU timestamps): **1080p 119.9 fps p99 8.3 ms; 1440p 119.6 fps p99 9.8 ms, effects pass
  GPU p99 3.8 ms** (11 ms before the half-resolution march).
* MP: 13 scenarios x 4 loopback clients: every server exit 0, **0 script errors** (servers + 52 clients); filament patterns on every client; Fireball blasts and flame volumes seen on clients (`weaves`).
Report: `experiments/M4.7.1/RESULTS.md`; checklist `docs/reviews/M4.7.1_OWNER_REVIEW.md`; gallery **wot-m4.7.1**.

## Milestone 4.7 - local glow and distortion, MSAA soft particles, elemental gestures, the courtyard, stability

**Glow, distortion, MSAA soft particles COMPLETE + RUNTIME_VALIDATED + PERFORMANCE_VALIDATED; courtyard PARTIAL; spawn stall and
Myrddraal navigation COMPLETE; everything visual PENDING_OWNER_REVIEW, nothing ART_APPROVED; LAN not tested.** Verified in the
working copy (invisible desktop, loopback):
* **Local glow** of strands and globes only (two blur radii, before the HUD); **distortion** (Air Lance pressure + impact ring, heat
  over the Fire Stream, Shockwave pressure ring); both with INI/console switches. ADR-065/066.
* **Soft particles with MSAA** (multisampled depth target, MSAA shader variants). ADR-067.
* **Elemental gestures**: AssetPipeline generator v3 (Earth angular, Fire flame, Water flow, Spirit precise) as v002 of four families.
* **Courtyard of Aridhol** dressed client-side (rubble, skull torches with warm light, Mordeth's statue with a cold light): modest. ADR-068.
* **First-spawn stall** removed (sound packages preloaded; no frame > 40 ms at 720p-1440p); **Myrddraal** spawn/stuck rules. ADR-069/070.
* Perf (solo combat, everything on): **120.0 fps, p99 8.3 ms at 720p/1080p/1440p and 1080p MSAA 4x; max 29.3/18.5/15.1/13.5 ms**.
* MP: 13 scenarios x 4 loopback clients on the final build: every server exit 0, **0 script errors** (servers + 52 clients), all players on the co-op classes; strands and glow drawn on every client in every scenario that casts (respawn/defeat/lobby cast none; m45mp's P4 only uses a ter'angreal), globes on all 4 clients in the orb scenario, distortion on 26 clients.
Report: `experiments/M4.7/RESULTS.md`; checklist `docs/reviews/M4.7_OWNER_REVIEW.md`; gallery **wot-m4.7**.

## Milestone 4.6.1 - the owner's M4.6 playtest corrected: opaque Light Orb, first-person weaves, third-person camera

**All items COMPLETE + RUNTIME_VALIDATED; everything visual PENDING_OWNER_REVIEW (owner's M4.6 verdicts recorded: mouse
ART_APPROVED, orb and weaves REJECTED); LAN not tested.** Verified in the working copy (invisible desktop, loopback):
* **Light Orb** = an opaque shaded sphere impostor in WoTD3D11Drv (opacity 0.96, white heart, Source colour at the rim; light
  unchanged). ADR-061.
* **First-person weaves**: two-handed gestures at a focus below the crosshair (AssetPipeline strand generation v002, 12 sets,
  int_b8cd734ad8bf); the shield lattice no longer round the camera; ribbons fade before the camera, width capped. ADR-062.
* **Third person**: key **V** (decline a link moved to N), a smooth collision-aware shoulder camera in thin subclasses of the
  channeler classes, aim marker; Cooperative Survival > **Controls** (key, distance, shoulder, smoothing). ADR-063.
* Renderer fixes: AO went below black over dark smoke (white/cyan/green blocks, since M4.3); network clients drew no strands /
  globes / co-op spell lights after the map change (class pointer cached in the front end). ADR-064.
* Mouse regression 44/44 at three resolutions; co-op key profile repaired (A was unbound, LMB was strafe-left).
* MP (13 scenarios x 4 clients, before the client fix): 0 script errors, all players on the co-op classes.
Report: `experiments/M4.6.1/RESULTS.md`; checklist `docs/reviews/M4.6.1_OWNER_REVIEW.md`; gallery **wot-m4.6.1**.
Python tests: 136 OK.

## Milestone 4.6 - mouse in every menu, Light Orb globe, the weaves re-woven from AssetPipeline strands

**A RUNTIME_VALIDATED, B RUNTIME_VALIDATED, C RUNTIME_VALIDATED, D RUNTIME_VALIDATED + PERFORMANCE_VALIDATED (distortion
not implemented), E PARTIAL - everything visual PENDING_OWNER_REVIEW, nothing ART_APPROVED; LAN not tested.** Verified in
the working copy (invisible desktop, loopback):
* **Mouse in every menu** (`WoTCoop.CoopConsole`, set by the co-op profile): original main/Controls/Hardware/key-binding
  screens and every co-op screen - hover, click, value clicks, right-click back, wheel; Windows cursor windowed, drawn
  cursor fullscreen; camera never turns in a menu; no weave from the closing click. 36/36 checks at 1280x720/1920x1080/
  2560x1440, real WinDrv mouse messages at 125 % DPI, lobby and results clicked in a listen session. ADR-055.
* **Light Orb = a clean globe** (no rays/arcs/trail; threads only while forming; contracts when it ends), light 2.0 /
  reach 1200: +25 % on the same stone, +37..40 % visible gain. ADR-056.
* **Woven strands**: WoTD3D11Drv draws GPU ribbons from 16 AssetPipeline strand sets (new export
  `assetpipeline.strand_set/1`, produced by this session in AssetPipeline, delivered sha256-pinned by `asset-cli
  integrate` int_4a8f12ca9395); every weave re-woven with its own shape, saidin without lightning, first-person formation
  readable; F3 compares with M4.5. ADR-057/058/060.
* **Soft particles** (AO-base depth, per-sprite distance): verified with a fixed sprite in the floor. ADR-059.
* **East quarter**: seven more materials; small share of those views (the area mostly shows the earlier sets already).
* MP regression 13 scenarios x 4 clients: all servers exit 0, **0 script errors**, every client draws the others' strands.
* Lighting stability: M4.5 values kept. Perf solo 1080p: **120.0 fps, p99 8.4 ms, max 19.1 ms**, strands 0.04 ms CPU;
  720p/1440p hold the cap.
Report: `experiments/M4.6/RESULTS.md`; checklist `docs/reviews/M4.6_OWNER_REVIEW.md`; ADR-055..060; gallery **wot-m4.6**.
Python tests: 132 OK (incl. strand shaders offline compile, `wotlab.strands`).

## Milestone 4.5 - lighting stability, original ter'angreal, Source consequences, AssetPipeline VFX

**A RUNTIME_VALIDATED, B RUNTIME_VALIDATED, C RUNTIME_VALIDATED, D RUNTIME_VALIDATED +
PERFORMANCE_VALIDATED, E PARTIAL, F RUNTIME_VALIDATED - everything visual PENDING_OWNER_REVIEW, nothing
ART_APPROVED; LAN not tested.** Verified in the working copy (invisible desktop, loopback):
* **Lighting no longer changes with the camera**: two renderer causes found and fixed - the level was
  drawn with the sky zone's scene-node constants when sky was in view (moon shadows, light positions,
  mist jumped), and AO depth was half float. Same surfaces, look-up in the start area: 0.739 -> 0.992;
  all poses/conditions 0.984-1.012 (original renderer 0.986-1.000). ADR-049.
* **Original ter'angreal work in co-op**: pickups from the map's spawn pools, `G` use / `H` next through the
  game's own `UseSpecifiedAngreal` on the server (charges change; also for a network client); compact
  panel with the game's icons, separate from the nine slots; element "resonance" (no amplification).
  ADR-050.
* **Holding the Source matters**: states on the HUD (embracing, interrupted), circles only while holding,
  release leaves the circle; **magical detection** by Fades only (documented adaptation) through the AI's
  own HearNoise - verified against a Fade and a Trolloc. ADR-051/052.
* **AssetPipeline VFX in WoTD3D11Drv**: branch merged (text only, sha256-pinned); `wotlab vfx` validator/
  converter; renderer draws the frames from true-colour atlases read in place; Fire Stream with Fireball
  v005, saidin/saidar weave forms from Arcane Weaving v004; F3 new/classic. ADR-053.
* **Menu**: Cooperative Survival second, emblem + subtitle (3 resolutions). ADR-054. **Environment**: two
  more route materials (modest).
* MP regression 13 scenarios x 4 clients: servers exit 0, **0 script errors**. Perf solo 1080p everything
  on: **120.0 fps, p99 8.3 ms, max 16.2 ms**; 4 clients on one PC 114-119 fps (M4.4: 83-94).
* Storage: 6.4 GB of duplicate BMP screenshots removed; the runner no longer keeps them.
Report: `experiments/M4.5/RESULTS.md`; checklist `docs/reviews/M4.5_OWNER_REVIEW.md`; ADR-049..054;
gallery **wot-m4.5**. Original install unchanged (276/276, 2026-10-22). Python tests: 128 OK.

## Milestones 4.2-4.4 - Light Orb, dynamic spell lighting, AO, shadows, atmosphere, route remaster

**M4.2 COMPLETE technically, M4.3 COMPLETE technically (SSGI assessed, not built - ADR-047), M4.4
PARTIAL (LAN, Mashadar on network clients and the real-desktop session need the owner) - everything
visual PENDING_OWNER_REVIEW; the owner has not played M4/M4.1/M4.2-4.4.** Verified in the working copy
(invisible desktop, loopback):
* **Light Orb** (key 8, ninth HUD slot): one per player, follows/hovers, recast dismisses, ends on
  expiry/fall/departure, saidin restless vs saidar ordered woven orb; four-player run: never two orbs per
  player, every client sees and unravels them.
* **Per-pixel spell lights** in WoTD3D11Drv (CoopLight via reflection) on BSP and characters, normal
  maps included, with **omnidirectional shadows** (level + characters); every weave lights its event;
  engine-light fallback (F10 compares with the 1999 method). Corridor luma 22.9 -> 45.3 with the orb.
* **Ambient occlusion** (GTAO-style, baked light only, F6 off/low/high): clean contact occlusion, ~7 %
  mean darkening at night (subtle by design), ~2 ms GPU at 1080p with character shadows.
* **Character moon shadows** (camera-centred dynamic map, F11). **Ground mist** per wave + lights
  glowing in it; **ambience** (mist wisps, ash).
* **Route remaster**: six more materials (~52 % of the route views) start area -> passage -> courtyard;
  modest at gameplay distance in the dark (+3..11 % local detail), recognisable patterns kept.
* **Fixes**: respawned players had no weaves since M2; replicated effects were torn off on clients
  (wards/fires/binds never ended there - LIKELY since M4.1).
* MP regression on the final build (orb, weaves, respawn, lobby, vfx2): all exits 0, **0 script errors**
  on server and 20 clients (loopback only). Perf 1080p solo combat, everything on: **120.0 fps, p99
  8.3 ms, max 19.5 ms, no frame > 40 ms** (features off: max 23.0 ms).
* Captures in AssetPipeline's dashboard, gallery **wot-m4.4** (75 images).
Report: `experiments/M4.4-remaster/RESULTS.md`; checklist `docs/reviews/M4.4_OWNER_REVIEW.md`; ADR-043..048.
Original install unchanged (276/276, 2026-10-21). Python tests: 125 OK (incl. offline HLSL compile).

## Milestone 4.1 - player experience, visual remaster, co-op polish

**Track A PARTIAL, Track B PARTIAL, Track C PARTIAL, Track D PARTIAL - every visual result
PENDING_OWNER_REVIEW; the owner has not played M4 or M4.1 yet.** Verified in the working copy
(invisible desktop, loopback):
* New weaves **Fire Stream** (key 6, sustained aimed cone, Fire damage ticks) and **Spirit Ward**
  (key 7, ground ward: blows x0.6, healing, sears Shadowspawn): server-authoritative, replicated,
  with VFX, sounds, HUD slots; real kills incl. a Myrddraal; used by 4 players in the MP regression.
* HUD: 8 slots, refused casts flash the slot and say why, exhaustion effect, ward timer, Mashadar
  proximity warning (not re-validated in game), F1 lists the new keys.
* Lobby explains why the match cannot start and announces departures/host hand-over (compiled; no
  lobby screenshot of the new lines yet). Solo/duo take lighter blows; respites heal.
* Night mist: renderer distance fog (`WOTLOOK FOG`), eased per wave by the HUD (moonlit grey, no tint),
  heavier with Mashadar, F9 on/off; late-wave darkening reduced from -0.62 to -0.18.
* Frame spikes explained: the M4 >100 ms frames were the test clients' screenshots; screenshot-free
  run 120.0 fps, max frame 15.5 ms, 0 frames > 40 ms.
* MP regression: 11 scenarios x 4 clients, all exit 0, 0 script errors (loopback only).
* Not done: remaster beyond the courtyard (waits for the owner's verdict), fullscreen/alt-tab/DPI and
  mouse menus on the real desktop, LAN, Mashadar on network clients, polish of the four M4 weaves.
* Captures: gallery `<cache>\private\galleries\wot-m4.1\` (also shown in
  AssetPipeline's dashboard as an external evidence gallery - owner-authorized, ADR-042).
Report: `experiments/M4.1-coop/RESULTS.md`; checklist `docs/reviews/M4.1_OWNER_REVIEW.md`.
Original install unchanged (276/276, 2026-10-20). Python tests: 119 OK.

## Milestone 4 — co-op experience, One Power VFX, visual remaster, stability

**Track A COMPLETE technically, Track B COMPLETE technically, Track C PARTIALLY_COMPLETE, Track D
PARTIALLY_COMPLETE — every visual result PENDING_OWNER_REVIEW; nothing approved.** Verified in the
working copy (invisible desktop, loopback):
* Front end without console: launcher + own INIs (player's untouched), Cooperative Survival screen
  (host/join, saidin|saidar, name), host settings (players, difficulty, waves, Mashadar), join by
  address with errors on screen, four-player lobby (server-authoritative: own source/ready only,
  host-only options/start, host hand-over), results with fight again / back to the lobby.
* Graphical HUD (generated art, OFL glyph fonts): power, source, state, abilities with key, cost
  and cooldown, shield timer, health, wave/enemies, party/circle marks, link prompt, fallen cause,
  victory/defeat, controls panel.
* One Power: first-person edge glow/threads/hand motes, saidin vs saidar motion, third-person aura
  rework, weave VFX for Lance/Shield/Shockwave/Bind/Circle Lance, circle streams and leader ring,
  via one replicated event per effect.
* Lighting: co-op moonlight 0.20 (visible: courtyard luma 12 -> 21); F7 original/remastered and F8
  moonlight at run time (`WOTLOOK`). Courtyard remaster set (floor, wall, carved pillar, border).
* Stability: borderless fullscreen + F12 (invisible desktop); window sized to the monitor; Mashadar
  in the last wave validated (wakes, hunts, kills, sinks).
* Multiplayer: 11 scenarios incl. lobby and VFX, 4 clients, 0 script errors (loopback only).
* Performance: 119.3-119.6 fps, p99 8.3 ms at 1080p/1440p with everything on; two >100 ms frames
  per session (first enemy spawn; one unexplained) — see RESULTS.
* **Open**: owner play session (fullscreen on the real monitor, mouse in menus, 1280x720, art
  review), real LAN, Mashadar seen by clients, day/night progression, more remastered areas.
Report: `experiments/M4-coop/RESULTS.md`. Gallery: `<cache>\private\m4\review\index.html`.
Original install unchanged (276/276).

## Milestone 3.3 — renderer scalability, unified lighting, One Power visuals, co-op front end

**Track A COMPLETE, Track B COMPLETE (mesh normal mapping = prototype), Track C COMPLETE
technically, Track D COMPLETE as feasibility — artistic approval of the moonlight and of the
saidin/saidar visuals PENDING owner review; nothing approved.** Verified in the working copy:
* Renderer: all-BSP normal-mapped CPU 0.886 -> 0.223 ms/frame (per-facet light selection +
  static-light cache, identical within 1/255); background HD/material loading and a baked
  BC7/BC5/BC4 DDS cache (`wotlab texcache`) remove load stalls (PNG sync 349 ms -> no frame above
  the screenshot frame; DDS load 5-6 ms; BC5 maps 4x smaller); 128 material slots; 100 synthetic
  2048² materials at 119.7 fps, 608 MB GPU (2.1 GB uncompressed); profiling lines (CPU-busy/GPU
  percentiles, spikes with causes, memory). The recurring 120-340 ms "unexplained" outliers since
  M3.1 are the screenshot command.
* Lighting: optional moonlight (`MoonLight*`, off by default) with GPU shadow maps from the level
  model on BSP and characters: outdoor +12-26 % luma, covered places 0-5 % (the M3.2 fill leaked
  +28 % into the covered C2 passage); +0.13 ms GPU, +64 MB. Mesh normal-map prototype
  (`MeshNormalMapping`, off) works with a diagnostic map.
* **Fix**: config booleans were never switchable off (engine bit masks) — earlier
  "`NormalMapping=False` restores the original path" (M3.2) was never true; now verified.
* One Power: saidin (~4750 K warm white, turbulent) / saidar (~6300 K neutral, smooth) auras and
  the Air Shield visual; replicated to all 4 loopback clients.
* Front end: "Cooperative Survival" in the original main menu -> original arena server screen
  (`GameClass = CoopGame`) -> co-op session starts (subclasses only, no game file changes).
* Multiplayer regression: 8 M2 scenarios + new `vfx`, dedicated server + 4 loopback clients, all
  pass (no LAN claim).
* **Owner verdict after playing (2026-10-15): REJECTED as perceptible experience** — "não deu pra
  perceber, não fez diferença, faltam indicativos visuais e de UI". Causes: own aura/shield hidden
  in first person (bOwnerNoSee), moonlight far too faint (+2-4/255), HUD only small text.
* Owner session on the real desktop (after the report): works windowed with
  `UseDirectDraw=False` (WinDrv parks the window off-screen otherwise, any renderer); 120 fps
  steady. **Fullscreen with WoTD3D11Drv crashes in WinDrv — open defect (blocker for players).**
Gallery: `<cache>\private\m3_3\review\index.html`. Report:
`experiments/M3.3-renderer/RESULTS.md`. Original install unchanged (276/276).

## Milestone 3.2 — normal mapping + scan-guided retexturing (same surface)

**Track A (renderer) COMPLETE, Track B (CC0 scan reconstruction) COMPLETE, Track C (review
package) COMPLETE — candidates SUBMITTED for owner approval; nothing approved.** WoTD3D11Drv
gained optional per-texture material descriptors (`HDTextures\<texture>.material.ini`: albedo,
tangent-space normal map, relief lighting, planar projection; INI `NormalMapping`), exact
per-facet tangent frames for BSP surfaces, and a lightmap-preserving relief term whose
direction comes from the level's light actors (engine reflection). Verified in the working copy:
no descriptor = bit-identical to the M3.1 DLL; tangent audit on every BSP orientation and the
camber facets; 60 s at 119.7 fps, GPU span unchanged, +22.4 MB per 2048 normal map. Three
candidates from Poly Haven CC0 scans (`rock_surface`, `worn_rock_natural_01`; provenance in
`docs/research/SCAN_GUIDED_RETEXTURING.md`) keep every region's colour (ΔE ≤ 0.7) and layout.
Agent view: clearly better under neutral light and at close/oblique range in the real level,
modest at gameplay distance in the dark lighting; recommended for review: C2 + normal map +
improved lighting + ridge UV remap (non-destructive fix of the camber-ridge seam, no map edit).
Gallery: `<cache>\private\m3_2\review\index.html`. Report:
`experiments/M3.2-materials/RESULTS.md`. Original install unchanged (276/276).

## Milestone 3.1 — artistic reconstruction of the same surface

**Technical milestone COMPLETE; artistic acceptance REJECTED (agent visual review — owner
may overrule; nothing approved).** Stage A structure (periodic stone watershed, measured
light mortar network, border strip cols 1..67) drives region-masked native-2048 FLUX.2 klein
passes, frequency-limited luminance-dominant detail transfer, per-region colour and a
partition-of-unity seam blend. Three distinct candidates C1/C2/C3 (C2 = agent pick for owner
review) rendered through HDTextures on six identical Arena_05 floor cameras plus unlit
panels at 1080p (with original, M3 A2, M3 B) and 1440p — all EXECUTED-PASS (verified in the
working copy). Improvement is visible only at close range; at gameplay distance under the
dark lighting the versions are hard to tell apart. Found: M3 A2/B carry a 1-px wrap seam;
M3's oblique pose missed the material; a camber-facet UV seam exists in the original.
Renderer: world-space locator, decode/mip timing split, mip filter without `powf`
(mips 141-150 -> 64-68 ms; 1 differing byte of 5.6 M). Review gallery:
`<cache>\private\m3_1\review\index.html`. Report:
`experiments/M3.1-retexturing/RESULTS.md`. Original install unchanged (276/276).

## Milestone 3 — source-preserving HD surface experiments

**Technical experiments EXECUTED; artistic acceptance PENDING. No production-quality
art success claimed.** Source `MordethT.SurfaceFloor.StonStre4801c1` (256 P8): Real-ESRGAN
restoration (A/A2), reference-conditioned local FLUX.2 klein (B/B2), procedural frequency
reconstruction (C). Six equivalent-camera 1080p runs on the actual lightmapped Arena_05
surface, 2x2/4x4 panels, mip proof (floor mip1, magnified panel mip0), original/A2 at 1440p
and 60-second GPU-memory observations all exit 0. A2 and B submitted for owner review;
native-2048 B2 rejected for colour/layout drift. A2/B have 1024 learned pixels enlarged
to 2048, not native-2048 learned detail. Texture loading introduces a measurable stall.
Full report/evidence paths: `experiments/M3-retexturing/RESULTS.md`; reproduction: its README.
No pack, PBR renderer, cloud service or AssetPipeline modification. Working-copy HD override
removed after tests; normal renderer INI restored. Original install remains unchanged.

## Repository

| Item | State |
|---|---|
| Repository | Published 2026-11-26 as an audited subset of the maintainer's private development repository; the private history is not published ([legal.md](legal.md), [README](README.md)) |
| Local path | `<repo>` (folder "Wheel of Time Mod" in the maintainer's workspace) |
| Tests | `python -m unittest discover -s tests -t .` → 125 tests OK (M4.4, 2026-10-21, ~6 s; HLSL compile test needs d3dcompiler_47); M4.1 119 |
| Commit guard | `.githooks/pre-commit` active (`core.hooksPath`); own `.uc` allowed only under `experiments/packages/`/`mod/` with the original-work header |

## Original installation

`<game-dir>` — **not modified, never executed**. Re-verified at the end of Milestone 2
(2026-10-14): 211 files SHA-256-identical to the Milestone 0 inventory, the other 65 (no hash in
the inventory) identical in size and modification time, no extra files — 276/276.
Re-verified after M3 and before/after M3.1 and M3.2 (2026-10-15) with the same result; the working copy's source `MordethT.utx`
also remains SHA-256-identical. See private `m3/original-verification.json`.

## Working copy

`<cache>\workcopy` — robocopy of the install, verified 276/276 SHA-256,
marked `.wotlab-workcopy`. Copy-only changes: `WoT.ini` (windowed 1024×768, StartupFullscreen,
EditPackages/ServerPackages for our packages, renderer chosen by the active profile, extra
`OpenGLDrv.MaxLogTextureSize=11`), `dxcfg.ini` `display=windowed`, our compiled `WoTMod*.u`,
`WoTCoop.u`, `WoTModB3.u`, `WoTModM2.u`. `MordethT.utx` was **restored** to the original (SHA-256 equal) on
2026-10-13. Profiles add/remove third-party or our own native DLLs (`wotlab profile apply`).
Milestone 2: active profile **`d3d11`** (`WoTD3D11Drv.dll`, `[WoTD3D11Drv.D3D11RenderDevice]`
settings, `[Engine.Player] ConfiguredInternetSpeed=10000`); `WoTModA.Tests.T512` repainted as a
mip probe (our own test texture; backup in `backup\m2-probe\`); empty `HDTextures\` folder (test
overrides moved to `evidence\m2-c3-overrides-used\`).

## Milestones

| Milestone | State |
|---|---|
| 3.2 — normal mapping + scan-guided retexturing (one surface) | **Tracks A/B/C COMPLETE; candidates submitted for owner approval (none approved)**: material descriptors, tangent-space normal mapping (BSP), relief lighting from level lights, CC0-scan C1/C2/C3, neutral + real-light captures 1080p/1440p, ridge UV remap. `experiments/M3.2-materials/RESULTS.md` |
| 3.1 — artistic reconstruction (one surface) | **Technical COMPLETE; artistic REJECTED by agent review (owner decides)**: structure-guided C1/C2/C3, identical-camera 1080p/1440p captures, mip proof, loader speed-up, gallery. `experiments/M3.1-retexturing/RESULTS.md` |
| 3 — AI retexturing / visual comparison | **Technical experiments EXECUTED; artistic PENDING**: three methods, five HD trials, same-camera actual-floor and tiling evidence, measured performance; A2/B review candidates, B2 rejected. `experiments/M3-retexturing/RESULTS.md` |
| 0 — read-only audit | DONE (see `docs/audits/`, `docs/research/`) |
| 0.5 — controlled PoC | **Validated**: B0, A, C, D, E EXECUTED-PASS; F EXECUTED for original D3D + dgVoodoo2 D3D11/D3D12; darknovismc DX11 BLOCKED (acquisition). Details: `docs/MILESTONE_0_5_RESULTS.md`, `experiments/F-renderers/RESULTS.md` |
| 1 — graphics research | DONE: A1 GPU audit; A2 Smooth Motion **AWAITING OWNER ACTION**; A3 DLSS researched; A4 RTX Remix **BLOCKED** for the original renderer; B1 renderers researched; B2 **first step EXECUTED-PASS** (own render device loads, 2048 px delivered); B3 EXECUTED (pipeline OK, stand-in not an art improvement). `docs/research/NVIDIA_TECHNOLOGIES.md`, `docs/audits/HD_TEXTURE_SUPPORT.md` |
| 1A — co-op survival | **Prototype EXECUTED-PASS on loopback** (waves, victory/defeat, revive, HUD, saidin/saidar, circles with consent, shared casting, dissolution; dedicated + listen, 4 clients). `experiments/M1A-coop/RESULTS.md`. Not tested between machines |
| 2 — Track A, D3D11 renderer | **A1 done for all observable features, A2 done, A3 one improvement (HD overrides)**: `WoTD3D11Drv` renders WoT matching the original D3DDrv (pixel error 2.9–3.8), 2048×2048 mip0 on screen, 66 MP client runs stable. Mashadar not observed. `experiments/M2-renderer/RESULTS.md`, `docs/audits/D3D11_RENDERER_RESULTS.md` |
| 2 — Track B, co-op | **B1 done, B2 done, B3 three weaves done, B4 prototype**: LOS aiming, real hits/kills logged, respawn rule explicit and verified, circle range/re-link/expiry/hand-over/backlash, Earth Shockwave / Water Bind / Air Shield hit real enemies in 4-player MP; night = darkening only (needs review). Loopback only. `experiments/M2-coop/RESULTS.md` |
| 2 — Track C, AI materials | **Research done, prototype done (not art)**: Remix 1.6 unreleased until 2026-10-23, its ComfyUI integration needs a separate install; local FLUX.2 klein + `wotlab pbr` + Blender + in-game base colour work end to end; result not artistically acceptable. `docs/research/RTX_REMIX_COMFYUI.md`, `AI_MATERIAL_PIPELINE.md`, `experiments/RTX-Remix-ComfyUI/RESULTS.md` |

## Key verified capabilities

| Capability | Label |
|---|---|
| Own UnrealScript packages compile (shipped UCC) and run in the GOG `WoT.exe` | VERIFIED |
| New game types, replicated actors, client→server RPCs | VERIFIED |
| Dedicated (`UCC server`) and listen servers; 4 simultaneous players (loopback) | VERIFIED |
| Server-authoritative AI wave spawning in MP; AI hunts players; damage/kills replicate | VERIFIED |
| New weave via subclassing (damage, element mask, charges, cooldown, MP replication) | VERIFIED |
| Mutators active at runtime | VERIFIED |
| Texture replacement (in place) and new textures up to 2048 px (import) | VERIFIED |
| D3DDrv effective texture cap 256×256; SoftDrv uses 2048 | VERIFIED |
| Textures are always 8-bit paletted (24-bit input quantized) | VERIFIED |
| OpenGlDrv crashes on startup | VERIFIED (failure) |
| LAN/Internet play between machines, firewall, master server | UNKNOWN |
| dgVoodoo2 2.87.5 D3D11/D3D12 output (headless via emulated windowed card, MP clients, 1080p–4K, AF/MSAA) | VERIFIED |
| Game runs too fast above 200 real fps; frame limiter ≤ 200 fixes it | VERIFIED |
| 256×256 texture cap is inside WoT's D3DDrv (persists on every D3D wrapper) | VERIFIED |
| darknovismc DX11 renderer compatibility | BLOCKED (official sources not automatable; needs owner download) |
| 256 px cap = compile-time `MAX_TEX_SIZE` in `D3DDrv.dll` | VERIFIED |
| Original OpenGlDrv runs on modern NVIDIA with our `wotgl32` shim; textures up to 1024 | VERIFIED (blue cast + particle blending artefacts) |
| Our own render device (`WoTProbeDrv`) loads, runs a session, receives 2048 px textures; `FTextureInfo` = Unreal 226 layout | VERIFIED |
| WoT engine interface = Unreal 226 + 7 Legend `UObject` virtuals, larger `URenderDevice`/`UViewport`/`UClient` | VERIFIED |
| RTX Remix with the original renderer | BLOCKED (D3DDrv submits XYZRHW vertices; dgVoodoo cannot feed Remix) |
| DLSS-SR/DLAA | needs our own renderer (LIKELY feasible later); DLSS-FG not pursued (D3D12 + Reflex) |
| NVIDIA Smooth Motion with dgVoodoo D3D11 | UNKNOWN — awaiting owner test (hardware supports it) |
| UCC's 24-bit texture import quantizes poorly (ΔE 4.95); offline 8-bit import is exact | VERIFIED |
| Co-op survival game type, channeling, circles over the network | VERIFIED (loopback) |
| Our D3D11 render device runs WoT (world, HUD, lighting, particles, decals, flash) like the original D3DDrv | VERIFIED (same-camera metric + visual) |
| Textures up to 2048×2048 rendered at mip0 by our renderer | VERIFIED |
| True-colour HD texture overrides (`HDTextures\*.png`, RGBA8) | VERIFIED |
| Optional material descriptors + tangent-space normal mapping on BSP surfaces (WoTD3D11Drv) | VERIFIED (one material, Arena_05; meshes not supported) |
| Level light actors readable by the render device through reflection (121 in Arena_05) | VERIFIED |
| D3D11 device on 4 simultaneous MP clients (loopback), 103–106 fps with netspeed 10000 | VERIFIED |
| MP clients are capped at netspeed/64 fps by the engine (WoT default 2600 → 40 fps) | VERIFIED |
| Mashadar rendering on the new device | UNKNOWN (could not trigger Mashadar) |
| Weaves hit real AI enemies in waves (lance, circle lance, shockwave; bind and shield affect them) | VERIFIED (loopback) |
| WoT's MP `Dying` state does not respawn on fire; respawn handled by `CoopGame` | VERIFIED |
| Coloured night/dawn grading through the engine view flash | VERIFIED as not workable (components below ~0.03–0.04 dropped); darkening works |
| RTX Remix 1.6 / "ComfyUI Version 2" | announced for 2026-10-23, not released (VERIFIED 2026-10-14) |
| RTX Remix ComfyUI nodes in the AssetPipeline ComfyUI | BLOCKED by dependency pins (pydantic) — separate install required |
| Local AI base colour (FLUX.2 klein) → PBR maps → Blender → in-game | VERIFIED technically; artistically rejected (lead review) |
