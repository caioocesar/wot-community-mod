# Light Orb - visual specification (Milestones 4.6 and 4.6.1)

## M4.6.1 (2026-10-23): an opaque globe

Owner, M4.6 playtest: the globe was **too transparent** - it should be a visibly luminous, solid-looking globe like those in
the books. Status: implemented, captured on three backgrounds; **PENDING_OWNER_REVIEW**. ADR-061.

* Why it looked transparent: the M4.6 globe was an additive sprite - additive light cannot cover the wall behind it, and raising
  it only clips to a flat white disc. Brighter light was not the fix.
* Now (WoTD3D11Drv, `CoopGlobe`): a sphere drawn in screen space (always round), **opacity 0.96** with an anti-aliased limb,
  shading 0.5..1.1 from limb to heart (a sphere, not a disc), the heart white, the rim in the Source's colour (saidin
  1.0/0.90/0.74 - warm white, restrained gold; saidar 0.92/0.96/1.0 - neutral), a slow drift of +-4 % over the surface (living
  light, never lightning), radius 6.5 units, halo 0.55 out to 3.2 radii, depth-aware.
* Formation: threads close on it (orbit pattern) while it swells from 20 %; dissolution: contracts to 15 % and fades; the last
  three seconds dim and waver (unchanged rules). Same shape for both Sources.
* Light: unchanged (2.0 / 145 / 1200). Gameplay unchanged (one per player, 30 s, cost 22, cooldown 20 s, recast dismisses,
  death/departure cleanup, replication).
* A/B: `WOTGLOBES 0|1` (renderer console) switches the same orb between the M4.6 sprite and the opaque globe;
  `experiments/M4.6.1/orb_m461.py` (dark passage wall, moonlit courtyard, pale stone; first/third person; both Sources).

# M4.6 specification (superseded where M4.6.1 says so)

Updated 2026-10-22. Owner review of M4.5: the orb had "rays, arcs or energetic protrusions"; wanted "a simple
floating globe of light", lighting a little more. Status: implemented, measured; **PENDING_OWNER_REVIEW**.

## Look (new look; F3 shows the M4.5 orb)

| Stage | What is seen |
|---|---|
| Formation (0.7 s) | woven threads (strand pattern "orbit", saidin turbulent / saidar fluid) close on the point where the orb will float; the globe swells from 25 % to full size |
| Sustained | **only the globe**: a luminous sphere ~10 units across, brightest through its middle, a clean round limb, a short soft halo; breathing +-1.2 % at 1.6 rad/s; no threads, arcs, rays, trail or bursts |
| Last 3 s | dims and wavers (unchanged rule) |
| Dissipation (1 s) | contracts to 15 % of its size while it fades; the light fades with it; no burst |

* Art: `onepower.globe()` - body (0.30 + 0.62 sqrt(1-x^2)) with an anti-aliased limb, a 0.20 hot core, halo
  0.30 exp(-d/0.13). True-colour 512 px `HDTextures\WoTCoop.Fx.Globe{Saidin,Saidar}.png` (the game's import
  would band it to 256 colours); 128 px P8 versions in the package for other renderers.
* Source: saidin body 5400 K with a 4300 K halo (warm white, restrained golden undertone); saidar 6300 K body,
  6500 K halo (neutral). Same shape for both - the Source is told by colour only for this utility weave.
* Sprite glow 0.62 (WoTD3D11Drv draws actor sprites x1.5): the sphere's own shading survives instead of
  clipping to a flat white disc. First-person rule kept: dimmed within ~8-14 degrees of the crosshair.

## Light

| | M4.5 | M4.6 |
|---|---|---|
| peak intensity | 1.5 | **2.0** |
| inverse-square body (source radius) | 130 | 145 |
| reach | 1000 | **1200** |
| saidin flicker | 0.07 @ 23 Hz | 0.02 @ 7 Hz |
| at 100 / 300 / 600 units (formula, lightmap units) | 0.68 / 0.21 / 0.05 | 0.87 / 0.32 / 0.09 |

Still a real per-pixel CoopLight with omnidirectional shadows, normal maps included. Measured at one fixed
corridor pose per Source (`CoopTest=m46orb`, `experiments/M4.6/orb_m46.py`): the orb's light alone on the same
stone **+25 %** (`WOT_NM_DEBUG=7`, saidin 54.1 -> 67.4, saidar 56.9 -> 71.8 mean), the visible gain over no orb
**+37..40 %** (saidin 19.5 -> 26.7, saidar 19.3 -> 27.1 luma) - brighter walls and floor, not a floodlight.

## Unchanged

One orb per player, 30 s, recast dismisses, shoulder-adjacent follow, server-authoritative state and
replication, death/departure cleanup, Power cost 22 and cooldown 20 s.
