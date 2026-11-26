# E — New experimental weave — EXECUTED-PASS (standalone + dedicated MP) (2026-10-13)

Package: `experiments/packages/WoTModE` (original):

- `WeaveTestLance extends ProjectileLauncher` — Air element (`bElementAir`), 5/10 charges,
  60 rounds/min; logs `Cast`, `UseCharge`, `Failed`.
- `TestLanceProjectile extends AngrealFireballProjectile` — damage 25, radius 120, speed 1600,
  damage type `Axxxx`, blue light; logs spawn/touch/explode.
- `EGame extends CGame` — gives each player the weave (`giMP.GivePawnAngreal`), spawns a
  `TrollocWeak` at a visible navigation point, aims and casts once per second.

No original class was modified; existing art (Fireball pickup mesh, icons) is only referenced.

## How the base classes were understood (within the owner's authorization)

Class hierarchy and function signatures come from `wotaudit scan-scripts` (identifiers +
parameter lists). Default values come from a **private local** `UCC batchexport` into
`<cache>\private\export\` read by `wotaudit defaults`, which outputs
only `defaultproperties` key/values with quoted prose redacted. Example (Fireball):
charges 10–20 (max 35), 90 rounds/min; projectile damage 40, radius 220, speed 1000, type
`xxFxx`. Damage types are a 5-letter element mask **A W F E S** (Dart = `AxFxx`).
No script body was read into an AI context or committed.

## Results

| Check | Standalone (`wotlab run … Arena_05?Game=WoTModE.EGame`) | Dedicated + 1 client |
|---|---|---|
| Weave given | `gave WeaveTestLance0 to P1 charges=5 max=10` | same on server |
| Casting | `WeaveTestLance.Cast` → our `TestLanceProjectile` spawned (`role=4`) | server spawns authoritative projectile (`role=4`, netmode 1) |
| Damage | Trolloc 50 → 25 → killed: `killed TrollocWeak0 by Hound0 damagetype=Axxxx` (exactly our 25 per hit) | `touched TrollocWeak0` on server |
| Charges / cooldown | 5 → 1 over 7 attempts; every other 1-s attempt refused by the 60 rpm limit | 5 → … on server |
| Replication | — | client logs `TestLanceProjectile spawned role=2 netmode=3`, `touched`, `explode` — the new class replicated and its simulated effect code ran on the client |
| Visual | screenshot 0.15 s after cast: glowing projectile at the crosshair heading for the Trolloc; earlier shot shows the impact (blood spray) | — |

Evidence: `evidence\20261013-2021*-e-weave-standalone\`, `evidence\*-e-weave-dedicated\`.

## Findings

- New abilities = new subclasses in a new package + `ServerPackages`. The angreal
  framework (`ProjectileLauncher`, `GenericProjectile`, reflectors, leeches) is extensible
  from script; no engine/native change was needed.
- A `ProjectileLauncher` fires once per `Cast()`; continuous fire is input-driven.
- Visuals inherited from the fireball (particle sprayers) dominate; changing `LightHue` is
  barely visible. Custom VFX need our own sprayer/effect classes and textures.
- Not yet tested: casting through the real player input path (`UseAngreal` exec from a
  client) — the harness casts server-side for the player.
