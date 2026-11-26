# Woven strands, soft particles and the re-woven weaves (Milestone 4.6, Tracks C/D)

Updated 2026-10-22. Labels: VERIFIED / LIKELY / UNKNOWN. Art: **PENDING_OWNER_REVIEW**; strand data
**LICENSING_REVIEW_REQUIRED** (procedural, AssetPipeline), not production-ready.

## Why M4.5's effects were not noticed (diagnosis)

* The weave forms were flipbook sprites 0.6-0.8 s long, small, desaturated, placed low and right in first person
  (`CoopWeaveForm`): readable in behind view, nearly invisible in play.
* Lance, Shield, Shockwave, Bind, Ward and the circle links still used the M4 sprite effects; only Fire Stream
  had new art.
* Saidin's threads everywhere were crackling arc sprites (texture swaps every 0.06 s) - read as lightning.
* No effect had structure in depth: camera-facing sprites cannot braid, wrap a target or lie on the ground.

## Renderer: GPU ribbons (`native/wotd3d11drv/WoTStrands.cpp`)

* Data: `HDTextures\WoTCoop.strands.bin` (`wotlab strands`), one structured buffer (16 patterns, 80k float4,
  1.3 MB): control points per strand per time key (x y z width, world units), opacity/head/tail per key, colour/
  phase per strand; a 104-byte record per pattern (counts, timing, material).
* Instances: `CoopStrandFx` actors (client-local, never replicated) read through the engine's reflection every
  frame - pattern id, time, alpha, three scaled axes, tint, width scale, seed, flags.
* Vertex shader: Catmull-Rom along the points, linear between the two time keys, camera-facing expansion,
  width >= 4 px (thinner strands widen and dim by sqrt of the ratio), no CPU geometry. Pixel shader: core at the
  thread's own width + inner glow + broad halo, pulses flowing along the strand, flicker for turbulent sets, the
  visible window [tail, head] with a bright leading point, soft fade against the scene depth. Additive,
  depth-tested (no depth write).
* When: the first canvas tile of a frame (no span buffer, Z = 1) - found with the `WOT_TRACE_FRAME=<n>` call
  trace: scene node -> surfaces -> world sprites (span, depth) -> first canvas tile -> canvas -> unlock. The pass
  restores exactly what `Lock` bound (render targets, input assembler, VS constants, shadow maps, raster state).
* Console `WOTSTRANDS [0|1|RELOAD]` (reply `strands=1 patterns=16 ... look=remaster`; the effects check it and
  keep their sprites when strands are not drawn - other renderers, F7, `WeaveStrands=False`).
* Cost (VERIFIED, `perf_m46.py`): <= 5 instances / 23 ribbons / 10k vertices in solo combat, 0.04-0.06 ms CPU per
  frame with strands; one draw call per instance.

## Soft particles (D5)

World sprites (span buffer, translucent/modulated) carry a flag and their own fade distance (a quarter of the
sprite's world width, 3..`SoftParticleDistance`=24 units, so small stones and sparks keep their edges);
`Scene.frag` fades them by the view-depth difference to the opaque scene (the AO base target's depth, now bound
whenever AO, soft particles or strands need it). Blended batches read that target as a texture (t10) instead of
writing it - one render-target switch per change between opaque and blended batches. VERIFIED with a fixed
sprite half sunk into the floor: hard straight cut without, smooth fade with (`soft_m46.py`). Limits: a sprite
drawn before the surfaces behind it in the same frame cannot fade against them (hardware depth test still
applies); off with MSAA (no depth target). INI `SoftParticles`, `SoftParticleDistance`.

## Distortion (D6): investigated, not implemented

The renderer has a scene-colour copy only inside the optional upstream bloom (off in the owner's profile). A
heat/pressure distortion needs a mid-frame copy of the scene colour before the effects and a refracting pass -
feasible (same insertion point as the strands) but not done this milestone, to keep the renderer stable; the
Lance shows pressure as opening rings instead. Proposed for M4.7.

## AssetPipeline strand export (D3/D4) - the contract

`assetpipeline.strand_set/1` (AssetPipeline `docs/CONTRACT_STRAND_SET.md`, module `asset_pipeline.vfx.strands`,
branch `feat/m46-strand-export`): engine-neutral polylines per time key, local frame +X forward / +Y left / +Z up,
centimetres; widths, opacity, visible window, colour, phase, material hints, provenance (recipe and code sha256),
licensing. Ten compositions in two motion styles (turbulent: uneven timing, opposite swirls, large irregular
bends; fluid: synchronised, smooth helices). Sixteen generic recipes; previews; tests (5). Delivered by
`asset-cli integrate` (int_4a8f12ca9395, text-only, sha256-pinned, `integrations/assetpipeline/strands_m46/`); the
sets are read in place. `wotlab strands --delivery ...` re-validates (stdlib), checks the pins, converts
cm -> units and packs. Tests `tests/test_strands.py`.

## The weaves (new look; F3 = M4.5)

| Weave | Formation (at the hands) | Execution / sustain | Other layers |
|---|---|---|---|
| Source embraced | arcs closing on the hands (orbit, turbulent/fluid) | - | aura: saidin smooth warm threads instead of arcs |
| Air Lance | braid twisted and released forward (others, behind view); a knot of threads in first person | helix trail of woven threads on the projectile, pressure rings opening along the path, impact ring | pale travelling light |
| Fire Stream | cone of threads (others); knot in first person | cone held round the root, a long fire-tinted helix flowing along the stream (widening), denser Fireball v005 puffs | warm light, embers, impacts |
| Air Shield | knot | lattice of great circles drawn round the body, then held turning slowly; a blow flares it; widens as it ends; in first person only formation + flares | faint air streaks |
| Earth Shockwave | knot | threads driven into the ground ahead, racing out to the weave's radius | dust, thrown stones, light |
| Water Bind | knot | a braided water-tinted thread from the hands to the target, then a coil wound tight round the target, flowing, loosening and sinking in the last second | water motes |
| Spirit Ward | knot | rings and interlaced circles traced on the ground, held counter-turning; flares when it sears a Shadowspawn; widens as it fades | rising Spirit motes, silver light |
| Circle link | - | a braid of threads arching member -> leader, pulses flowing to the leader, brighter when the leader casts | leader ring (soft motes) |
| Light Orb | arcs closing on the orb's point | the globe (LIGHT_ORB_SPEC.md) | - |

Colours: the Source's white (saidin 1.0/0.91/0.78, saidar 0.94/0.97/1.0) with a 35-60 % element cast (Air pale,
Fire warm, Earth amber, Water sea-green, Spirit silver) - never primarily yellow or blue. Network: nothing new is
replicated; every strand is spawned on each client from the replicated cast counter and slot, the replicated
effect events and the replicated weave actors (shield state, bind, ward, fire stream, circles).

## First-person readability (C2)

Formation plays 22 units ahead of the camera, 8 below the crosshair, 0.55-0.85 scale - large enough to read,
clear of the crosshair; helices seen end-on read as a coiled spring, so in first person the Lance and the Fire
form as a knot (others still see the braid/cone); the shield lattice is hidden from its owner except while it
forms and when struck; the Lance's pressure rings start 220 units out; the Fire's threads are dimmer in first
person. Evidence: `experiments/M4.6/weaves_m46.py` (saidin/saidar x new/M4.5, 29 tagged captures each).
