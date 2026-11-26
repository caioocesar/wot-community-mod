# M4.9 World Remaster - audit and production plan (prepared in M4.8)

Updated 2026-10-24. Evidence: identifier-level audit only (`wotaudit maps|textures`, the package tables of Arena_05 and its
texture packages read with `tools/wotaudit/upkg.py`; no asset content opened or sent anywhere). Raw data:
`<cache>\scratch\m49\{maps,textures,arena05_textures}.json`.

## What the defence is played in

Arena_05 "Aridhol Awakens" (built on Mission_04 "Escape from Shadar Logoth"): one SkyZoneInfo, 7 WOTZoneInfo, 103 Light +
18 SunLight actors. It references **66 textures**:

| Package | Textures used | Role |
|---|---|---|
| MordethT | 55 | the architecture: stone walls, arches, domes, doors, windows, plaster, floors, grilles |
| NatureT | 3 | the sky (`Sky.SkyMod442`), sand rock, one more |
| ScottT | 1 | the distant mountains (`mountain2`) |
| ForsakenT | 2 | marble steps, a stone wall |
| DeveloperT | 3 | editor masks (clip / zone / sky portal - never seen) |
| others | 2 | a flare, black |

* **Resolution**: 59 of them at 256 px, 2 at 128, 4 at 64 (the masks and a flare), 1 at 16. **Every texture is P8** (256-colour
  palette): banding and flat colour are the main limit, more than the pixel count.
* **HD overrides present** (`workcopy\HDTextures`): **21 of 66**. Missing: the sky, the mountains, most MordethT walls, arches,
  domes, doors, windows and floors (40 of the architecture's), the ForsakenT steps/wall, NatureT rock.
* **Sky**: a single 256 px palettised texture on the sky zone's surfaces (SkyMod442) plus a 256 px mountain silhouette
  (mountain2) - what the player sees above the courtyard walls. The M4.5 sky-camera lighting fix (moonlight from the
  SkyZoneInfo, `MoonLight*` in WoTCoop.ini) is kept; nothing here changes it.
* Elsewhere (Mission_04 and the game): NatureT 131 textures (128 at 256+), ScottT 66 (45 at 256+), WOTDecorations 66 - **60 of
  the 66 props at 128 px or less**: the props and ornaments are the lowest-resolution part of the world.

## What the player actually sees (in-game captures, `experiments/M4.8/world_m49.py`, gallery wot-m4.8 section 5)

From the courtyard's centre where the defence is fought: looking up, **only a small misty opening of sky** (north) and a dark
vault (south); towards the horizon in all four directions, **walls, arches and the lit passage - no mountains**. The floor and
wall stone are much more legible in the current build than in the original look (the M4.4-M4.7 work). So the sky and the
mountains are a small part of the defenders' view; the architecture, its light and the props are most of it. The far views
(the path nodes farthest from the courtyard) found one open area, near (-10300, 4512): there the **overcast sky and the
distant mountains are fully in view** above battlements and a statue - the mountain silhouette visibly blurred (256 px
palettised `mountain2`), the sky and mountains identical in the current and the original look (never remastered). The other
far nodes sit in corridors. So the sky/mountain work (step 1) has one clear stage: that open area (and the players who walk
there between waves).

## Prototype done in M4.8 (owner: "improve the sky, more evidence")

* **Sky - kept**: `tools/wotlab/skyremaster.py` (original procedural work, periodic noise: tiles seamlessly) writes
  `NatureT.Sky.SkyMod442.png`, 2048 px true colour - an overcast night, three cloud layers, silver moonlit edges, starry
  rifts - installed as a WoTD3D11Drv HD override (the original look, F7, shows the old one: A/B in place). Copy in
  `<assetpipeline-outputs>\shared\sky\wot_sky_aridhol_night_v001`. Visible in the open area and the courtyard's
  small opening; a moderate change (the zone darkens the sky). PENDING_OWNER_REVIEW.
* **Mountains - rejected**: four procedural ranges were tried (aligned to the original mask's band: transparent above 44 % of
  the height, crest 44-56 %, opaque below - the only figures read from the original, as a per-row coverage statistic). In game
  each read worse than the original (a flat plateau edge, a wall of spikes, smooth pale mounds): the panorama polygons show a
  narrow, stretched slice of the texture, so the detail must be authored for that mapping. The override was removed; M4.9 needs
  real artwork (AssetPipeline) and the polygons' UV spans measured first.

## Which part to remaster first (the vertical slice)

**The courtyard of Aridhol where the defence is fought** (the M4.7 courtyard composition `CoopEnvironment`): every wave, every
capture and every owner review happens there; its sky and mountains are always in view. Not more close-up wall swaps: the
slice is the whole view from the defenders' position.

## Production plan (M4.9)

0. **Order revised by the captures**: the courtyard architecture and its light first (steps 2 and 4), the sky where the far
   views show it.
1. **Sky and distance** (small risk; visible from the open parts of the level, little from the courtyard): an original night sky for SkyMod442 at 2048 px true-colour
   (cloud layers with depth, a moon consistent with the M4.5 moonlight direction, sparse stars), an original mountain
   silhouette for mountain2 with atmospheric perspective (lighter, bluer with distance) and a soft horizon blend into the
   fog colour. Delivered as HD overrides (no map change). A/B with the original by toggling the override folder.
2. **The courtyard's architecture**: the 40 MordethT textures without an override, as one consistent material set (same
   texel density, same grade, normal + roughness from the AI material pipeline of M4.4, ADR in AssetPipeline), the arches,
   domes and doors first (silhouettes at gameplay distance).
3. **Props and ornaments** (WOTDecorations at <= 128 px): rubble, braziers, urns - higher-resolution textures; new geometry
   only where the M4.7 `CoopProp` system can place it (no map edits).
4. **Light and fog**: retune the 18 SunLights / moon and the night fog against the new sky (the existing ini values), and the
   Darkness wave of M4.8 against it (readable, not black).
5. **Characters**: the defenders' and Shadowspawn skins under the new light (materials, not models).
6. **Acceptance**: the same camera set as M4.7 `env_m47.py` (gameplay distance, first and third person, the whole view), A/B
   with the original, performance at 720p/1080p/1440p, owner review in the gallery; nothing ART_APPROVED by the session.

Production goes through AssetPipeline (versioned, hashes, approvals separate from licensing); original work only - nothing
derived from the game's textures is uploaded to any service.

## Risks

* P8 import: true-colour overrides only through WoTD3D11Drv's HD path (the software/engine path keeps the originals).
* Sky surfaces may tile or pan (zone settings): the replacement must tile seamlessly at the original's UV scale.
* Texture memory: 40+ textures at 1024-2048 px true colour - measure VRAM (the M4.4 budget) and keep mips.
