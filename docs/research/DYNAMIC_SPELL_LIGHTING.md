# Dynamic spell lighting (M4.2) and dynamic shadows (M4.2/M4.3)

## How UE1/WoT lights moving things, and why we replace it for weaves

The engine lights a non-static actor with `LightType != LT_None` by re-baking the affected surfaces'
lightmaps on the CPU (lightmap resolution, a few world units per texel) and by lighting meshes per
vertex. It works with every renderer, but it is coarse, has no normal-map response and no shadows, and
its linear falloff floods a corridor (measured: corridor mean luma 56 with the engine light vs 45 per pixel).

## Protocol (script <-> renderer)

* `CoopLight` (WoTCoop, client-local `Effects`, never replicated): `LitR/G/B` (linear), `LitIntensity`
  (lightmap units at the light), `LitRadius`, `LitSourceRadius`, `LitSpecular`, `bLitShadows`.
* WoTD3D11Drv finds the class by name, reads those fields by property offset (engine reflection) for
  every `CoopLight` in `Level->Actors` (226 layout, validated by "first actor is the LevelInfo",
  SEH-guarded; fallback: object iteration every 100 ms), keeps the nearest/brightest
  4/8/12 (`SpellLightQuality` 1/2/3) and uploads them in the material constant buffer.
* Handshake: every `WOTLOOK` reply ends with `spell=1` while the renderer lights CoopLights. Scripts
  check it once per second (`CoopLight.CheckRenderer`); with `spell=0` (other renderer, original look,
  `WOTLOOK SPELL 0` / F10) a CoopLight converts its values into an ordinary engine light
  (hue/saturation/brightness/radius), or the owning effect re-enables its own M4 engine light (`Mirror`).

## Shading (Scene.frag)

`att = window(d/R)^2 * s0^2 / (d^2 + s0^2)` (1 at the light, inverse square beyond the source radius s0,
smoothly 0 at R), `nl = saturate(0.88 N.L + 0.12)`, surfaces facing away skipped, Blinn specular on the
light's colour, then a shoulder `sum / (1 + 0.4 sum)`. Added to `albedo` (BSP, after the moonlight) and
`texel` (lit meshes); blended pipelines get nothing. Debug: `WOT_NM_DEBUG=7` = spell light only.

## Shadows

* Spell lights with `bLitShadows` (at most two, `SpellLightShadows`): six 90-degree (x1.03) depth views
  in one `Texture2DArray` (R16, 1024 px high / 512 medium), rendered every frame at the start of the
  frame from the light positions of the last gather (the shader looks up from the same position);
  casters = level polygons (as the moon map, uploaded once per level) + mesh polygons the engine drew in
  the previous frame near the light (world space, <= 60000 triangles). Lookup: major axis face, normal
  offset ~1.5 texels, 4-tap comparison filter.
* Characters under the moon (M4.3, `CharacterShadows`): orthographic map along the moon centred on the
  camera, 3000 uu, 2048 px, last frame's mesh polygons only, multiplied into the static moon map.
* Cost: ~24k level triangles x 6 faces x 2 lights per frame plus meshes - included in the measured
  2.1 ms GPU (with AO high) at 1080p.

## Limits

One frame of latency for mesh casters; meshes the engine did not draw last frame do not cast; the
first-person player's own body is not drawn and casts nothing; sprites/particles do not cast; spell
lights do not light translucent or unlit surfaces.
