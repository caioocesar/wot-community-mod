# First-person weave composition (Milestone 4.6.1)

Updated 2026-10-23. Art: **PENDING_OWNER_REVIEW** (the owner rejected the M4.6 first-person weaves: "the effects still look
strange, especially in first person"). ADR-062. Captures: gallery **wot-m4.6.1**, sections 2 and 3.

## What was wrong in M4.6 (observed on the M4.6 captures, `private/m4_6/weaves`)

| Defect | Cause |
|---|---|
| Thick white lines across the whole screen when the Air Shield forms | the lattice (great circles, radius ~50 units) was centred on the body - i.e. round the camera; ribbons passing 5-20 units from the eye were projected hundreds of pixels wide |
| Two long white lines slashing from the bottom of the screen to the target (Water Bind) | the braided thread started at the event's origin, the caster's body below the camera |
| A "coiled spring" in front of the crosshair (Fire Stream, Lance) | helices and cones seen exactly end-on; the M4.6 workaround (a knot 22 units ahead) read as random squiggles |
| Ribbons wider than any thread should be | the renderer widened thin ribbons (min 4 px) but never limited wide ones near the camera |
| Formations pinned to the screen | the frame followed the view rotation exactly - a HUD element, not a weave in the world |

Not causes: depth testing, blending, billboard orientation (the ribbons face the camera correctly), effect lifetime.

## The rules now (`mod/WoTCoop/Classes/CoopPresent.uc`)

* **One gameplay event, two presentations.** The cast counter / replicated effect events / weave actors are unchanged; only the
  composition differs between the caster in first person and everybody else (including the caster in third person).
* **Focus.** First person: 44 units ahead of the eye, 7 below the crosshair (Fire: 8 to the right, 6 lower, where the stream
  pours from). Third person: ahead of the right shoulder at chest height (visible from a camera behind and to the right).
* **Hands.** The gesture's threads start at two hands 11 units behind the focus, 9 to each side, 6 below - in first person just
  inside the lower part of the view - and rise on one smooth arc each. Nothing starts at the camera.
* **Weight.** The formation's frame follows the view with a short lag (14/s); it is a thing in the world in front of you.
* **Renderer limits (all strands).** Ribbons fade out between 10 and 34 units from the camera, are never wider than 2.2 % of the
  view height, thin towards the end of their visible window, and their core runs to white (`WOTSTRANDS NEAR/MAXWIDTH/CORE`).
* **Structures round the body** are not drawn for their owner: the Air Shield's owner sees interlaced loops widen from the hands
  and fade before they are wide; when struck, a faint shimmer at the edges of the view (alpha 0.4).
* **Travelling effects** start at the focus for the caster (the Bind thread); the Fire's threads run along the flame, stretched
  long and narrow (no spring).

## The gestures (AssetPipeline strand generation v002, composition `gesture`)

Phases separated in time so they read at play speed: **emerge** (threads leave the hands) -> **converge** (they meet at the focus)
-> **interlace** (the weave's motif) -> **release**. Saidin turbulent (uneven arrival, restless bends, quicker), saidar fluid
(synchronised, smooth); colour = the Source's white with the element's cast.

| Weave | Motif / release | Duration (saidar / saidin) |
|---|---|---|
| Air Lance, circle lance | tightening vortex, streaks forward | 0.50 / 0.45 s |
| Fire Stream | knot of loops, thrown a short way into the flame | 0.55 / 0.50 s |
| Air Shield | interlaced loops widening round the caster, faded before they are wide | 0.80 / 0.72 s |
| Earth Shockwave | one ring tipped into the ground ahead | 0.60 / 0.55 s |
| Water Bind | a double curl sent at the target (then the M4.6 thread and coil) | 0.60 / 0.55 s |
| Spirit Ward | one precise ring laid on the ground (then the M4.6 sigil) | 0.80 / 0.72 s |

The gameplay effect is not delayed: the Lance's projectile still leaves at once; its gesture completes alongside the trail.

## Other first-person layers

* Saidin aura in the new look: half the threads, dimmer and smaller (third person showed a cloud of crescents).
* Light Orb: the opaque globe (LIGHT_ORB_SPEC.md); first-person dimming within ~10 degrees of the crosshair kept.

## Open (M4.7)

Element-specific motion inside the gesture (pressure for Air, flame tongues for Fire, structure for Earth), local glow, distortion.
