# M4.2-M4.4 - dynamic spell lighting and Light Orb, advanced rendering, route remaster: results

Date 2026-10-21. Hardware: RTX 5060 Ti 16 GB, 120 fps cap. Everything below ran in the marked working
copy on the **invisible desktop** (verified in the working copy unless labelled otherwise). Another
project's Unreal automation run shared the CPU during part of the session. **The owner has not played
M4, M4.1 or M4.2-4.4**; every visual result is **PENDING_OWNER_REVIEW**. Original install re-verified at
the end: 276/276 (211 SHA-256-identical, 65 size+mtime-identical, no extra files; private
`m4_4/original-verification.json`).

Review: checklist `docs/reviews/M4.4_OWNER_REVIEW.md`; captioned captures in AssetPipeline's dashboard
(`http://127.0.0.1:8770/#/galleries`, gallery **wot-m4.4**, 6 sections, 75 images; files in
`<cache>\private\galleries\wot-m4.4\`, local only).

| Milestone | Technical | Artistic |
|---|---|---|
| M4.2 - Light Orb, dynamic spell lighting, VFX, HUD, MP | **COMPLETE** (loopback MP only) | PENDING_OWNER_REVIEW |
| M4.3 - AO, dynamic shadows, SSGI assessment, atmosphere, particles | **COMPLETE** for AO / shadows / atmosphere; SSGI assessed, not built (by decision) | PENDING_OWNER_REVIEW |
| M4.4 - route remaster, polish, MP, performance | **PARTIAL** - route remastered and measured; Mashadar on network clients, LAN and real-desktop session still need the owner | PENDING_OWNER_REVIEW |

## M4.2 - Light Orb

* Weave **Light Orb** (gameplay proposal, Fire + Air), **key 8**, a ninth HUD slot (no existing weave
  moved): cost 22 / affinity, cooldown 20 s, 30 s, one per player; weaving it again dismisses it (no
  cost, not a refusal). Server-authoritative (`CoopWeaveOrb`, `CoopLightOrb`): ends on expiry,
  dismissal, the caster's fall or departure; replicated state = caster, source, time left (half-seconds),
  end flag and reason. Motion, threads, trail and light are simulated per client: above and beside the
  shoulder, follows the facing (not the pitch), eases after the caster, hovers, never enters walls (trace),
  dims inside ~10 degrees of its owner's crosshair; first and third person.
* Look: saidin = warm-white heart (5200 K), restless broken threads on irregular orbits, crackling arcs,
  a slight flicker; saidar = neutral-white heart, ordered sphere of smooth threads on two interlaced rings,
  steady. Formation (threads drawn from the hands, ring), last three seconds waver, dissolution (threads
  spring loose). New original sprites (`OrbSaidin/OrbSaidar`, `SaidarThread0-3`, icon), unit-tested to
  stay whites (saidin warm < 1.35 R/B, saidar neutral).
* HUD: slot 8 "Light" with cost, cooldown, a remaining-time bar over the slot, active glow;
  "Light Orb dismissed" / "fades" / "unravels as you fall"; refusals as M4.1 (red pulse + reason).
  Verified at 1280x720, 2560x1440, 1920x1080 and the F1 panel at 720p (`hudres` scenario).

## M4.2 - dynamic spell lighting (renderer + weaves)

* **Per-pixel spell lights** in WoTD3D11Drv: every `CoopLight` actor (client-local, never replicated) is
  read through the engine's reflection from the level's actor list (validated; object iteration as the
  fallback) and lit per pixel on lightmapped BSP and lit meshes (characters, Trollocs, Myrddraal,
  props), normal maps included: windowed inverse-square falloff with a source radius, slight wrap,
  specular, and a highlight shoulder so a light at a wall never burns it white. Up to 4/8/12 lights
  (`SpellLightQuality` 1/2/3), `SpellLightIntensity`. The engine does not light them (no double light);
  with any other renderer, in the original look (F7) or with **F10** the same values drive the engine's
  own 1999-style dynamic light instead - the comparison is per pixel vs. 1999 method.
* **Shadows of spell lights**: omnidirectional maps (6 faces of a Texture2DArray, 1024 px, two
  shadowed lights) from the level model and the meshes drawn in the previous frame (characters cast).
* Weaves: Light Orb (shadowed), Fire Stream (warm flickering light riding the flames, stopped short of
  walls, shadowed), Spirit Ward (soft silver light gathered over the ring), the embrace (faint source
  light around the channeler), Water Bind (restrained sea-green on the target), Air Lance (pale, dim
  travelling highlight - never warm), Air Shield (faint pale light). Every weave event (cast, impact,
  shield absorb, shockwave dust, bind, ward, fire hit, link) flashes a short light through `CoopFx`.
  Lights are destroyed with their effect (no retained light actors).
* Measured: corridor frame mean luma 22.9 without the orb, 45.3 with it (per pixel); the old engine
  method floods the corridor (56.1). Tuning: the first version blew close walls to white and was too large
  on screen; final orb ~0.68 lightmap units at 100 uu, 0.22 at 300, 0.07 at 600, nothing past 1000.

## M4.2 - fixes found on the way (real multiplayer bugs since M2/M4.1)

* **Respawned players had no weaves** ("has no weave" in M2, M4 and M4.1 logs): a fall drops the
  inventory and weaves were only given at login. Now re-granted on every restart (`GiveWeaves`, no
  duplicates). Verified: P3 falls, rises and weaves again (`m42-mp-orb`, `m44-mp-respawn`).
* **Replicated effect actors were torn off on clients**: WoT's `Effects` replicates once by default
  (`bNetTemporary`), so later changes (end flag, time left) and the server's destruction never reached
  clients - client-side Spirit Wards, Fire Streams and Water Binds most likely never ended there
  (LIKELY for the history; verified now for the orb: client unravel events 0 -> 4 per client after the fix).
  `bNetTemporary=False` on CoopLightOrb, CoopWard, CoopFireStream, CoopBindEffect.

## M4.3 - ambient occlusion

`WoTAmbientOcclusion.cpp`; details `docs/research/AMBIENT_OCCLUSION.md`. Scene MRT (baked lighting +
linear depth, opaque pipelines only) -> horizon-based integration after GTAO (Jimenez 2016: per-pixel
slices, max horizon per side with distance falloff, cosine-weighted analytic integral against the
projected normal reconstructed from depth) -> depth-aware 9-tap separable blur -> reverse-subtract of
`(1 - ao^1.8) * intensity * baked lighting`. AO darkens only the baked lighting and the moon's open-sky
share - never moonlight direct, spell lights, effects or the HUD. No temporal filter (screen-fixed noise:
no flicker with a still camera). Off with MSAA.

* Presets: **F6** off / low (2 slices x 4 steps) / high (4 x 8, default), `AOIntensity` 0.85,
  `AORadius` 72; `WOTLOOK AO`, `WOTLOOK AOVIEW 1|2` (occlusion / depth view).
* Validated depth and normal reconstruction through the buffer views: clean contact occlusion at
  wall-floor junctions, steps, balustrades, block corners; no black outlines; no noise after the blur.
* Measured (controlled A/B, mist and orb off, three views): mean frame darkening 1.5 / 0.8 / 0.0 luma
  levels (~7 % at night), p95 4-5, p99.5 9-12 levels in creases. **Subtle in the dark streets by
  design** - it only removes baked light; most visible in moonlit and lamp-lit places.
* GPU cost (route rig, 1920x1080, GPU timestamps): span p50 0.34 ms (M4.1 features) -> 2.44 ms with AO
  high + character shadows + the route set (original look 0.28 ms). Frame stays at 120 fps.

## M4.3 - dynamic shadows

* Characters, Trollocs, Myrddraal and props cast **moon shadows**: a camera-centred orthographic map
  (3000 uu, 2048 px, ~1.5 uu/texel) of the mesh polygons drawn last frame, multiplied into the static
  level moon map; receivers = BSP and lit meshes (normal offset + slope bias). `CharacterShadows`.
* Spell-light shadows (above) include characters. **F11** = dynamic shadows on/off.
* Limits: the local player's own body is not drawn in first person and so casts nothing there; meshes
  outside the view last frame do not cast; the static map's ~3 uu/texel stays for buildings.

## M4.3 - SSGI and ray tracing

Assessed, not built (ADR-047, `docs/research/SSGI_FEASIBILITY.md`): the AO pass already provides depth,
reconstructed normals and the baked-lighting buffer an SSGI would sample, so a one-bounce screen-space
prototype is feasible (~1-2 ms more at 1080p). Not built because the baked lightmaps already contain the
level's bounce light (double counting), the scenes are dark (little energy to bounce), and screen-space
light vanishes at the screen edge. DXR / D3D12 is a separate research topic; no backend was started.

## M4.3 - atmosphere and environmental particles

* **Ground mist**: an exponential height layer on top of the M4.1 distance fog (`WOTLOOK GROUNDFOG`),
  its floor following the ground the player stands on (slowly): faint while preparing, rising wave by
  wave (density 0.0018 -> 0.004, 75 -> 110 uu thick), heavy and creeping with Mashadar (0.0065, 150 uu,
  80 %), lifting at dawn, heavy after a defeat.
* **Spell lights glow in the mist** (single scattering along the view ray), scaled by the mist; the
  own orb at the shoulder is excluded (it veiled the whole view in the first version).
* **Ambience** (`CoopAmbience`, client-local): 22 low moonlit mist wisps and 18 ash motes recycled
  around the player, more wave by wave and with Mashadar, never in the player's face; hidden in the
  original look and with F9.

## M4.4 - remastered route

`route_m44.py`. Route = the way the waves come: courtyard exit -> carved passage hall -> start area
(ramparts, balustrades). Texture coverage measured on six rig cameras (flat-hue method of M4):
**BlokWall4060** 22 %, **StonDoor4846c** 8.8 %, **StonBase4800** 7.1 %, **TileFlor4335** 5.9 %,
**TileFlor4001** 4.5 %, **StonBord4082** 4.0 % (~52 % of every route view, none in the courtyard set).
Rebuilt with the M4 identity-first pipeline (CC0 Poly Haven rock scans, original low/mid frequencies
kept; the door stone treated like the carved pillar), 2048 px albedo + normal maps, BC7/BC5 caches;
installed next to the courtyard set (10 materials in total).

| Route camera | original look | M4.1 baseline | M4.4 | local detail (HF energy) orig / M4.1 / M4.4 |
|---|---|---|---|---|
| court-exit | 10.67 | 13.95 | 13.40 | 1.08 / 1.69 / 1.61 |
| passage | 13.39 | 14.09 | 13.48 | 1.40 / 1.50 / 1.57 |
| start-north | 12.52 | 13.31 | 12.44 | 0.98 / 1.31 / 1.30 |
| junction | 9.81 | 13.71 | 13.15 | 1.73 / 2.62 / 2.66 |
| start | 14.25 | 19.73 | 18.82 | 1.78 / 2.71 / 2.97 |
| start-side | 16.86 | 20.68 | 19.65 | 2.05 / 2.85 / 2.79 |
| passage floor (closer) | 12.13 | 12.73 | 11.86 | 1.27 / 1.35 / 1.50 |

(mean luma; the "original look" is WoTD3D11Drv's original path, measured equal to D3DDrv in M2.) Agent
view, not approval: the patterns, cracks and borders stay recognisable; stone grain and relief read
at close and mid range and in the orb's light; at gameplay distance in the night the change is modest
(+3..11 % local detail where the set dominates), the moonlight and the lights remain the large changes.
One rig run was mis-framed (scoreboard, displaced camera) and was repeated.

## Multiplayer (dedicated server + 4 loopback clients, final build)

| Scenario | Result |
|---|---|
| orb | 7 orbs, 7 ends (expiry, dismissal x2, fall, departure, session end), never more than one per player, a double press = dismiss + refusal, P3 rises and weaves again; every client formed and unravelled the orbs |
| weaves | 78 real hits, 93 casts, Fire Stream, binds, shields, Victory |
| respawn | refusals during the wave, restart in the respite, no "has no weave" |
| lobby | P1/P3 leave on purpose, hand-over, Victory |
| vfx2 | circle formed, VFX, Victory |

All server and client exits 0 (lobby leavers excepted by design), **0 script errors** on the server
and on all 20 clients. Summary `private/m4_4/mp-campaign.json`. Loopback only - **no LAN claim**;
Mashadar on network clients not re-validated (needs the long `mash` scenario; left for the owner session).

## Performance (1920x1080, solo real combat, no screenshots, `perfquiet`)

| Run | fps | p50/p95/p99 | max | CPU-busy p50/p95/p99 | GPU process memory |
|---|---|---|---|---|---|
| everything on (orb, spell lights + shadows, AO high, character shadows, mist, ambience, 10 materials) | 120.0 | 8.3/8.3/8.3 ms | 19.5 ms | 3.5/5.8/6.8 ms | 288 MB |
| AO, shadows and spell lights off (`perfquiet-off`) | 120.0 | 8.3/8.3/8.4 ms | 23.0 ms | 3.1/4.8/6.2 ms | 264 MB |

No frame over 40 ms in either run. GPU cost from the rig (above): ~2.1 ms for AO high + character
shadows at 1080p. 720p/1440p not separately measured for perf (1440p scales the AO cost ~1.8x).

## Storage

Evidence of this session 376 MB after removing 199 BMP duplicates; private `m4_4` 161 MB (route set
sources, maps, DDS); gallery 26 MB; build assets 7.7 MB; M4.1 renderer backup 0.5 MB (`backup/m42`).
No new game copies, worktrees or models.
