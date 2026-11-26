# Unified lighting — moonlight on world, characters and props (Milestone 3.3, Track B)

Status: **implemented in WoTD3D11Drv, verified in the working copy** (2026-10-15). Off by default.
Artistic approval: **pending** (owner). Evidence: private `m3_3\b4-consistency.json`,
`moon-first.json`, captures `evidence\*m33-b4-*`, `*m33-moon*`.

## 1. Settings (`[WoTD3D11Drv.D3D11RenderDevice]`)

| Key | Default | Meaning |
|---|---|---|
| `MoonLight` | False | master switch; False = original lighting, nothing created or bound |
| `MoonLightIntensity` | 0.065 | scale of the colour below (lightmap units: 1.0 = a fully lit lightmap) |
| `MoonLightColorR/G/B` | 0.69 / 0.77 / 1.0 | moon tint |
| `MoonLightDirX/Y/Z` | -0.3 / 0.2 / 0.93 | world direction TOWARDS the moon (normalised); high moon, see §4 |
| `MoonLightShadows` | True | shadow map + open-sky map (below) |
| `MoonLightMeshes` | True | characters and props receive it too |
| `MoonLightSky` | 0.35 | diffuse open-sky share (relative to the moon colour) |
| `MoonLightShadowResolution` | 0 (auto) | auto = about 3 world units per texel, 2048..8192 |

`WOT_FILL_LIGHT` (M3.2 diagnostic) still overrides with the old unshadowed, BSP-only fill.

**Fix found here:** the engine packs config booleans into bit masks of its own choosing; the
renderer read whole DWORDs with a default of 1, so `False` in the INI never switched a default-on
option off (`NormalMapping=False`, `HDTextures=False` in M3.2 were ineffective). WOT booleans are
now reduced through their engine mask at Init (logged). Upstream booleans (`UseVSync`,
`GammaCorrectScreenshots`, `UsePrecache`) have the same behaviour and were left as measured so far
(owner decision; changing `UseVSync` changes every timing baseline).

## 2. Model

The original lighting is untouched (lightmaps, engine vertex light). The moon is **added**:

    moon = colour * ( max(0, N.L) * shadow_moon  +  sky * (0.5 + 0.5 * N.up) * shadow_zenith )
    BSP pixel  += albedo * moon        mesh pixel += texel * moon

* N: BSP geometric normal (normal-mapped surfaces: the shading normal); meshes: the engine's
  per-vertex normals (`FTransSample::Normal`, camera space; polygons without a valid normal use
  the face normal). Same formula and same maps for both, so characters belong to the scene.
* **Shadows** (`WoTMoonShadow.cpp`): when a level is first drawn, the level model's polygons
  (Nodes/Surfs/Verts/Points at the Unreal 226 layout, every index validated, SEH-guarded) are
  rendered once, depth only, into two orthographic D16 maps: along the moon and from the zenith
  (open sky). The sky ceiling (PF_FakeBackdrop), invisible, portal and translucent polygons do not
  cast. Sampled per pixel, 3×3 comparison filter, normal offset + depth bias of ~1.5 texels.
  Arena_05: 24 128 triangles, two 4096² maps (32 MB each), 4–12 ms once per level.
  Actors and movers do not cast; this is a static, level-geometry occlusion.
* Why not CPU line checks: per-vertex `FastLineCheck` visibility was implemented first and
  rejected — the sky ceiling is solid BSP (everything "blocked" until sky polygons were detected),
  and per-vertex visibility across large BSP polygons produced triangular gradients.

## 3. Results (Arena_05, identical cameras, frozen Trolloc/Myrddraal/Forsaken/Sister/Warder)

Mean screen luma (0–255):

| View | original | moon BSP only | moon BSP + meshes | M3.2 unshadowed fill (control) |
|---|---|---|---|---|
| courtyard wide | 12.36 | 15.54 | 15.56 | 16.42 |
| courtyard close | 10.84 | 13.26 | 13.46 | 13.81 |
| courtyard back | 13.38 | 17.61 | 17.62 | 16.85 |
| covered passage (C2 floor, gameplay) | 13.12 | 13.75 | 13.71 | 16.62 |
| covered passage (top) | 14.17 | 14.17 | 14.17 | **18.10** |

* **Characters** in the moonlit courtyard: +12–15 % luma on character pixels (13.3→15.0 wide,
  11.7→13.4 close) — the same proportion as the floor (12.4→15.6): no character pops out.
* **Indoors stays dark**: the M3.2 review floor lies in a covered, vaulted passage. The M3.2
  unshadowed fill brightened it by 28 % (light leaking indoors); the shadowed moon changes it by
  0–5 %. The level still reads as night (mean luma 13–18).
* With a lower moon (elevation 53°, the M3.2 direction) almost every street of Shadar Logoth is
  shadowed by the tall buildings; the default is therefore a high moon (68°).

## 4. Limits

* No moving shadows (actors/movers don't cast); no moon shadows from characters.
* Shadow-map texel 2.4–2.7 world units: soft, slightly blocky edges at very close range.
* The sky share uses one vertical visibility test, not true hemisphere occlusion.
* Spell/weave dynamic lights are the engine's (lightmaps); their relief direction is re-read
  every frame (light actors on non-static actors), not validated visually.
* Mesh normal mapping: prototype only (UNIFIED_LIGHTING §5 / RESULTS).

## 5. Mesh normal mapping (B3)

Prototype behind `MeshNormalMapping=True` (default off): a `*.material.ini` on a mesh skin gives the
mesh the normal-mapped path: per-triangle tangent frame from positions and UVs (handedness per
triangle, so mirrored UVs keep their orientation), Gram-Schmidt against the smooth vertex normal,
dominant level-light direction per vertex, relief factor applied to the engine's vertex light.
Recomputed every frame from the animated vertices (no animation changes). Known limits: tangents
are per triangle (seams along UV-chart and smoothing boundaries are possible), no HD skin art
exists, only a diagnostic map was tested.

Result (VERIFIED in the working copy, `private\m3_3\b3-meshnm.json`): our dome normal map on the
Trolloc skin (`WOTPawns.Skins.TMonkey`, found through `WOT_LIST_TEXTURES`), 41-191 normal-mapped
mesh polygons per frame. The world-normal view shows the domes shaded consistently on both mirrored
halves of the body and in all three views (front, side, back); domes are cut at UV-island borders
(texture layout, expected) and some triangles show small tangent discontinuities (per-triangle
tangents). Under the original lighting the relief is weak (the engine's vertex light varies little
across a character). Verdict: technically working prototype; not useful without real skin normal
maps; per-vertex tangent averaging would be needed before shipping. Default stays off.

## 6. Milestone 4 — perceptible moonlight and a live comparison

The owner did not notice the M3.3 moonlight (0.065 adds 2-4/255 in scenes with mean luma 12-18).
Sweep on the courtyard cameras (`experiments/M4-coop/lighting_m4.py sweep`, mean luma):

| Intensity | court-wide | court-close | court-back | covered passage (top) |
|---|---|---|---|---|
| original | 12.38 | 10.85 | 13.40 | 13.84 |
| 0.065 (M3.3) | 15.57 | 13.48 | 17.64 | 14.18 |
| 0.15 | 19.48 | 16.66 | 22.79 | 14.18 |
| 0.30 | 25.95 | 21.89 | 31.24 | 13.84 |

From 0.15 the moonlit flagstones, the pillars' carving and crisp moon shadows read at a glance,
covered passages stay untouched (shadow-mapped) and the sky stays black. The co-op profile uses
**0.20** (shadows, characters on). In game, **F7** switches the whole look (`WOTLOOK ORIGINAL |
REMASTER | TOGGLE`, renderer console command: moonlight, HD overrides and normal maps off/on,
textures re-uploaded, nothing saved) and **F8** cycles the moonlight 0.065 / 0.10 / 0.15 / 0.20 /
0.30 (`WOTLOOK MOON <i>`); the HUD names the active setting. Global brightness is never raised.
Artistic acceptance: **pending owner review**.
