# Ambient occlusion in WoTD3D11Drv (M4.3)

## Prerequisites found

* Depth: `D32_FLOAT`, not shader-readable, viewport depth range 0.1..1 (HUD/weapon layers), and the
  engine clears it mid-frame (`ClearZ`). Translucent effects write no depth but draw in any order with
  opaque ones (UE1 back-to-front dynamics), so there is no clean "after opaque" point in the frame.
* No normal buffer; a post-process path exists (fullscreen `PPStep`, bloom); MSAA optional (off in the
  co-op profile).

## Smallest foundation (no deferred rewrite)

A third render target in the scene pass (RGBA16F): rgb = the surface's baked lighting (albedo x
lightmap or texel x vertex light, plus the moon's open-sky share, after the mist), a = linear view depth.
Written by opaque visible pipelines only (blend state write mask), so particles and translucent
surfaces never occlude and keep what lies behind; unlit surfaces write 0 and are ignored. The AO is
applied once at the end of the frame by subtracting from the colour buffer, which also covers the HUD
problem: opaque HUD tiles overwrote the base with 0, additive overlays keep their own light.

## Algorithm

1. `AO.frag`: normal from depth (per axis the neighbour on the same surface), slice directions rotated
   by interleaved gradient noise, per side the maximum horizon cosine with a distance falloff
   (60 % of the radius), then the GTAO cosine-weighted integral against the projected normal
   (Jimenez et al. 2016). Low 2x4, high 4x8 samples per side. Steps quadratically denser near the pixel.
2. `AOBlur.frag` x2: separable 9-tap Gaussian x depth similarity.
3. `AOApply.frag`: `colour -= (1 - ao^1.8) * AOIntensity * base` (reverse subtract).

It is labelled GTAO-style: the slice integration is GTAO's; there is no temporal accumulation,
multi-bounce term or bent normals.

## Controls

`AmbientOcclusion` 0/1/2 (default 2), `AOIntensity` 0.85, `AORadius` 72 uu; `WOTLOOK AO <n> [i] [r]`,
`WOTLOOK AOVIEW 1|2` (occlusion / depth view); F6 cycles high -> low -> off in the co-op HUD; off in
the original look and with MSAA.

## Validation

Controlled A/B (`CoopTest=aoab`, mist and orb off, three views): mean darkening 1.5 / 0.8 / 0.0 of
~20 / 14 / 10 luma, p99.5 9-12 levels in creases; buffer views show contact occlusion at wall-floor
junctions, steps, balustrades and block corners, no halos or noise. GPU ~2 ms at 1080p (high, with
character shadows). Subtle in the dark streets because only baked light is darkened (by design:
visibility in dark places is kept); most visible in lit places.
