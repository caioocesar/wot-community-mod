# AssetPipeline VFX in WoTD3D11Drv (Milestone 4.5, Track D)

Updated 2026-10-22. Labels: VERIFIED / LIKELY / UNKNOWN. The AssetPipeline repository was only read
(audit 2026-10-22) and its own session delivered the M7 packages; nothing there was modified.

## What AssetPipeline actually had (VERIFIED, read-only audit)

* AssetPipeline HEAD `a228481` (main) at the audit. VFX recipes `assetpipeline.vfx_recipe/1` (YAML:
  procedural materials, layers with techniques sprite_stream/burst/single, ribbon_trail, beam, light;
  phases cast/conjuration/execution/impact/dissipation). No textures, flow, noise or dissolve maps -
  all procedural.
* **5O-W** (`docs/MILESTONE_5OW_WOT_LEGACY_DELIVERY.md`, merged `224ecc1`): a numpy CPU bake per phase,
  additive on black, quantised to one 256-colour palette per flipbook (index 0 = black), 8-bit BMP
  frames + manifest `assetpipeline.vfx_legacy_ue1/1` (timing, animations, DrawScale, flight keys,
  light proposals, licensing) + `#exec` lines. One in-game run, **SoftDrv** 1024x768 in an isolated
  copy: conjuration, flight core, impact and the dynamic light worked; preparation/dissipation faint;
  close sprites not visible; the Arcane Weaving convergence core not visible. Never D3DDrv,
  WoTD3D11Drv or performance.
* Fireball v003: in-game on SoftDrv only; v004: exported, not validated in game.
* **The "purple square" was not a Wheel of Time defect**: AssetPipeline's Unity capture tool drew a
  trail ribbon whose material had been destroyed (URP magenta), fixed upstream in `45eb946`. No magenta
  artifact exists in the UE1 exports, and none was seen in WoTD3D11Drv.
* M7 (this milestone, by the AssetPipeline session, branch `feat/m7-assetpipeline-vfx`, merged here as
  `12a8308`): **Fireball v005** and **Arcane Weaving v004** (`__corebloom` = convergence core fixed with
  a baked bloom), profiles `ue1_stock` (P8 BMPs) and `ue1_wotd3d11`, each with engine-neutral true-colour
  atlases + `neutral/flipbooks.json` (`assetpipeline.flipbook_set/1`: additive, RGB without alpha, sRGB
  display-referred, grid/fps/loop per animation). Every artifact sha256-pinned in
  `integrations/assetpipeline/*/delivery_manifest.json`. Their in-game check: SoftDrv + D3DDrv in their
  own isolated copy.

## Versions, provenance and states used here

| Effect | Packages | Source recipe verdict (upstream) | This derivative | Licence |
|---|---|---|---|---|
| Fireball v005 | `vfx_shared_fireball_6c_v005__ue1_stock` (fallback frames), `__ue1_wotd3d11` (atlases) | owner ART_APPROVED (`aa_0143`, engine video) | PENDING review - approvals do not transfer | LICENSING_REVIEW_REQUIRED, procedural, no external or game inputs |
| Arcane Weaving v004 | `..._ue1_stock__corebloom`, `..._ue1_wotd3d11__corebloom` | owner ART_APPROVED (`aa_0142`, engine video) | PENDING | same |

Atlases are read in place from `<assetpipeline-outputs>\shared\m7_legacy_wot\`; the
consumed hashes are recorded in the build's `vfx-provenance.json` (private build assets) and checked on
every conversion (`verify_delivery.py`: OK for both, 2026-10-22).

## Compatibility layer (VERIFIED in the working copy)

1. `python -m wotlab vfx --assets <build assets>` - validation and conversion: schema checks
   (delivery, legacy, flipbook set), refuses deliveries that do not declare `contains_game_content=false`,
   verifies every consumed file's sha256, writes `CoopVfxAP.uc` (100 `#exec TEXTURE IMPORT` of the stock
   frames, groups `APFire`, `APSaidin`, `APSaidar`) and `HDTextures\WoTCoop.vfx.ini` (13 sets: atlas
   path, grid, frame size, frames, tint, desaturation). Unit tests on a synthetic delivery
   (`tests/test_vfx.py`, incl. a tampered artifact and a game-content flag).
2. WoTD3D11Drv: `vfx:<set>:<frame>` entries in the HD override index; the atlas is decoded once (WIC,
   cached, critical section - texture jobs run on a worker thread), the cell cropped, optionally
   desaturated (brightness-preserving) and tinted, then the normal mip/upload path. Log: "vfx flipbooks:
   13 set(s), 137 frame textures (atlases read in place)"; 76 frames loaded in the capture runs (async;
   first atlas 9 ms decode, then ~0.05 ms per frame).
3. Gameplay side (client-local visuals of server events): `CoopApFx` (availability, frames),
   `CoopFireStream` (AP path), `CoopWeaveForm` (new), the F3 toggle `ToggleVfx`
   (`CoopHUD.bClassicVfx`, saved in the user ini). Damage, duration, aim and authority are unchanged.

Supported: flipbook animation, additive-style blending (UE1 translucent: dst*(1-src) + src; the art is on
black), camera-facing sprites, per-particle size and brightness over life, tint/desaturation.
**Not implemented**: soft-particle depth fade, distortion, ribbons/filaments as geometry (the deliveries
contain baked flipbooks only), per-particle colour animation, lighting of the particles. The effects'
dynamic lights remain the M4.2 CoopLights (per-pixel, shadowed).

## Fire Stream (D6)

Fireball components re-timed for a held, aimed cone: the **puff** flipbook as flame tongues (frame by
each particle's life: kindling, billow, smoke; 0.45 -> 2.2-2.8 DrawScale), the looping **core** near the
hand (16 fps), the **conjuration** (prep/conj) at the hand when the stream starts, small **impact**
bursts every 0.16 s where the stream meets a wall, the **dissipation** when it ends; embers from the
ember frame. First-person rule kept: the root stays dim so the crosshair and targets remain readable.

## Saidin and saidar (D7)

`CoopWeaveForm` at the channeler's hands on every weave (replicated cast counter) and a smaller flare
when the Source is taken: strands converging into the core, motes drawn in. The weave art is cyan/purple
in AssetPipeline; it is desaturated and re-tinted (saidin 1.0/0.88/0.70 warm white; saidar
0.93/0.97/1.0 neutral white). Differences beyond colour: saidin 0.62 s, strands play faster, jitter and
flare unevenly, motes dart at random speeds; saidar 0.78 s, strands play steadily and orbit smoothly,
motes on one calm evenly spaced spiral. Timing compressed from the recipe's 1.65 s to gameplay length;
first person: low right of the view, smaller.

## Results

* Executed inside WoTD3D11Drv (VERIFIED): frames from the atlases, captures for saidin and saidar,
  first person and behind view, new vs classic at the same moments (gallery wot-m4.5, sections 3a/3b).
* Perf (VERIFIED, solo combat 1080p, everything on, no screenshots): 120.0 fps, p50/p95/p99 8.3 ms,
  max 16.2 ms, 0 frames > 40 ms; GPU memory 353 MB.
* Visual (agent's reading, not approval): the Fire Stream reads clearly fuller and hotter in first
  person; the weave forms are visible but modest, mostly noticeable in behind view; saidin vs saidar
  differ in motion more than in colour. ART approval: **PENDING_OWNER_REVIEW**.
