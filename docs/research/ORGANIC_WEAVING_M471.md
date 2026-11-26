# Organic weaving, real fire and the Fireball (Milestone 4.7.1)

Updated 2026-10-23. Art: **PENDING_OWNER_REVIEW** for everything below. ADR-071..074 (WoT), ADR-157 (AssetPipeline; was 156). Results and
numbers: `experiments/M4.7.1/RESULTS.md`; play checklist: `docs/reviews/M4.7.1_OWNER_REVIEW.md`.

## 1. What the owner asked for

After playing M4.7: the threads were "too geometric, like wireframes", "too thick and isolated", "white dots"; the Fire Stream "a
glowing coil, not fire"; the reactions of the Shadowspawn weak. Approved direction: dense, organic, interwoven luminous silk;
saidin warm white (golden undertone), turbulent; saidar neutral white, harmonious - told apart mostly by motion. The Light Orb
stays a simple bright globe (threads only while it forms).

## 2. Threads: bundles and filaments

* **AssetPipeline generator v4** (`asset_pipeline.vfx.strands`, composition `organic`, ADR-157 there): every strand belongs to a
  bundle that shares one spine - a bowed, S-bent, swirling path from a start (the hands, a shell round the body, a point, the
  ground) to a shape (knot, ring, sphere, line, coil, ground ring, arc) - and braids round it, parting and rejoining along it.
  Motion is a data timeline of behaviours (`emerge flow spiral braid converge diverge wrap orbit burst extend retract descend
  dissipate`). Two generic profiles set the character: `turbulent_channeling` (fast tempo x1.6, strong smooth wander, bundles
  turning against each other, wide filament spread) and `harmonious_channeling` (tempo x0.75, little wander, synchronised, close).
  26 recipes (13 families x 2), delivered pinned (`integrations/assetpipeline/strands_m471`).
* **Filaments** (`filaments/1`): WoTD3D11Drv draws each strand as six threads - one instanced draw per effect, the instance id
  is the filament; the vertex shader offsets filament i round the strand's tangent frame with the AssetPipeline reference formula
  (radius grows with sqrt(i), parts and rejoins with smooth sine noise, twists along the strand and in time). Filaments may be
  1.6 px wide (strands 4 px); their opacity is 0.38 of the strand. `WOTSTRANDS FILAMENTS 0|1`, INI `StrandFilaments`.
* **Colour**: the strand core used to run 65 % to white, which erased saidin's undertone; it now brightens in the Source's own
  colour and whitens only partly; saidin (1.0, 0.86, 0.64), saidar (0.90, 0.95, 1.0) before the element's 35 % cast.
* **Where**: every weave formation (`CoopWeaveForm`: Lance spiral, Fire/Fireball ignite, Shield expand, Shockwave ground drive,
  Bind curl, Ward ring), the Source taken (a vortex drawn in from all round), the held Shield (wisps over an unseen sphere - never
  a cage), the Bind's coil, the Ward's arcs on the ground (dimmer for a viewer standing inside), circle links, the orb's forming,
  the Lance's wake and a tether from the hands to the flying Lance (so the gesture and the shot stay one movement), and the aura
  of a channeler holding the Source (the M4 8-bit motes round the body are gone). The loose source sparks of impacts ("dots") are
  gone in this look. First person: formations at 55 % (many additive filaments added up to a white tangle at the focus).
* **A/B**: F4 (`ToggleStrands`) = the M4.7 gesture threads; a renderer without the organic patterns falls back automatically.

## 3. Fire: procedural flame volumes

`CoopFlame` actors describe fire: tube (a cone from an origin along an axis, R0 -> R1, rising with buoyancy) or ball (radius R0,
optional rolling shell). `WoTFlames.cpp` draws the back faces of each volume's bounding box and ray-marches 14 (high) or 8 (low)
steps per pixel through domain-warped value noise advected outward and lifted by heat, ridged licks of flame, a blackbody-like ramp
(deep red - orange - yellow - a restrained warm white, never a white blob), smoke absorption of the cool parts, clipped by the scene
depth so walls cut the fire. A cheap reject skips the noise outside the flame's reach. High and low quality march at half
resolution (the glow pass's target) and are composited once; `WOTFLAMES 3` marches every pixel; `WOTFLAMES 0` = the M4.7
flipbooks. Measured cost: RESULTS.

* **Fire Stream** (`CoopFireStream`): the ignition gesture at the hand, then two volumes - a wide turbulent outer cone and a hotter
  core - that grow out of the hand in 0.28 s, follow the aim, stop at the first wall (the renderer cuts exactly) with a rolling ball
  of flame splashing there, embers, impact flipbooks (Fireball v005), heat shimmer, the warm light; released, they cool (heat down,
  smoke up) and collapse. The helix of threads along the stream and the flipbook puffs are gone.
* **Fireball**: a churning ball with a cooling tongue of fire behind it; the explosion swells to the blast radius in a third of a
  second, hollows into a rolling shell, rises and cools into smoke, leaves a low fire on the ground; flipbook impact, debris, embers,
  smoke, a pressure ring, a 4.5-intensity light. Burning Shadowspawn: a tapered volume licking up the body, following it.

## 4. Fireball and the Fire key

Tap / hold on the Fire key (6): the press starts a clock only; a release before 0.22 s throws a Fireball, a hold past it pours the
Fire Stream until release. No input is sent at the press, so a hold never throws a Fireball first; the client decides (no network
round trip). Separate keys mode in Controls (6 stream toggle, 9 Fireball). Fireball: server projectile (the game's generic
projectile for flight and direct hit), 24 direct + 22 blast (190 units, fall-off to 35 %, line of sight, Shadowspawn only), 16
Power, 2.2 s cooldown, scaled by the Fire affinity like every weave. Fire Stream numbers unchanged. HUD: a small ball on the Fire
slot (ready / cooling).

## 5. Hit reactions

`CoopReact` (server): push in the blow's direction scaled by 100/mass (0.35..1.4) - Lance 280 (+90 up, 0.3 s stagger), Shockwave
460 (+280 up, 0.65 s), Fireball blast 320 (+160, 0.45 s); stagger = ground speed x 0.25; then 1.3 s in which pushes are 35 % and no
stagger (no stun-lock). Clients: dust, stones and a pressure ring at the feet (`FX_KNOCK`); the game's own pain animations still play
from the damage events (no animation data changed).

## 6. Shared with UAMF

The strand data and the filament formula are engine-neutral; AssetPipeline `docs/HANDOFF_UAMF_ORGANIC_STRANDS.md` describes a Niagara
adapter (and the flame volume's parameters). Nothing in UAMF or FivePowers was changed; the D3D11 renderer is not available in Unreal.

## 7. Known limits

* Static screenshots cannot show the main difference between the Sources (motion); the gallery has a motion strip; judge in play.
* The Myrddraal's own attack effects (game particles) read as large magenta stars - M4.9 particle pass.
* The stream's flame at half resolution softens its edge at walls by a pixel or two.
