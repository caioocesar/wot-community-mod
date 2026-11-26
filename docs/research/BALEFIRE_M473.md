# Balefire / Fogo Devastador (Milestone 4.7.3)

Updated 2026-10-23. ADR-076. Results: `experiments/M4.7.3/RESULTS.md`; gallery **wot-m4.7.3**. Art: PENDING_OWNER_REVIEW.

## What it is in play

* **Command only, always there.** `/cast balefire` or `/cast fogodevastador` starts it, `/stop` or `/stop balefire` ends it
  (`CoopChat` registry, M4.7.2). No unlock, no weave-bar slot, no hotbar entry, no key binding. Anyone who can channel may use it.
* **The Source is taken for you.** With the Source released (and not in a circle) the command embraces first, then weaves.
* **Sustained, with a price.** An opening cost of 30 Power (the usual cast rules: alive, not exhausted, circle leadership, cost
  factor), then a continuous drain of 18 Power/s x the cost factor, never less than 1.6 x the best regeneration. It therefore
  **always ends**: no upgrade (cost, regeneration or capacity) can make it unlimited, because more capacity only lengthens it.
* **It ends** on `/stop`, when the Power runs out (the channeler is left exhausted, as with any over-draw), on death, when the Source
  is released, when the channeler is linked under another circle leader, at the end of the defence (no new Balefire is accepted
  then), and on disconnect (`CoopGame.Logout`).
* **The beam** follows the channeler's aim, reaches at most 3200 units and stops at the first wall (world collision; nothing is
  destroyed). For the first 0.4 s it only grows (no target touched before it visibly arrives).

## What it does to enemies (server-authoritative)

* **Ordinary Shadowspawn** in the beam (up to four in a line) are **unmade**: `CoopUnmade.Unmake` sets health 0, reports the kill
  through `Level.Game.Killed(Caster, Victim, 'Balefire')` (so the waves, kill counts and attribution see it as any kill), switches
  off collision, physics and AI, and shows the body as an unlit white silhouette that swells slightly and fades over 0.32 s, then
  removes it. **No corpse, no ragdoll, no blood.** A white column of light, a small ring and a short cold flash mark the spot
  (`CoopFx` FX_UNMADE).
* **Bosses** - the Wave Director's Elite (the Myrddraal leading an Elite Assault) and any creature built with 600 health or more -
  are **not unmade at a touch**. The beam stops at them and burns them at 120 health/s (normal hit reaction and attribution); the
  last of their health is unmade (no corpse). A boss held in the beam dies in roughly three seconds.
* **Mashadar** (and its guide/trailers) is **immune**: it is the dead city's mist, not a creature. The beam passes through it.
* **Players** are never harmed; the beam passes through them.

## How it looks

* A **thin, continuous beam of white liquid fire**: WoTD3D11Drv flame volume kind 3 (the AssetPipeline profile
  `beam_shared_liquid_energy_v001`, ADR-158 there): a dense white heart, a cool blue-white edge, value-noise streaks flowing fast
  along it and a rippling surface (two ripple waves). No lightning, no orange flame, no smoke, no sparks, no explosion at the hand.
* **Thin near the hand and wider with distance**, so its apparent width stays about the same along its whole length. The first
  30-110 units are faded out, so it never fills the first-person view.
* **Formation threads**: the organic `spiral_forward` family of generator v4, in the channeler's own Source motion (saidin
  turbulent, saidar harmonious), drawn into one line ahead of the hands in the first quarter second.
* **Light**: a cold light at the hands and a stronger one where the beam strikes; it pulses along the beam each time something is
  unmade. A faint heat distortion near the hand. The sound is a low, slowed fire loop.

## Networking

One replicated actor per beam (`CoopBalefire`, always relevant): caster, Source, aim pitch/yaw, length, ended flag and an
unmake serial (a byte that changes per target, for the pulse). Its own Location is the beam's origin, so clients draw beams
of casters they cannot see (the pawn is not relevant to them). Nothing per frame, per vertex or per particle is sent. The unmake
itself is a normal server-side death plus the one FX event.

## Rendering note (found in the tests)

The flame march takes at most 16 samples per ray. Over a beam thousands of units long that is one sample every couple of hundred
units, and the far beam disappeared between samples. For kind 3 the march is now confined to the stretch of each ray that passes
near the beam's axis (the closest approach to the axis, plus the beam's radius over the ray's angle).

## Known limits

* `/release` ending the beam, and being stilled or shielded, are handled in code (`ChannelState`) but were not exercised by a
  test. A level change destroys the actor with the level.
* A loopback client's own disconnect did not reach the server at once; the server learned of it at its 15 s connection timeout
  (beam ended "disconnected" then). On a real network a clean disconnect arrives at once.
* Art is a first version: owner review pending.
