# Local glow, screen-space distortion and MSAA soft particles (Milestone 4.7)

Updated 2026-10-23. Art: **PENDING_OWNER_REVIEW**. ADR-065..067. Captures: gallery **wot-m4.7**.

## Local glow of the One Power (`native/wotd3d11drv/WoTStrands.cpp`, `WoTGlowDraw`)

* What glows: only the frame's strands and luminous globes - no threshold over the whole image, no global bloom, no exposure change.
* How: after the 3D view (before the canvas, so the HUD never glows) the frame's strand and globe instances are drawn again with
  glow shaders into the half-resolution blur target of the existing bloom chain: strands give their core and leading point only,
  globes only their limb (feeding the heart made the globe a flat white disc - rejected on the rig); both are hidden per pixel
  behind the scene depth. Blur: the bloom pass's separable 7-tap gaussian at half resolution (near) and, after its downscale, at
  quarter resolution (wide); the two are added to the scene colour (near 1.0, wide 0.8, overall 0.9).
* Orientation trap (fixed on the rig): the post-process quad's v runs bottom-up; the near level was drawn with the scene's own
  projection, the wide level comes through the bloom downscale which already flips it - the composite samples them with opposite v.
  A wrong sign showed a ghost copy of the globe below it.
* Controls: INI `StrandGlow`, `GlowIntensity`, `GlowRadius`; console `WOTSTRANDS GLOW 0|1 [intensity near wide radius]`.
* Cost (perf runs, solo combat): 0.007 ms CPU per frame with strands; the 120 fps cap holds at 720p-1440p.

## Screen-space distortion (`native/wotd3d11drv/WoTDistort.cpp`)

* `CoopDistort` actors (client-local, reflection): centre, radius, strength (pixels at 1080p), kind, phase.
* In the same slot, once per frame when any is alive: the scene colour so far is copied (resolved under MSAA) into a spare
  post-process image; each actor draws a camera-facing quad at its own depth (hardware depth test: walls in front are not
  distorted) sampling the copy with an offset - 1 pressure (outward push in a soft shell, a slight beat), 2 heat (noise rising
  through the area, strongest in its middle), 3 ring (a thin ring near the edge; the area grows). The offset fades to zero at the
  quad's edge (no seams); it never touches the HUD (before the canvas).
* Uses: Air Lance - pressure travelling with the projectile and a ring where it strikes; Fire Stream - three heat patches along
  the flame (first person: the nearest kept 90+ units from the eyes); Earth Shockwave - the pressure wave racing out. New look only.
* Controls: INI `Distortion`, `DistortStrength` (0..3); console `WOTSTRANDS DISTORT 0|1 [scale]`. Cost: 0.002 ms CPU per frame.
* Interactions checked: AO (the copy includes AO-darkened colour - no double application), soft particles (separate), MSAA
  (resolved copy), lighting stability (no change to lighting; the quads read colour only). Limits: distortion is drawn after the
  world sprites, so smoke in front of a heat patch is distorted too; transparent surfaces drawn later in the frame are not.

## Soft particles with MSAA (`WoTAmbientOcclusion.cpp`, `Scene.frag`)

* Before: off with MSAA - the scene-depth target (the AO base) was single-sample and could not sit beside multisampled targets.
* Now: with MSAA a multisampled depth target replaces it (AO itself stays off with MSAA, unchanged); the blended scene shaders have
  MSAA variants that read `Texture2DMS` sample 0; strands, globes and distortion keep the hardware depth test only under MSAA.
* Verified: MSAA 4x, the fixed M4.6 rig (a large glow sprite half sunk into the floor) - hard straight cut with soft particles off,
  smooth fade with them on. 1080p MSAA 4x combat: 120 fps, p99 8.3 ms.
* Not changed: MSAA is never switched off silently; AntialiasMode stays the owner's choice.
