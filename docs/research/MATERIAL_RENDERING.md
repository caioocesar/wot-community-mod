# Material rendering in WoTD3D11Drv: optional normal mapping and relief lighting (M3.2)

Status 2026-10-15: **implemented and verified in the working copy** for BSP (complex)
surfaces of one controlled material; opt-in per texture; original shading unchanged without a
descriptor. Evidence: `experiments/M3.2-materials/RESULTS.md`.

## 1. What the engine gives the renderer

| Geometry path | Data the device receives | Consequence for normal mapping |
|---|---|---|
| BSP surfaces — `DrawComplexSurface(Frame, Surface, Facet)` | camera-space polygon points; `Facet.MapCoords` (texture U/V axes as texels per unit, origin) in camera space; per-surface lightmap/macro/detail/fog `FTextureInfo`; `Surface.Texture` (the UTexture) | Exact tangent frame per facet from the mapping itself (below). Implemented. |
| Meshes — `DrawGouraudPolygon(Frame, Info, Pts, ...)` | camera-space `FTransTexture` points with per-vertex `U`,`V` and engine-computed per-vertex light/fog | A per-triangle tangent frame is computable from three points and their UVs (standard derivative method); lighting is per-vertex from the engine, no lightmap. **Not implemented** (target materials are BSP). |
| Tiles/HUD — `DrawTile` | screen-space rectangles | not applicable |

Baked lighting: UE1 lightmaps store **intensity only** (no direction). The engine composes
static lights, zone ambient and moving/dynamic lights into the surface lightmap on the CPU,
so the device sees one RGB intensity per lightmap texel. There is no directional lightmap.

## 2. Material descriptor (A1)

Single-PNG overrides (`HDTextures\<Package>.<Group>.<Name>.png`) keep working unchanged.
An optional descriptor next to them enables the material path for that one texture:

```ini
; HDTextures\MordethT.SurfaceFloor.StonStre4801c1.material.ini   (keys case-insensitive)
[Material]
Albedo=M32_C2.albedo.png          ; optional: albedo file (default: the single-PNG override, else the original)
Normal=M32_C2.normal.png          ; tangent-space normal map (any power-of-two size up to 4096)
NormalConvention=OpenGL           ; OpenGL (+G = up in the image; Poly Haven nor_gl, Blender) | DirectX
NormalStrength=1.0                ; scales the normal's tilt (0 = flat)
Roughness=                        ; optional; only used when Specular > 0
Height=                           ; recorded only (offline reference; the renderer does not load it)
Relief=1.0                        ; lightmap-preserving relief strength (0 = off; >1 exaggerates)
ReliefAmbient=0.45                ; share of the baked light treated as non-directional
ReliefLight=Auto                  ; Auto = level light actors, Fixed = ReliefDir only
ReliefDir=0.35 -0.25 0.9          ; world direction towards the light (Fixed; Auto fallback)
ReliefFallback=0.5                ; directionality used when no light actor reaches a vertex
Specular=0                        ; subtle roughness-driven highlight; 0 (default) = none
Projection=Texture                ; Texture = the BSP mapping | WorldXY = planar world projection
ProjectionScale=1 -1              ; texels per world unit, U and V (sign = direction)
ProjectionOffset=200 97.3         ; texel offsets
ProjectionMinNormalZ=0.999        ; WorldXY only on facets this horizontal ...
ProjectionNormalX=-0.04 -0.005    ; ... and with world normal X in this range
```

Rules: at most 8 descriptors (shader material table); unknown keys are logged and ignored;
the descriptor name must be the texture's full engine path. Lightmap, macro and detail
coordinates always keep the facet's own axes (projection affects the material only).
Renderer INI: `[WoTD3D11Drv.D3D11RenderDevice] NormalMapping=True|False` (default True, inert
without descriptors; `False` = original shader path for every surface, albedo overrides stay).

## 3. Tangent frame (A2)

Per facet, in camera space: geometric normal `N` by Newell's method over the first usable
polygon, oriented towards the camera (the engine only submits faces that face the viewer).
The texture mapping is `u = XAxis·P - pan`, `v = YAxis·P - pan` (texels). The tangents are
the **dual basis** of the in-plane gradients: `GU = XAxis - (XAxis·N)N`, `GV = ...`, then
`TU = (GU·C - GV·B)/det`, `TV = (GV·A - GU·B)/det` with `A = GU·GU, B = GU·GV, C = GV·GV`,
normalised, so `TU = dP/du` and `TV = dP/dv` hold for skewed and non-uniformly scaled axes
(the measured floor facets have 1.000 and 0.952 texels/unit). A negative `UMult/VMult`
flips the corresponding tangent. Mirrored mappings therefore need no handedness bit: the
frame follows the mapping. Shading normal: `Ns = normalize(n.x TU + n.y TV + max(n.z, 0) N)`
with `n` decoded from the map (green negated for OpenGL files, since `TV` points down the image).

Vertex layout: `SceneVertex` grew from 64 to 128 bytes (`TangentU`, `TangentV`, `Normal`,
`LightDir`); `Normal` is written for every BSP facet (one extra SSE store), the rest only
for normal-mapped facets (flag 128, material slot in flag bits 8-10).

Validation (in game, our own diagnostic dome normal map; `@all.material.ini` applies a
descriptor to every BSP texture for this audit only): world-space shading-normal view and a
known neutral light on floors, walls, pillars, slopes and all four camber facets of the target
patch — every dome convex and lit from the light side; `WOT_NM_MIRROR_U=1` mirrors the
material mapping (albedo flips, lighting stays world-consistent). Offline: the same
conventions are unit-tested in `tests/test_material_normals.py` and `tests/test_material_scan.py`.

## 4. Lighting model (A4) — lightmap-preserving relief

The lightmap remains the only source of light **intensity**. The normal map only
redistributes it along an estimated dominant direction `L`:

    factor = (a + (1 - a)·max(0, Ns·L)) / (a + (1 - a)·max(0, N·L)),  clamped to [0.2, 3]
    lit    = albedo · lightmap · lerp(1, factor, directionality · Relief)

`factor == 1` exactly for an unperturbed normal, so a flat normal map reproduces the original
image (measured: ≤ 1/255 on every BSP surface with all surfaces forced through this path) and
there is no double lighting: nothing is added on top of the baked light.

Direction `L` (per vertex, interpolated; its length is the directionality 0..1):
* **Auto**: the level's light actors, read through the engine's reflection (`Location`,
  `LightType`, `LightBrightness`, `LightRadius`, `XLevel`, `bDeleteMe`; WoT's AActor layout
  differs from the 226 headers, so no header offsets). Copies, refreshed every 0.5 s or on a
  level change (Arena_05: 121 lights, gathered in well under a millisecond). Weight per light
  = brightness · (1 - d/R)² · max(0, N·l), `R = 25·(LightRadius + 1)` (UE1's radius rule).
  Moving and spawned lights (e.g. weave VFX actors with a light) are included at the next
  refresh; their intensity already reaches the surface through the engine's lightmap.
* **Fallback/Fixed**: `ReliefDir` (world), with `ReliefFallback` directionality.

Approximations (documented, not hidden): no shadowing in the direction estimate (a light
behind a wall still pulls `L`); spot/sunlight effects are treated as point lights; zone
ambient is part of the lightmap and is redistributed like the rest (`ReliefAmbient`
reserves a non-directional share). Not validated in game: VFX/weave lights (UNKNOWN).

Improved-lighting option tested in M3.2 (experimental, process-only `WOT_FILL_LIGHT`): an
additive, normal-aware fill (`albedo · rgb · max(0, Ns·Lfill)`) on **every** lightmapped BSP
surface (geometric normal where there is no normal map), so the whole level shares one
"moonlight" and the material is not singled out. This is a new light, therefore additive by
design; it raises mean screen luminance in the test views from ~13 to ~16.5/255. Meshes do
not receive it (would need the per-vertex light path) — a known inconsistency of the option.

Process-only diagnostics (never INI options): `WOT_NM_NEUTRAL="dx dy dz [ambient] [intensity]"`
(neutral directional light replaces every lightmap — the material-evaluation condition),
`WOT_NM_DEBUG=1|2|3` (world shading normal | relief factor | light direction),
`WOT_NM_MIRROR_U=1`, `WOT_FILL_LIGHT="r g b dx dy dz"`; `WOT_HD_LOCATE` now also reports mesh
polygons. Each normal-mapped facet is logged once (≤ 40) with its world frame and its
original texel phase (used to calibrate projections).

## 5. Texture handling and performance (A3/A5)

Normal and roughness maps are decoded once (WIC), mipmapped **linearly** (normals averaged
and renormalised; never the gamma filter used for albedo) into `R8G8B8A8_UNORM`, sampled with
the albedo's coordinates through the anisotropic wrap sampler, so filtering, mip selection and
alignment follow the albedo (mip proof in RESULTS). Measured (RTX 5060 Ti, 1080p, 120 fps cap):
2048 normal map 136-159 ms one-time load, +22.4 MB GPU memory; 60 s steady state 119.7 fps,
GPU render span 0.26-0.28 ms in all conditions (no measurable shader cost); CPU 0.021 ms/frame
for the material (4 facets); worst case with every visible BSP facet normal-mapped: GPU span
unchanged (0.268 ms), CPU 1.11 ms/frame (per-vertex light loop; needs per-facet light lists
before any wider use).

## 6. Not done / next

Gouraud/mesh normal mapping; shadow-aware direction; precomputed per-facet light lists;
BC5/BC7 compression of the maps; a proper fill/ambient model that also reaches meshes;
parallax from the height map. No PBR renderer rewrite, no RTX Remix work.
