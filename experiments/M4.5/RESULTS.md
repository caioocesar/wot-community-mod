# Milestone 4.5 results - lighting stability, original ter'angreal, Source consequences, AssetPipeline VFX

Date: 2026-10-22. Everything below ran in the isolated working copy on the invisible desktop
(WoTD3D11Drv, 1920x1080 unless stated), multiplayer on loopback only. States: IMPLEMENTED /
ENGINE_VALIDATED / RUNTIME_VALIDATED / PERFORMANCE_VALIDATED / PARTIAL / BLOCKED / PENDING_OWNER_REVIEW.
**Nothing is ART_APPROVED.** Captures: AssetPipeline dashboard, gallery **wot-m4.5** (6 sections, 43 items).

| Track | State |
|---|---|
| A lighting stability | RUNTIME_VALIDATED (measured on fixed surfaces); PENDING_OWNER_REVIEW in play |
| B original ter'angreal | RUNTIME_VALIDATED (solo + 4-player loopback); PENDING_OWNER_REVIEW |
| C Source / detection / circles | RUNTIME_VALIDATED; detection is a documented gameplay adaptation |
| D AssetPipeline VFX | RUNTIME_VALIDATED + PERFORMANCE_VALIDATED in WoTD3D11Drv; PENDING_OWNER_REVIEW (and upstream review) |
| E environment | PARTIAL: two more route materials; modest at gameplay distance |
| F menu and HUD | RUNTIME_VALIDATED at 1280x720 / 1920x1080 / 2560x1440; PENDING_OWNER_REVIEW |
| Multiplayer regression | 13 scenarios x 4 clients: all servers exit 0, 0 script errors; LAN not tested (no second PC) |

## A - lighting that changed with the camera (`lighting_a45.py`, `docs/research/LIGHTING_STABILITY.md`)

Pitch-only sweeps at three fixed eyes, the same surfaces compared by rotation reprojection (FOV
calibration error 0.003). Two root causes, both VERIFIED and fixed in WoTD3D11Drv:
1. the level drawn with the **sky zone's scene-node constants** whenever sky was in view (camera ~5100
   units up): moon shadows, spell/relief light positions, ground mist and shadow casters jumped -> constants
   rebuilt per drawn node (`WoTEnsureFrame`, ADR-049);
2. **half-float depth in the AO buffer** -> false occlusion on pitched walls -> 32-bit.

Start area, looking up, owner's settings: median ratio of the same surfaces 0.739 -> 0.992, pixels more
than 25 % off 54 % -> 2.7 %. All poses and every A2 condition (AO, shadows, normal maps, moonlight, spell
lights, character shadows on/off, Light-Orb light): 0.984-1.012 (original renderer 0.986-1.000).
Rig hardening: runs whose viewer fell out of the world at start are detected and repeated.

## B - original ter'angreal (`docs/research/TERANGREAL_INTEGRATION.md`, ADR-050)

Audit from identifiers and default properties only. The items were picked up but invisible and unusable
(co-op HUD hid the hand; fire button rebound). Now: `G` uses / `H` selects; the server calls the game's
own `WOTPlayer.UseSpecifiedAngreal`. Verified: pickups from Arena_05's 30 spawn pools (Spirit Shield,
Absorb, Water Shield, Fireball), uses with charge changes (Absorb consumed, Water Shield 2 -> 1, Fireball
15 -> 14), by a solo player and by a network client. Compact panel (game icon, name, charges, keys,
resonance), separate from the nine weave slots. Resonance table (ter'angreal never amplify): Fireball
-15 % Fire weaves, Dart -7 % Air, Shield -12 % Air, elemental shields -12 % own element, Exploding Ward
-10 % Earth, Soul Barb -10 % Spirit; none for Air Burst, Absorb, information items.

## C - Source, detection, circles (`docs/research/SOURCE_AND_DETECTION.md`, ADR-051/052)

States released / embracing / holding / linked / exhausted / interrupted on the HUD; auto-embrace kept;
no drain for holding. Signature server-side; only Myrddraal sense it (adaptation), through the AI's own
`HearNoise`. Solo test: holding (35 %) not sensed at 1611 units; Air Shield flare (88 %) sensed - the
Fade went WaitingIdle -> SearchingUnNavigable without sight; the Trolloc at 1315 never reacted.
Circles (4-player `m45mp`): offers refused while released, accept deferred until embraced, release while
linked leaves the circle, freed members keep holding, auto-embrace never links.

## D - AssetPipeline VFX (`docs/research/ASSETPIPELINE_VFX.md`, ADR-053)

AssetPipeline M7 branch merged (text only; `verify_delivery.py` OK). `wotlab vfx` verifies and converts:
100 fallback frames, 13 atlas sets / 137 frame textures; WoTD3D11Drv draws the frames from the true-colour
atlases read in place (76 frame loads in a capture run, async). Fire Stream with Fireball v005
components; saidin/saidar weave forms from Arcane Weaving v004 (desaturated, own whites, own motion).
F3 compares with the classic effects. Network clients see each other's weave forms (vfx2, netmode 3).
The "purple square" was AssetPipeline's Unity capture tool, not WoT. Not implemented: soft particles,
distortion, ribbons.

## E - environment

Second block wall and window stone (next ~2 % each of the route views) with the M4.4 pipeline; route
captures original / M4.4 / M4.5. Modest at gameplay distance; the lighting fix is the larger visible
change. No modern meshes imported (BSP/mesh import of CC0 geometry not attempted - out of scope).

## F - menu and HUD

Cooperative Survival is the second main-menu entry (selections below it passed to the original code with
their original numbers); emblem + subtitle positioned from the measured fixed-pixel layout of the
original menu (aligned at all three resolutions). HUD: item panel at a fixed 64 px icon (the game's
status icon ignores the scale), F1 panel with the new keys.

## Multiplayer regression (`mp_m45.py`, dedicated server + 4 loopback clients)

weaves, combat, respawn, circlecombat, range-noanswer-P4, waves, defeat, circle-decline-P4, vfx, vfx2,
lobby, orb, m45mp: every server exit 0, **0 script errors** on servers and all clients; vfx2, m45mp and
weaves re-run on the final build (vfx2's circle forms again after a script fix). lobby: clients 1 and 3
end by the harness timeout - identical in the M4.4 campaign (they stay in the lobby), not a regression.
**LAN: not tested** (no second machine).

## Performance (no screenshots unless stated)

* Solo combat 1080p, everything on (AO high, shadows, spell lights, orb, new VFX): **120.0 fps, p50/p95/
  p99 8.3 ms, max 16.2 ms, 0 frames > 40 ms**; CPU busy p99 5.0 ms; GPU memory 353 MB (M4.4: max 19.5 ms).
* vfx2 (4 clients + server on one PC, 34 test screenshots): 114-119 fps, p99 8.3-10.4 ms (M4.4: 83-94 fps,
  p99 21-25 ms); max frames 216-256 ms at startup (loading) and at screenshots.
* AO buffer: +16 MB at 1080p. VFX atlas decode: ~9 ms once per atlas on the texture worker thread.
* 720p/1440p solo perf not re-measured this milestone (M4.4: same cap held at 1440p).

## Storage

Evidence of the day 8.6 GB -> 2.2 GB: every screenshot had been kept as BMP and PNG; 1099 duplicate BMPs
removed (PNG pixel-identical, sample checked) and the runner now deletes the BMP after converting.
New: build assets 11 MB, private m4_5 120 MB, gallery 8.7 MB. AssetPipeline atlases referenced in place
(no copies). Original install unchanged (276/276 files, size and time, 2026-10-22).
