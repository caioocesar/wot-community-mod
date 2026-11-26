// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// Optional HD material descriptors (Milestone 3.2, Track A). Next to the single-PNG override
// (WoTHDTextures.h, unchanged) a texture may get a small INI descriptor
//     <game>\HDTextures\<Package>.<Group>.<Name>.material.ini
// naming a tangent-space normal map (and optionally a roughness map, an alternative albedo
// file, a relief-lighting setup and a planar projection). Only textures with a descriptor are
// drawn through the normal-mapped path; everything else keeps the original shader. The format
// is documented in docs/research/MATERIAL_RENDERING.md.
//
// Lighting model ("lightmap-preserving relief"): the baked lightmap stays the only source of
// light INTENSITY. A per-vertex dominant light DIRECTION (from the level's light actors, read
// through the engine's reflection, or a fixed direction) re-distributes that intensity over the
// normal map: factor = (a + (1-a) max(0, Nm.L)) / (a + (1-a) max(0, Ng.L)), which is exactly 1
// for an unperturbed normal. Baked lightmaps carry no direction; the direction is an estimate.
//
// Milestone 3.3: up to 128 materials; maps load in the background (WoTTextureJobs.h) and may
// come from a baked DDS cache (BC5/BC7); light selection is culled once per facet and moving
// lights are re-read every frame; the optional moonlight (INI MoonLight*, see
// docs/research/UNIFIED_LIGHTING.md) reaches BSP and meshes, with a per-vertex line-of-sight
// visibility so covered places stay dark; descriptors may also decorate mesh skins
// (MeshNormalMapping, prototype).
#pragma once

#ifdef WOT

#include <string>
#include <vector>
#include "vec.h"

class CachedTexture;
class UD3D11RenderDevice;

enum { WOT_MAX_MATERIALS = 128 };

struct WoTMaterial
{
	std::wstring Key;               // lower-case engine path of the texture it decorates
	std::wstring AlbedoFile;        // optional alternative albedo override (full path)
	std::wstring NormalFile, RoughnessFile, HeightFile;
	int Slot = -1;                  // index into the shader's material table
	bool NormalGL = true;           // OpenGL convention (+Y = up in the image)
	float NormalStrength = 1.0f;
	float Relief = 1.0f;            // 0 = no relief lighting (normal map only for neutral/debug views)
	float ReliefAmbient = 0.45f;
	bool ReliefAuto = true;         // direction from level light actors, else ReliefDir
	FVector ReliefDir = FVector(0.35f, -0.25f, 0.9f);
	float ReliefFallback = 0.5f;    // directionality when no light actor reaches a vertex
	float Specular = 0.0f;
	bool WorldXY = false;           // planar world projection instead of the BSP texture axes
	float ProjScaleU = 1.0f, ProjScaleV = 1.0f;   // texels per world unit (sign = direction)
	float ProjOffsetU = 0.0f, ProjOffsetV = 0.0f;
	float ProjMinNormalZ = 0.7f;
	float ProjNormalXMin = -2.0f, ProjNormalXMax = 2.0f;   // facet selection by world normal X
	CachedTexture* Normal = nullptr;    // created when its load job completes (owned here)
	CachedTexture* Roughness = nullptr;
	bool NormalTwoChannel = false;      // BC5 (x,y only): the shader rebuilds z
	bool Requested = false, Loaded = false, LoadFailed = false;
	int PendingJobs = 0;
	double LoadMs = 0.0, RequestedAtMs = 0.0;
};

// Scans <game>\HDTextures\*.material.ini (called from Init with the device settings).
int WoTMaterialScan(bool Enabled);
int WoTMaterialCount();

// Descriptor for a texture object (cached per UTexture pointer), or nullptr.
WoTMaterial* WoTMaterialFor(UTexture* Texture);

// Diagnostic stress mode (WOT_NM_STRESS=1): descriptor for a facet by world position, or nullptr.
WoTMaterial* WoTMaterialStress(const FVector& WorldPos);

// Alternative albedo file named by a descriptor ("" if none).
std::wstring WoTMaterialAlbedoFile(UTexture* Texture);

// Requests the normal/roughness maps on first use (background job when asynchronous loading is
// on); true once the normal map is on the GPU. Until then the surface keeps the original path.
bool WoTMaterialEnsureLoaded(UD3D11RenderDevice* Device, WoTMaterial& M, CachedTexture* NullTex);
void WoTMaterialRelease();

// Level light actors. Static lights are gathered every 0.5 s; lights on non-static actors
// (projectiles, effects) are re-validated and re-read every frame, so moving lights stay correct.
struct WoTLight { FVector World; FVector Cam; float Radius; float Brightness; UObject* Actor; INT Index; bool Dynamic; };
void WoTLightsUpdate(FSceneNode* Frame);
const std::vector<WoTLight>& WoTLights();

// M3.3: lights that can reach a sphere (camera space), selected once per facet / polygon.
// Writes up to MaxOut light indices, returns the count.
int WoTSelectLights(const FVector& Centre, float Reach, int* Out, int MaxOut);
// Dominant light direction at a camera-space point with geometric normal N (camera space) from a
// pre-selected light list. Length = directionality (0..1); zero when no light reaches it.
FVector WoTDominantLight(const FVector& P, const FVector& N, const int* Sel, int Count);
// Same result for BSP vertices, with the static-light part cached per world vertex (M3.3 A2).
FVector WoTDominantLightCached(const FVector& P, const FVector& N, const int* Sel, int Count);
void WoTLightCacheStats(long& Hits, long& Misses, long& Cells);

// ---------------------------------------------------------------------------------------------
// Moonlight (M3.3, B1): an optional, faint directional fill added on top of the original
// lighting of lightmapped BSP surfaces and lit meshes. Off by default; no effect when off.
// Visibility (MoonLightShadows): a static orthographic shadow map seen from the moon, rendered
// once per level from the level model's polygons (WoTMoonShadow.cpp) and sampled per pixel, so
// streets under buildings, rooms and arcades stay dark. The sky ceiling (PF_FakeBackdrop),
// invisible, portal and translucent surfaces do not cast; actors and movers do not cast.
struct WoTMoonSettings
{
	bool On = false;
	FVector Dir = FVector(-0.5f, 0.35f, 0.8f);  // world space, towards the moon
	FVector Color = FVector(0.045f, 0.05f, 0.065f);  // colour * intensity, lightmap units
	bool Shadows = true;
	bool Meshes = true;
	float Sky = 0.35f;     // diffuse open-sky share (relative to the moon colour), zenith-map tested
};
void WoTMoonConfigure(const WoTMoonSettings& S);
const WoTMoonSettings& WoTMoon();

// M4.1 C4: distance fog for the co-op atmosphere ("WOTLOOK FOG", driven by the game per wave).
// Exponential in the distance beyond Start, capped at MaxOpacity; opaque surfaces blend towards
// Color, additive ones fade, modulated ones go neutral. Off in the original look (F7).
struct WoTFogSettings
{
	bool On = false;
	FVector Color = FVector(0, 0, 0);
	float Density = 0.0f;
	float Start = 0.0f;
	float MaxOpacity = 0.0f;
	// M4.3: a ground-hugging layer (exponential in height above BaseZ) and the spell lights' glow in it
	float GroundDensity = 0.0f;   // per world unit at BaseZ (0 = no layer)
	float GroundBaseZ = 0.0f;     // world Z of the mist's floor
	float GroundFalloff = 120.0f; // world units per e-fold
	float GroundMax = 0.0f;       // opacity cap of the layer
	float Scatter = 0.15f;        // spell-light in-scattering strength in the mist (0 = none)
};

void WoTFogConfigure(const WoTFogSettings& S);
const WoTFogSettings& WoTFog();

// M4.2: per-pixel spell lights. Actors of the co-op class "CoopLight" (WoTCoop) are read through
// the engine's reflection every frame (position, linear colour, intensity, radius, source size,
// specular, shadow flag) and lit per pixel on lightmapped BSP and lit meshes, normal maps
// included, with a windowed inverse-square falloff. They are ADDED to the original lighting
// (the engine does not light them: the script sets LightType=LT_None while this renderer
// handles them, see CoopLight.uc). Off in the original look (F7), which lets the script fall
// back to the engine's own dynamic lights.
enum { WOT_MAX_SPELL_LIGHTS = 16, WOT_MAX_SPELL_SHADOWS = 2 };
struct WoTSpellLightSettings
{
	bool On = true;
	float Intensity = 1.0f;     // global multiplier (INI SpellLightIntensity)
	int MaxLights = 12;         // per frame, nearest/brightest first (INI SpellLightQuality: 4/8/12/16)
};
struct WoTSpellLight { FVector World, Cam, Color; float Radius, SourceRadius, Specular; bool Shadow; UObject* Actor; INT Index; };
void WoTSpellLightsConfigure(const WoTSpellLightSettings& S);
const WoTSpellLightSettings& WoTSpellLightSettingsGet();
void WoTSpellLightsUpdate(FSceneNode* Frame);
const std::vector<WoTSpellLight>& WoTSpellLights();	// selected for this frame (<= MaxLights)
bool WoTSpellLightsActive();
int WoTSpellLightsHandledProbe();	// 1 when the renderer lights CoopLight actors itself
extern float GWoTSoftDistance;	// M4.6: soft-particle fade distance in world units (0 = off)
// M4.6: the engine's reflection helpers shared with the strand pass (WoTStrands.cpp)
INT WoTFieldOffset(UClass* Class, const TCHAR* Name, DWORD* Mask = nullptr);
int WoTGatherFromLevel(ULevel* Level, UClass* Class, UObject** Out, int MaxOut);	// <0: actor list layout not recognised
// Shadow-map slot + 1 of selected light i this frame (0 = unshadowed); WoTSpellShadow.cpp.
int WoTSpellShadowSlot(int LightIndex);
struct WoTMaterialConstants;
void WoTSpellShadowFill(WoTMaterialConstants& C, FSceneNode* Frame);
void WoTCharShadowFill(WoTMaterialConstants& C);
// M4.3: dynamic casters (mesh polygons drawn last frame) are collected near shadowed spell lights and,
// with character moon shadows on, within this distance of the camera.
void WoTDynamicCasterSetup(bool CharacterShadows, const FVector& CameraWorld);

// Level polygons that cast moon shadows, as world-space triangles (x,y,z per vertex). Reads the
// model at the Unreal 226 layout, validating every index (SEH-protected). Returns the triangle
// count, or < 0 when the layout is not the expected one (shadows then stay off).
int WoTMoonCollectTriangles(UModel* Model, float* Out, int MaxTris, int* Casting, int* Skipped);

// Light-space mapping of the shadow map (set by WoTMoonShadow.cpp): u = dot(W, U.xyz) + U.w,
// v likewise, depth = dot(W, D.xyz) + D.w (0 nearest the moon). Ready = map rendered.
struct WoTMoonShadowInfo { bool Ready = false; vec4 U, V, D; int Res = 0; float TexelWorld = 0.0f, Extent = 0.0f; };
WoTMoonShadowInfo& WoTMoonShadow(int Map = 0);	// 0: moon direction, 1: zenith (open sky)

// Shader constants (pixel shader register b1). Must match "WoTMaterialUniforms" in Scene.frag.
struct WoTMaterialConstants
{
	vec4 Mode;          // x: neutral-light diagnostic, y: neutral ambient, z: neutral intensity, w: debug view
	vec4 NeutralDir;    // camera space, towards the light
	vec4 Fill;          // rgb: fill (moon) colour (0 = off), w: unused
	vec4 FillDir;       // camera space, towards the fill light
	vec4 CamToWorld[3]; // rows: world = Uncoords applied to a camera-space vector
	vec4 CamOrigin;     // xyz: camera position in world space (M3.3)
	vec4 MoonU[2], MoonV[2], MoonD[2];   // shadow-map mappings (WoTMoonShadowInfo): moon, zenith
	vec4 MoonParams[2]; // x: map ready, y: 1/resolution, z: depth bias, w: normal offset (world units)
	vec4 MoonSky;       // x: open-sky share of the moon colour (0 = directional moon only)
	vec4 Fog;           // M4.1: rgb fog colour, w density per world unit (0 = no fog)
	vec4 FogParams;     // M4.1: x start distance, y maximum opacity
	vec4 SpellInfo;     // M4.2: x light count, y debug view, z/w unused
	vec4 SpellPos[WOT_MAX_SPELL_LIGHTS];    // camera space xyz, w radius (world units)
	vec4 SpellColor[WOT_MAX_SPELL_LIGHTS];  // linear rgb * intensity, w source radius (softening)
	vec4 SpellParams[WOT_MAX_SPELL_LIGHTS]; // x specular, y shadow slot + 1 (0 = none), z/w unused
	vec4 SpellShadow[WOT_MAX_SPELL_SHADOWS]; // world position the shadow map was rendered from, w far plane
	vec4 SpellShadowParams;                 // x 1/resolution, y near plane, z field-of-view scale, w maps
	vec4 CharU, CharV, CharD;               // M4.3: character moon-shadow map mapping (like MoonU/V/D)
	vec4 CharParams;                        // x ready, y 1/resolution, z depth bias, w normal offset
	vec4 GroundFog;                         // M4.3: x base Z, y density, z falloff, w max opacity
	vec4 FogScatter;                        // M4.3: x spell-light in-scattering strength; M4.6: y soft-particle distance
	vec4 Params0[WOT_MAX_MATERIALS]; // x normal strength, y relief, z relief ambient, w green sign
	vec4 Params1[WOT_MAX_MATERIALS]; // x specular, y has roughness, z two-channel normal, w unused
};

void WoTMaterialFillConstants(FSceneNode* Frame, WoTMaterialConstants& C);

// Per-frame CPU accounting for the stats line.
extern long GWoTNMFacets, GWoTNMVertices, GWoTNMMeshPolys;
extern double GWoTNMCpuMs, GWoTLightSelectMs, GWoTMeshLightMs;

#endif
