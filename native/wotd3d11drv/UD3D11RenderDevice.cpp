// ALTERED SOURCE VERSION (zlib licence, clause 2): modified for The Wheel of Time by the Wheel of Time
// Community Mod (WOT configuration, see native/wotd3d11drv/README.md). Original: dpJudas/UT99VulkanDrv a29e9ac.

#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "CachedTexture.h"
#include "UTF16.h"
#include "FileResource.h"
#include "halffloat.h"
#include "WoTCompat.h"
#include "WoTHDTextures.h"
#include "WoTMaterials.h"
#include "WoTTextureJobs.h"

#ifdef WOT
// WOT: WoT's WinDrv treats BLIT_Direct3D as "create DirectDraw surfaces"; ask for a plain window like OpenGlDrv.
#define WOT_BLIT_API (BLIT_OpenGL | BLIT_HardwarePaint)
#define WOT_ISORTHO(v) WoTIsOrtho(v)
#define WOT_CLIENT_BRIGHTNESS(v) WoTClientBrightness(v)
#else
#define WOT_BLIT_API BLIT_Direct3D
#define WOT_ISORTHO(v) (v)->IsOrtho()
#define WOT_CLIENT_BRIGHTNESS(v) (v)->GetOuterUClient()->Brightness
#endif

#ifdef USE_SSE2
// Unfortunately this code is slower than what the compiler generates on its own ;(
#undef USE_SSE2
#endif

IMPLEMENT_CLASS(UD3D11RenderDevice);

#ifdef WOT
// WOT: the static UClass above is destroyed when the engine unloads this DLL at exit, after Core
// has shut down; its inline destructor (DECLARE_CLASS) would call ConditionalDestroy and crash in
// the engine allocator. This guard is constructed after it (same translation unit), so it is
// destroyed first and detaches the class object (UObject::Index = INDEX_NONE makes both
// ConditionalDestroy and ~UObject no-ops), like the engine's own objects at exit.
static struct WoTClassUnloadGuard
{
	~WoTClassUnloadGuard()
	{
		*(INT*)((BYTE*)UD3D11RenderDevice::StaticClass() + sizeof(void*)) = INDEX_NONE;
	}
} GWoTClassUnloadGuard;

// M4.6 diagnostic (process-only): WOT_TRACE_FRAME=<n> logs the order of the engine's draw calls in frame n
// (run-length collapsed) - used to find where the 3D view ends and the canvas (HUD) begins.
static int WoTTraceFrame()
{
	static int Target = -2;
	if (Target == -2)
	{
		wchar_t B[16];
		Target = GetEnvironmentVariableW(L"WOT_TRACE_FRAME", B, 16) ? _wtoi(B) : -1;
	}
	return Target;
}

// M4.6.1 diagnostic (process-only): WOT_TRACE_MOD=1 logs the first distinct modulated draws (function, flags, texture)
static void WoTTraceMod(const TCHAR* Fn, const FTextureInfo& Info, DWORD PolyFlags, DWORD Extra)
{
	static int On = -1, Count = 0;
	static std::set<std::wstring>* Seen = nullptr;
	if (On < 0)
	{
		wchar_t B[8];
		On = GetEnvironmentVariableW(L"WOT_TRACE_MOD", B, 8) ? 1 : 0;
		Seen = new std::set<std::wstring>();
	}
	if (!On || !(PolyFlags & (PF_Modulated | PF_Translucent)) || Count >= 60)
		return;
	if (!(PolyFlags & PF_Modulated) && !(Info.Texture && appStrstr(Info.Texture->GetPathName(), TEXT("ParticleSystems"))))
		return;
	TCHAR Key[512];
	appSprintf(Key, TEXT("%s flags=%08x extra=%08x tex=%s"), Fn, PolyFlags, Extra, Info.Texture ? Info.Texture->GetPathName() : TEXT("none"));
	if (!Seen->insert(std::wstring(Key)).second)
		return;
	Count++;
	debugf(TEXT("WOTD3D11: modulated draw %s frame=%d"), Key, (INT)GWoTStats.Frames);
}

void WoTTraceCall(const TCHAR* Kind, const void* Frame, const void* Parent, const void* Span, float Z, DWORD Flags, bool Flush)
{
	static TCHAR Last[256] = { 0 };
	static int Repeat = 0;
	if (WoTTraceFrame() < 0 || GWoTStats.Frames != WoTTraceFrame())
		return;
	TCHAR Sig[256];
	appSprintf(Sig, TEXT("%s frame=%p parent=%p span=%d z=%s flags=%08x"), Kind, Frame, Parent, Span ? 1 : 0,
		Z == 1.0f ? TEXT("1") : (Z <= 0.0f ? TEXT("<=0") : TEXT("depth")), Flags);
	if (appStrcmp(Sig, Last) == 0 && !Flush)
	{
		Repeat++;
		return;
	}
	if (Last[0])
		debugf(TEXT("WOTD3D11: trace %s x%d"), Last, Repeat + 1);
	appStrcpy(Last, Sig);
	Repeat = 0;
	if (Flush)
	{
		debugf(TEXT("WOTD3D11: trace %s (end of frame %d)"), Sig, (INT)GWoTStats.Frames);
		Last[0] = 0;
	}
}
#define WOT_TRACE(kind, frame, span, z, flags) WoTTraceCall(TEXT(kind), frame, (frame) ? (const void*)((const FSceneNode*)(frame))->Parent : nullptr, span, z, flags, false)
#else
#define WOT_TRACE(kind, frame, span, z, flags)
#endif

#include <initguid.h>
DEFINE_GUID(WKPDID_D3DDebugObjectName, 0x429b8c22, 0x9188, 0x4b0c, 0x87, 0x42, 0xac, 0xb0, 0xbf, 0x85, 0xc2, 0x00);

UD3D11RenderDevice::UD3D11RenderDevice()
{
}

void UD3D11RenderDevice::StaticConstructor()
{
	guard(UD3D11RenderDevice::StaticConstructor);

#ifdef WOT
	// WOT: WoT's URenderDevice does not have the Unreal 226 capability fields at the 226 offsets
	// (its config bools sit at 88..100 with packed masks, measured through reflection), and
	// writing the 226 layout makes WinDrv's ResizeViewport re-create the device in a loop. Leave
	// the engine-initialised fields alone and set only what the engine registered by name.
	WoTSetDeviceBool(this, TEXT("Coronas"), true);
	WoTSetDeviceBool(this, TEXT("ShinySurfaces"), true);
	WoTSetDeviceBool(this, TEXT("HighDetailActors"), true);
	WoTSetDeviceBool(this, TEXT("VolumetricLighting"), true);
	UseVSync = 1;
	AntialiasMode = 0;
	UsePrecache = 1;
#else
	SpanBased = 0;
	FullscreenOnly = 0;
	SupportsFogMaps = 1;
	SupportsDistanceFog = 0;
	SupportsTC = 1;
	SupportsLazyTextures = 0;
	PrefersDeferredLoad = 0;
	UseVSync = 1;
	AntialiasMode = 0;
	UsePrecache = 1;
	Coronas = 1;
	ShinySurfaces = 1;
#if !defined(UNREALGOLD)
	DetailTextures = 1;
#endif
	HighDetailActors = 1;
	VolumetricLighting = 1;
#endif

#if defined(OLDUNREAL469SDK)
	UseLightmapAtlas = 0; // Note: do not turn this on. It does not work and generates broken fogmaps.
	SupportsUpdateTextureRect = 1;
	SupportsDrawTileList = 1;
	MaxTextureSize = 4096;
	NeedsMaskedFonts = 0;
	DescFlags |= RDDESCF_Certified;
#endif

	GammaMode = 0;
	GammaOffset = 0.0f;
	GammaOffsetRed = 0.0f;
	GammaOffsetGreen = 0.0f;
	GammaOffsetBlue = 0.0f;

	LinearBrightness = 128; // 0.0f;
	Contrast = 128; // 1.0f;
	Saturation = 255; // 1.0f;
	GrayFormula = 1;

	Hdr = 0;
	HdrScale = 128;
#if !defined(OLDUNREAL469SDK)
	OccludeLines = 0;
#endif
	Bloom = 0;
	BloomAmount = 128;

	LODBias = 0.0f;
#ifdef WOT
	LightMode = 1; // WOT: OneXBlending - WoT's own D3DDrv modulates lightmaps 1x (measured: mean abs. error vs D3DDrv 14.3 -> 3.7)
#else
	LightMode = 0;
#endif
	RefreshRate = 0;

	GammaCorrectScreenshots = 1;
	UseDebugLayer = 0;
#ifdef WOT
	FPSLimit = 120;
	StatsEveryFrames = 600;
	FullscreenMode = 0;	// M4: 0 borderless (default), 1 exclusive (original path)
	new(GetClass(), TEXT("FullscreenMode"), RF_Public) UIntProperty(CPP_PROPERTY(FullscreenMode), TEXT("Display"), CPF_Config);
	// WOT (M3.3 fix): the engine packs config booleans into bit masks of its choosing (logged at
	// Init), so a default of 1 could never be switched off from the INI. Default-on settings are
	// all bits set; Init reduces every WOT boolean to its engine bit (or 0): the code tests !=0,
	// and the engine's SaveConfig at exit writes the same value back.
	HDTextures = 0xFFFFFFFF;
	NormalMapping = 0xFFFFFFFF;	// inert unless a material descriptor exists (M3.2)
	new(GetClass(), TEXT("HDTextures"), RF_Public) UBoolProperty(CPP_PROPERTY(HDTextures), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("NormalMapping"), RF_Public) UBoolProperty(CPP_PROPERTY(NormalMapping), TEXT("Display"), CPF_Config);
	// M3.3: defaults keep the original look (moonlight off); see docs/research/UNIFIED_LIGHTING.md.
	AsyncTextureLoading = 0xFFFFFFFF;
	MoonLight = 0;
	MoonLightShadows = 0xFFFFFFFF;
	MoonLightMeshes = 0xFFFFFFFF;
	MeshNormalMapping = 0;
	MoonLightIntensity = 0.065f;
	MoonLightColorR = 0.69f;
	MoonLightColorG = 0.77f;
	MoonLightColorB = 1.0f;
	MoonLightDirX = -0.3f;	// a high moon: Shadar Logoth's streets are deep between tall walls
	MoonLightDirY = 0.2f;
	MoonLightDirZ = 0.93f;
	MoonLightShadowResolution = 0;	// 0 = automatic (about 3 world units per texel, 2048..8192)
	MoonLightSky = 0.35f;
	new(GetClass(), TEXT("AsyncTextureLoading"), RF_Public) UBoolProperty(CPP_PROPERTY(AsyncTextureLoading), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLight"), RF_Public) UBoolProperty(CPP_PROPERTY(MoonLight), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightShadows"), RF_Public) UBoolProperty(CPP_PROPERTY(MoonLightShadows), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightMeshes"), RF_Public) UBoolProperty(CPP_PROPERTY(MoonLightMeshes), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MeshNormalMapping"), RF_Public) UBoolProperty(CPP_PROPERTY(MeshNormalMapping), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightIntensity"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightIntensity), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightColorR"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightColorR), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightColorG"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightColorG), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightColorB"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightColorB), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightDirX"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightDirX), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightDirY"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightDirY), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightDirZ"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightDirZ), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightSky"), RF_Public) UFloatProperty(CPP_PROPERTY(MoonLightSky), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("MoonLightShadowResolution"), RF_Public) UIntProperty(CPP_PROPERTY(MoonLightShadowResolution), TEXT("Display"), CPF_Config);
	// M4.2: per-pixel spell lights and their shadows (docs/research/DYNAMIC_SPELL_LIGHTING.md)
	SpellLights = 0xFFFFFFFF;
	SpellLightShadows = 0xFFFFFFFF;
	SpellLightIntensity = 1.0f;
	SpellLightQuality = 3;
	new(GetClass(), TEXT("SpellLights"), RF_Public) UBoolProperty(CPP_PROPERTY(SpellLights), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("SpellLightShadows"), RF_Public) UBoolProperty(CPP_PROPERTY(SpellLightShadows), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("SpellLightIntensity"), RF_Public) UFloatProperty(CPP_PROPERTY(SpellLightIntensity), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("SpellLightQuality"), RF_Public) UIntProperty(CPP_PROPERTY(SpellLightQuality), TEXT("Display"), CPF_Config);
	// M4.3: ambient occlusion and character moon shadows (docs/research/AMBIENT_OCCLUSION.md, DYNAMIC_SPELL_LIGHTING.md)
	AmbientOcclusion = 2;
	AOIntensity = 0.85f;
	AORadius = 72.0f;
	CharacterShadows = 0xFFFFFFFF;
	new(GetClass(), TEXT("AmbientOcclusion"), RF_Public) UIntProperty(CPP_PROPERTY(AmbientOcclusion), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("AOIntensity"), RF_Public) UFloatProperty(CPP_PROPERTY(AOIntensity), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("AORadius"), RF_Public) UFloatProperty(CPP_PROPERTY(AORadius), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("CharacterShadows"), RF_Public) UBoolProperty(CPP_PROPERTY(CharacterShadows), TEXT("Display"), CPF_Config);
	// M4.6: woven strands (WoTStrands.cpp) and soft particles
	WeaveStrands = 0xFFFFFFFF;
	SoftParticles = 0xFFFFFFFF;
	SoftParticleDistance = 24.0f;
	new(GetClass(), TEXT("WeaveStrands"), RF_Public) UBoolProperty(CPP_PROPERTY(WeaveStrands), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("SoftParticles"), RF_Public) UBoolProperty(CPP_PROPERTY(SoftParticles), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("SoftParticleDistance"), RF_Public) UFloatProperty(CPP_PROPERTY(SoftParticleDistance), TEXT("Display"), CPF_Config);
	// M4.7: local glow of strands and globes
	StrandGlow = 0xFFFFFFFF;
	GlowIntensity = 0.9f;
	GlowNear = 1.0f;
	GlowWide = 0.8f;
	GlowRadius = 2.2f;
	new(GetClass(), TEXT("StrandGlow"), RF_Public) UBoolProperty(CPP_PROPERTY(StrandGlow), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GlowIntensity"), RF_Public) UFloatProperty(CPP_PROPERTY(GlowIntensity), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GlowRadius"), RF_Public) UFloatProperty(CPP_PROPERTY(GlowRadius), TEXT("Display"), CPF_Config);
	StrandFilaments = 1;
	FlameQuality = 2;
	new(GetClass(), TEXT("FlameQuality"), RF_Public) UIntProperty(CPP_PROPERTY(FlameQuality), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("StrandFilaments"), RF_Public) UIntProperty(CPP_PROPERTY(StrandFilaments), TEXT("Display"), CPF_Config);
	// M4.7: screen-space distortion
	Distortion = 0xFFFFFFFF;
	DistortStrength = 1.0f;
	new(GetClass(), TEXT("Distortion"), RF_Public) UBoolProperty(CPP_PROPERTY(Distortion), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("DistortStrength"), RF_Public) UFloatProperty(CPP_PROPERTY(DistortStrength), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("FPSLimit"), RF_Public) UIntProperty(CPP_PROPERTY(FPSLimit), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("StatsEveryFrames"), RF_Public) UIntProperty(CPP_PROPERTY(StatsEveryFrames), TEXT("Display"), CPF_Config);
#endif

#if defined(OLDUNREAL469SDK)
	new(GetClass(), TEXT("UseLightmapAtlas"), RF_Public) UBoolProperty(CPP_PROPERTY(UseLightmapAtlas), TEXT("Display"), CPF_Config);
#endif

	new(GetClass(), TEXT("UseVSync"), RF_Public) UBoolProperty(CPP_PROPERTY(UseVSync), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("UsePrecache"), RF_Public) UBoolProperty(CPP_PROPERTY(UsePrecache), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GammaCorrectScreenshots"), RF_Public) UBoolProperty(CPP_PROPERTY(GammaCorrectScreenshots), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("UseDebugLayer"), RF_Public) UBoolProperty(CPP_PROPERTY(UseDebugLayer), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GammaOffset"), RF_Public) UFloatProperty(CPP_PROPERTY(GammaOffset), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GammaOffsetRed"), RF_Public) UFloatProperty(CPP_PROPERTY(GammaOffsetRed), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GammaOffsetGreen"), RF_Public) UFloatProperty(CPP_PROPERTY(GammaOffsetGreen), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GammaOffsetBlue"), RF_Public) UFloatProperty(CPP_PROPERTY(GammaOffsetBlue), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("LinearBrightness"), RF_Public) UByteProperty(CPP_PROPERTY(LinearBrightness), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("Contrast"), RF_Public) UByteProperty(CPP_PROPERTY(Contrast), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("Saturation"), RF_Public) UByteProperty(CPP_PROPERTY(Saturation), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("GrayFormula"), RF_Public) UIntProperty(CPP_PROPERTY(GrayFormula), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("Hdr"), RF_Public) UBoolProperty(CPP_PROPERTY(Hdr), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("HdrScale"), RF_Public) UByteProperty(CPP_PROPERTY(HdrScale), TEXT("Display"), CPF_Config);
#if !defined(OLDUNREAL469SDK)
	new(GetClass(), TEXT("OccludeLines"), RF_Public) UBoolProperty(CPP_PROPERTY(OccludeLines), TEXT("Display"), CPF_Config);
#endif
	new(GetClass(), TEXT("Bloom"), RF_Public) UBoolProperty(CPP_PROPERTY(Bloom), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("BloomAmount"), RF_Public) UByteProperty(CPP_PROPERTY(BloomAmount), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("LODBias"), RF_Public) UFloatProperty(CPP_PROPERTY(LODBias), TEXT("Display"), CPF_Config);
	new(GetClass(), TEXT("RefreshRate"), RF_Public) UIntProperty(CPP_PROPERTY(RefreshRate), TEXT("Display"), CPF_Config);

	UEnum* AntialiasModes = new(GetClass(), TEXT("AntialiasModes"))UEnum(nullptr);
	new(AntialiasModes->Names)FName(TEXT("Off"));
	new(AntialiasModes->Names)FName(TEXT("MSAA_2x"));
	new(AntialiasModes->Names)FName(TEXT("MSAA_4x"));
	new(GetClass(), TEXT("AntialiasMode"), RF_Public) UByteProperty(CPP_PROPERTY(AntialiasMode), TEXT("Display"), CPF_Config, AntialiasModes);

	UEnum* GammaModes = new(GetClass(), TEXT("GammaModes"))UEnum(nullptr);
	new(GammaModes->Names)FName(TEXT("D3D9"));
	new(GammaModes->Names)FName(TEXT("XOpenGL"));
	new(GetClass(), TEXT("GammaMode"), RF_Public) UByteProperty(CPP_PROPERTY(GammaMode), TEXT("Display"), CPF_Config, GammaModes);

	UEnum* LightModes = new(GetClass(), TEXT("LightModes"))UEnum(nullptr);
	new(LightModes->Names)FName(TEXT("Normal"));
	new(LightModes->Names)FName(TEXT("OneXBlending"));
	new(LightModes->Names)FName(TEXT("BrighterActors"));
	new(GetClass(), TEXT("LightMode"), RF_Public) UByteProperty(CPP_PROPERTY(LightMode), TEXT("Display"), CPF_Config, LightModes);

	unguard;
}

int UD3D11RenderDevice::GetSettingsMultisample()
{
	switch (AntialiasMode)
	{
	default:
	case 0: return 0;
	case 1: return 2;
	case 2: return 4;
	}
}

UBOOL UD3D11RenderDevice::Init(UViewport* InViewport, INT NewX, INT NewY, INT NewColorBytes, UBOOL Fullscreen)
{
	guard(UD3D11RenderDevice::Init);

	Viewport = InViewport;
	ActiveHdr = Hdr;
#ifdef WOT
	WoTLogLayout(this);
	{
		BITFIELD* Bools[] = { &HDTextures, &NormalMapping, &AsyncTextureLoading, &MoonLight, &MoonLightShadows, &MoonLightMeshes, &MeshNormalMapping,
			&SpellLights, &SpellLightShadows, &CharacterShadows, &WeaveStrands, &SoftParticles, &StrandGlow, &Distortion };
		const TCHAR* Names[] = { TEXT("HDTextures"), TEXT("NormalMapping"), TEXT("AsyncTextureLoading"), TEXT("MoonLight"),
			TEXT("MoonLightShadows"), TEXT("MoonLightMeshes"), TEXT("MeshNormalMapping"), TEXT("SpellLights"), TEXT("SpellLightShadows"), TEXT("CharacterShadows"),
			TEXT("WeaveStrands"), TEXT("SoftParticles"), TEXT("StrandGlow"), TEXT("Distortion") };
		for (int i = 0; i < 14; i++)
		{
			UBoolProperty* P = Cast<UBoolProperty>(FindField<UProperty>(GetClass(), Names[i]));
			DWORD Mask = P ? P->BitMask : 1u;
			*Bools[i] = (*Bools[i] & Mask) ? Mask : 0;	// keep the engine's bit: SaveConfig writes it back
		}
	}
	debugf(TEXT("WoTD3D11Drv: settings LightMode=%d GammaMode=%d GammaOffset=%f FPSLimit=%d"), LightMode, GammaMode, GammaOffset, FPSLimit);
	WoTLogCallers(L"Init");
	WoTHDScan(!!HDTextures);
	WoTMaterialScan(!!HDTextures);
	debugf(TEXT("WoTD3D11Drv: NormalMapping=%d MeshNormalMapping=%d AsyncTextureLoading=%d"), (INT)!!NormalMapping, (INT)!!MeshNormalMapping, (INT)!!AsyncTextureLoading);
	ApplyMoonSettings();
	ApplySpellSettings();
	ApplyAOSettings();
	{
		// M3.3: boolean settings - engine offset/mask vs the C++ member (config values must land there)
		struct { const TCHAR* Name; INT Offset; DWORD Value; } Bools[] = {
			{ TEXT("HDTextures"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, HDTextures), HDTextures },
			{ TEXT("NormalMapping"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, NormalMapping), NormalMapping },
			{ TEXT("AsyncTextureLoading"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, AsyncTextureLoading), AsyncTextureLoading },
			{ TEXT("MoonLight"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, MoonLight), MoonLight },
			{ TEXT("MoonLightShadows"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, MoonLightShadows), MoonLightShadows },
			{ TEXT("MoonLightMeshes"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, MoonLightMeshes), MoonLightMeshes },
			{ TEXT("MeshNormalMapping"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, MeshNormalMapping), MeshNormalMapping },
			{ TEXT("UseVSync"), (INT)STRUCT_OFFSET(UD3D11RenderDevice, UseVSync), UseVSync } };
		for (auto& B : Bools)
		{
			UBoolProperty* P = Cast<UBoolProperty>(FindField<UProperty>(GetClass(), B.Name));
			debugf(TEXT("WoTD3D11Drv: bool %s engine offset=%d mask=%08x header offset=%d value=%08x"), B.Name,
				P ? P->Offset : -1, P ? P->BitMask : 0, B.Offset, B.Value);
		}
	}
	debugf(TEXT("WoTD3D11Drv: reflection check UseVSync %d/%d FPSLimit %d/%d LODBias %d/%d"),
		WoTPropertyOffset(this, TEXT("UseVSync")), (INT)STRUCT_OFFSET(UD3D11RenderDevice, UseVSync),
		WoTPropertyOffset(this, TEXT("FPSLimit")), (INT)STRUCT_OFFSET(UD3D11RenderDevice, FPSLimit),
		WoTPropertyOffset(this, TEXT("LODBias")), (INT)STRUCT_OFFSET(UD3D11RenderDevice, LODBias));
#endif
	BufferCount = UseVSync ? 2 : 3;

	HDC screenDC = GetDC(0);
	DesktopResolution.Width = GetDeviceCaps(screenDC, HORZRES);
	DesktopResolution.Height = GetDeviceCaps(screenDC, VERTRES);
	ReleaseDC(0, screenDC);

	try
	{
		std::vector<D3D_FEATURE_LEVEL> featurelevels =
		{
			D3D_FEATURE_LEVEL_11_1,
			D3D_FEATURE_LEVEL_11_0,
			D3D_FEATURE_LEVEL_10_1,
			D3D_FEATURE_LEVEL_10_0
		};

		UINT deviceFlags = D3D11_CREATE_DEVICE_SINGLETHREADED | D3D11_CREATE_DEVICE_BGRA_SUPPORT;
		if (UseDebugLayer)
			deviceFlags |= D3D11_CREATE_DEVICE_DEBUG;

		// First try use a more recent way of creating the device and swap chain
		HRESULT result = D3D11CreateDevice(
			nullptr,
			D3D_DRIVER_TYPE_HARDWARE,
			0,
			deviceFlags,
			featurelevels.data(), (UINT)featurelevels.size(),
			D3D11_SDK_VERSION,
			Device.TypedInitPtr(),
			&FeatureLevel,
			Context.TypedInitPtr());
		if (FAILED(result))
			debugf(TEXT("D3D11Drv: Could not create a modern D3D11 device"));

		// Wonderful API you got here, Microsoft. Good job.
		ComPtr<IDXGIDevice2> dxgiDevice;
		ComPtr<IDXGIAdapter> dxgiAdapter;
		ComPtr<IDXGIFactory2> dxgiFactory;

		if (SUCCEEDED(result))
			result = Device->QueryInterface(dxgiDevice.GetIID(), dxgiDevice.InitPtr());
		else
			debugf(TEXT("D3D11Drv: Could not get IDXGIDevice2 interface for the D3D11 device"));

		if (SUCCEEDED(result))
			result = dxgiDevice->GetParent(dxgiAdapter.GetIID(), dxgiAdapter.InitPtr());
		else
			debugf(TEXT("D3D11Drv: Could not get IDXGIAdapter interface for the D3D11 device"));

		if (SUCCEEDED(result))
			result = dxgiAdapter->GetParent(dxgiFactory.GetIID(), dxgiFactory.InitPtr());
		else
			debugf(TEXT("D3D11Drv: Could not get IDXGIFactory2 interface for the D3D11 device"));

		if (SUCCEEDED(result))
		{
			ComPtr<IDXGIFactory5> dxgiFactory5;
			result = dxgiFactory->QueryInterface(dxgiFactory5.GetIID(), dxgiFactory5.InitPtr());
			if (SUCCEEDED(result))
			{
				INT support = 0;
				result = dxgiFactory5->CheckFeatureSupport(DXGI_FEATURE_PRESENT_ALLOW_TEARING, &support, sizeof(INT));
				if (SUCCEEDED(result))
				{
					DxgiSwapChainAllowTearing = support != 0;
				}
				else
				{
					debugf(TEXT("D3D11Drv: Device does not support DXGI_FEATURE_PRESENT_ALLOW_TEARING"));
				}
			}
			else
			{
				debugf(TEXT("D3D11Drv: Could not get IDXGIFactory5 interface for the D3D11 device"));
			}

			UINT swapChainFlags = DXGI_SWAP_CHAIN_FLAG_ALLOW_MODE_SWITCH;
			if (DxgiSwapChainAllowTearing)
				swapChainFlags |= DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING;

			DXGI_SWAP_CHAIN_DESC1 swapDesc = {};
			swapDesc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
			swapDesc.Width = NewX;
			swapDesc.Height = NewY;
			swapDesc.Format = ActiveHdr ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_R8G8B8A8_UNORM;
			swapDesc.BufferCount = BufferCount;
			swapDesc.SampleDesc.Count = 1;
			swapDesc.Scaling = DXGI_SCALING_STRETCH;
			swapDesc.SwapEffect = GIsEditor ? DXGI_SWAP_EFFECT_DISCARD : DXGI_SWAP_EFFECT_FLIP_DISCARD;
			swapDesc.Flags = swapChainFlags;
			swapDesc.AlphaMode = DXGI_ALPHA_MODE_IGNORE;
			result = dxgiFactory->CreateSwapChainForHwnd(Device, (HWND)Viewport->GetWindow(), &swapDesc, nullptr, nullptr, SwapChain1.TypedInitPtr());
			if (SUCCEEDED(result))
			{
				dxgiFactory->MakeWindowAssociation((HWND)Viewport->GetWindow(), DXGI_MWA_NO_ALT_ENTER);
			}
			else
			{
				debugf(TEXT("D3D11Drv: CreateSwapChainForHwnd failed"));
				DxgiSwapChainAllowTearing = false;
			}
		}
		if (SUCCEEDED(result))
		{
			result = SwapChain1->QueryInterface(SwapChain.GetIID(), SwapChain.InitPtr());
			if (FAILED(result))
				SwapChain1.reset();
		}
		else
		{
			Context.reset();
			Device.reset();
		}
		dxgiFactory.reset();
		dxgiAdapter.reset();
		dxgiDevice.reset();

		// We still don't have a swap chain. Let's try the older Windows 7 API
		if (!SwapChain)
		{
			debugf(TEXT("D3D11Drv: Modern D3D11 device creation failed. Falling back to Windows 7"));

			DXGI_SWAP_CHAIN_DESC swapDesc = {};
			swapDesc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
			swapDesc.BufferDesc.Width = NewX;
			swapDesc.BufferDesc.Height = NewY;
			swapDesc.BufferDesc.Format = ActiveHdr ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_R8G8B8A8_UNORM;
			swapDesc.BufferCount = BufferCount;
			swapDesc.SampleDesc.Count = 1;
			swapDesc.OutputWindow = (HWND)Viewport->GetWindow();
			swapDesc.Windowed = TRUE;
			swapDesc.Flags = DXGI_SWAP_CHAIN_FLAG_ALLOW_MODE_SWITCH;
			if (RefreshRate != 0)
			{
				swapDesc.BufferDesc.RefreshRate.Numerator = RefreshRate;
				swapDesc.BufferDesc.RefreshRate.Denominator = 1;
			}
			else
			{
				DEVMODE devmode = {};
				devmode.dmSize = sizeof(DEVMODE);
				if (EnumDisplaySettings(nullptr, ENUM_CURRENT_SETTINGS, &devmode) && devmode.dmDisplayFrequency > 1)
				{
					swapDesc.BufferDesc.RefreshRate.Numerator = devmode.dmDisplayFrequency;
					swapDesc.BufferDesc.RefreshRate.Denominator = 1;
				}
			}

			// First try create a swap chain for Windows 8 and newer. If that fails, try the old for Windows 7
			HRESULT result = E_FAIL;
			for (DXGI_SWAP_EFFECT swapeffect : { GIsEditor ? DXGI_SWAP_EFFECT_DISCARD : DXGI_SWAP_EFFECT_FLIP_DISCARD, DXGI_SWAP_EFFECT_DISCARD })
			{
				swapDesc.SwapEffect = swapeffect;

				result = D3D11CreateDeviceAndSwapChain(
					nullptr,
					D3D_DRIVER_TYPE_HARDWARE,
					0,
					deviceFlags,
					featurelevels.data(), (UINT)featurelevels.size(),
					D3D11_SDK_VERSION,
					&swapDesc,
					SwapChain.TypedInitPtr(),
					Device.TypedInitPtr(),
					&FeatureLevel,
					Context.TypedInitPtr());
				if (SUCCEEDED(result))
					break;

				debugf(TEXT("D3D11Drv: Could not use DXGI_SWAP_EFFECT_FLIP_DISCARD. Falling back to DXGI_SWAP_EFFECT_DISCARD"));
			}
			ThrowIfFailed(result, "D3D11CreateDeviceAndSwapChain failed");
		}

		if (UseDebugLayer)
		{
			result = Device->QueryInterface(DebugLayer.GetIID(), DebugLayer.InitPtr());
			if (SUCCEEDED(result))
			{
				result = DebugLayer->QueryInterface(InfoQueue.GetIID(), InfoQueue.InitPtr());
				if (SUCCEEDED(result))
				{
					std::initializer_list<D3D11_MESSAGE_ID> denyList =
					{
						D3D11_MESSAGE_ID_SETPRIVATEDATA_CHANGINGPARAMS
					};
					D3D11_INFO_QUEUE_FILTER filter = {};
					filter.DenyList.NumIDs = (UINT)denyList.size();
					filter.DenyList.pIDList = const_cast<D3D11_MESSAGE_ID*>(denyList.begin());
					result = InfoQueue->AddStorageFilterEntries(&filter);

					// result = InfoQueue->SetBreakOnSeverity(D3D11_MESSAGE_SEVERITY_CORRUPTION, TRUE);
					// result = InfoQueue->SetBreakOnSeverity(D3D11_MESSAGE_SEVERITY_ERROR, TRUE);
				}
			}
			else
			{
				debugf(TEXT("D3D11Drv: Could not get ID3D11Debug interface"));
			}
		}

		SetDebugName(Device, "D3D11Drv.Device");
		SetDebugName(Context, "D3D11Drv.Context");

		SetColorSpace();

		CreateScenePass();
		CreatePresentPass();
		CreateBloomPass();
#ifdef WOT
		WoTAOCreate();
		WoTStrandsCreate();	// M4.6
		WoTGlobesCreate();	// M4.6.1
		WoTGlowCreate();	// M4.7
		WoTDistortCreate();	// M4.7
		WoTFlamesCreate();	// M4.7.1
#endif

		Textures.reset(new TextureManager(this));
		Uploads.reset(new UploadManager(this));
#ifdef WOT
		WoTJobsInit(this, !!AsyncTextureLoading, 4.0);
#endif
	}
	catch (_com_error error)
	{
		debugf(TEXT("Could not create d3d11 renderer: [_com_error] %s"), error.ErrorMessage());
		Exit();
		return 0;
	}
	catch (const std::exception& e)
	{
		debugf(TEXT("Could not create d3d11 renderer: %s"), to_utf16(e.what()).c_str());
		Exit();
		return 0;
	}

	if (!SetRes(NewX, NewY, NewColorBytes, Fullscreen))
	{
		Exit();
		return 0;
	}

	return 1;
	unguard;
}

void UD3D11RenderDevice::PrintDebugLayerMessages()
{
	if (InfoQueue)
	{
		UINT64 count = InfoQueue->GetNumStoredMessages();
		for (UINT64 i = 0; i < count; i++)
		{
			SIZE_T msgLength = 0;
			HRESULT result = InfoQueue->GetMessage(i, nullptr, &msgLength);
			if (msgLength >= sizeof(D3D11_MESSAGE))
			{
				std::vector<uint8_t> buffer(msgLength);
				D3D11_MESSAGE* msg = (D3D11_MESSAGE*)buffer.data();
				result = InfoQueue->GetMessage(i, msg, &msgLength);
				if (SUCCEEDED(result))
				{
					std::string description = msg->pDescription;
					bool found = SeenDebugMessages.find(description) != SeenDebugMessages.end();
					if (!found)
					{
						if (TotalSeenDebugMessages < 20)
						{
							TotalSeenDebugMessages++;
							SeenDebugMessages.insert(description);

							const char* severitystr = "unknown";
							switch (msg->Severity)
							{
							case D3D11_MESSAGE_SEVERITY_CORRUPTION: severitystr = "corruption"; break;
							case D3D11_MESSAGE_SEVERITY_ERROR: severitystr = "error"; break;
							case D3D11_MESSAGE_SEVERITY_WARNING: severitystr = "warning"; break;
							case D3D11_MESSAGE_SEVERITY_INFO: severitystr = "info"; break;
							case D3D11_MESSAGE_SEVERITY_MESSAGE: severitystr = "message"; break;
							}
							debugf(TEXT("D3D11Drv: [%s] %s"), to_utf16(severitystr).c_str(), to_utf16(msg->pDescription).c_str());
						}
					}
				}
			}
		}
		InfoQueue->ClearStoredMessages();
	}
}

void UD3D11RenderDevice::SetColorSpace()
{
	if (ActiveHdr)
	{
		ComPtr<IDXGISwapChain3> swapChain3;
		HRESULT result = SwapChain->QueryInterface(swapChain3.GetIID(), swapChain3.InitPtr());
		if (SUCCEEDED(result))
		{
			UINT support = 0;
			result = swapChain3->CheckColorSpaceSupport(DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020, &support);
			if (SUCCEEDED(result) && (support & DXGI_SWAP_CHAIN_COLOR_SPACE_SUPPORT_FLAG_PRESENT) == DXGI_SWAP_CHAIN_COLOR_SPACE_SUPPORT_FLAG_PRESENT)
			{
				result = swapChain3->SetColorSpace1(DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020);
				if (FAILED(result))
				{
					debugf(TEXT("D3D11Drv: IDXGISwapChain3.SetColorSpace1(DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020) failed"));
				}
			}
			else
			{
				debugf(TEXT("D3D11Drv: Swap chain does not support DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020"));
			}
		}
	}
}

class SetResCallLock
{
public:
	SetResCallLock(bool &value) : value(value)
	{
		value = true;
	}
	~SetResCallLock()
	{
		value = false;
	}
	bool& value;
};

#ifdef WOT
// M4 D1: borderless fullscreen. The engine's exclusive path (WinDrv ResizeViewport with
// BLIT_Fullscreen) needs DirectDraw - which the co-op profile turns off because DirectDraw parks the
// window off-screen on multi-monitor / high-DPI desktops - and changes the display mode. Here the
// fullscreen request keeps WinDrv in its windowed path; the window becomes a borderless popup that
// covers its monitor at the monitor's resolution (no mode switch, alt-tab safe). FullscreenMode=1
// restores the original exclusive path. WinDrv never sees BLIT_Fullscreen, so its F12 toggle always
// asks for fullscreen (by recreating the device): a request arriving right after the borderless
// device exited means "back to the window".
static bool GWoTBorderless;
static LONG GWoTSavedStyle, GWoTSavedExStyle;
static RECT GWoTSavedRect;
static double GWoTBorderlessExitAt = -100.0;

static double WoTSeconds()
{
	LARGE_INTEGER C, F;
	QueryPerformanceCounter(&C);
	QueryPerformanceFrequency(&F);
	return (double)C.QuadPart / (double)F.QuadPart;
}

static void WoTRestoreWindow(HWND Wnd)
{
	if (!GWoTBorderless || !Wnd)
		return;
	SetWindowLongW(Wnd, GWL_STYLE, GWoTSavedStyle);
	SetWindowLongW(Wnd, GWL_EXSTYLE, GWoTSavedExStyle);
	SetWindowPos(Wnd, HWND_NOTOPMOST, GWoTSavedRect.left, GWoTSavedRect.top, GWoTSavedRect.right - GWoTSavedRect.left,
		GWoTSavedRect.bottom - GWoTSavedRect.top, SWP_FRAMECHANGED | SWP_SHOWWINDOW);
	GWoTBorderless = false;
	debugf(TEXT("WOTD3D11: borderless fullscreen off, window restored"));
}

UBOOL UD3D11RenderDevice::SetResBorderless(INT NewColorBytes)
{
	HWND Wnd = (HWND)Viewport->GetWindow();
	MONITORINFO Mi = {};
	Mi.cbSize = sizeof(Mi);
	if (!Wnd || !GetMonitorInfoW(MonitorFromWindow(Wnd, MONITOR_DEFAULTTOPRIMARY), &Mi))
		return FALSE;
	INT W = Mi.rcMonitor.right - Mi.rcMonitor.left, H = Mi.rcMonitor.bottom - Mi.rcMonitor.top;
	if (!GWoTBorderless)
	{
		GWoTSavedStyle = GetWindowLongW(Wnd, GWL_STYLE);
		GWoTSavedExStyle = GetWindowLongW(Wnd, GWL_EXSTYLE);
		GetWindowRect(Wnd, &GWoTSavedRect);
	}
	if (!Viewport->ResizeViewport(BLIT_HardwarePaint | WOT_BLIT_API, W, H, NewColorBytes))
	{
		debugf(TEXT("Viewport.ResizeViewport failed (borderless %d x %d)"), W, H);
		return FALSE;
	}
	SetWindowLongW(Wnd, GWL_STYLE, (GWoTSavedStyle & ~(WS_CAPTION | WS_THICKFRAME | WS_SYSMENU | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_BORDER | WS_DLGFRAME)) | WS_POPUP | WS_VISIBLE);
	SetWindowLongW(Wnd, GWL_EXSTYLE, GWoTSavedExStyle & ~(WS_EX_WINDOWEDGE | WS_EX_CLIENTEDGE | WS_EX_DLGMODALFRAME));
	SetWindowPos(Wnd, HWND_TOP, Mi.rcMonitor.left, Mi.rcMonitor.top, W, H, SWP_FRAMECHANGED | SWP_SHOWWINDOW);
	GWoTBorderless = true;
	CurrentSizeX = W;
	CurrentSizeY = H;
	CurrentFullscreen = 0;	// no exclusive mode to leave
	BufferCount = UseVSync ? 2 : 3;
	if (!UpdateSwapChain())
		return FALSE;
	debugf(TEXT("WOTD3D11: borderless fullscreen %d x %d at (%d, %d)"), W, H, (INT)Mi.rcMonitor.left, (INT)Mi.rcMonitor.top);
	SaveConfig();
	Flush();
	return 1;
}
#endif

UBOOL UD3D11RenderDevice::SetRes(INT NewX, INT NewY, INT NewColorBytes, UBOOL Fullscreen)
{
	guard(UD3D11RenderDevice::SetRes);

	debugf(TEXT("D3D11Drv: SetRes(%d, %d, %d, %d) called"), NewX, NewY, NewColorBytes, Fullscreen);
#ifdef WOT
	WoTLogCallers(L"SetRes");
#endif

	if (InSetResCall)
	{
		debugf(TEXT("D3D11Drv: Ignoring recursive SetRes(%d, %d, %d, %d) call"), NewX, NewY, NewColorBytes, Fullscreen);
		return TRUE;
	}
	SetResCallLock lock(InSetResCall);

	ReleaseSwapChainResources();
#ifdef WOT
	if (FullscreenMode == 0)
	{
		// F12 recreates the device asking for fullscreen again: just after a borderless exit = toggle back
		// (WinDrv first re-creates the device windowed, then asks for fullscreen: only the fullscreen
		// request consumes the toggle)
		bool Toggle = Fullscreen && WoTSeconds() - GWoTBorderlessExitAt < 2.0;
		if (Fullscreen)
			GWoTBorderlessExitAt = -100.0;
		if (Fullscreen && !Toggle)
			return SetResBorderless(NewColorBytes);
		if (Toggle)
		{
			Fullscreen = 0;
			if (GWoTSavedRect.right > GWoTSavedRect.left)
			{
				RECT Cl = { 0, 0, 0, 0 };
				AdjustWindowRectEx(&Cl, GWoTSavedStyle, FALSE, GWoTSavedExStyle);
				NewX = (GWoTSavedRect.right - GWoTSavedRect.left) - (Cl.right - Cl.left);
				NewY = (GWoTSavedRect.bottom - GWoTSavedRect.top) - (Cl.bottom - Cl.top);
			}
			GWoTBorderless = true;
		}
		WoTRestoreWindow((HWND)Viewport->GetWindow());
	}
#endif

	// Resize the swap chain buffers before doing the mode switch. Shouldn't really make any difference but you never know!
	if (Fullscreen)
	{
		UINT flags = DXGI_SWAP_CHAIN_FLAG_ALLOW_MODE_SWITCH;
		if (DxgiSwapChainAllowTearing)
			flags |= DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING;
		SwapChain->ResizeBuffers(UseVSync ? 2 : 3, NewX, NewY, ActiveHdr ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_R8G8B8A8_UNORM, flags);
	}

	HRESULT result;

	DXGI_MODE_DESC modeDesc = {};
	modeDesc.Width = NewX;
	modeDesc.Height = NewY;
	modeDesc.Format = ActiveHdr ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_R8G8B8A8_UNORM;
	if (RefreshRate != 0)
	{
		modeDesc.RefreshRate.Numerator = RefreshRate;
		modeDesc.RefreshRate.Denominator = 1;
	}
	else
	{
		DEVMODE devmode = {};
		devmode.dmSize = sizeof(DEVMODE);
		if (EnumDisplaySettings(nullptr, ENUM_CURRENT_SETTINGS, &devmode) && devmode.dmDisplayFrequency > 1)
		{
			modeDesc.RefreshRate.Numerator = devmode.dmDisplayFrequency;
			modeDesc.RefreshRate.Denominator = 1;
		}
	}

	if (Fullscreen)
	{
		IDXGIOutput* output = nullptr;
		result = SwapChain->GetContainingOutput(&output);
		if (SUCCEEDED(result))
		{
			DXGI_MODE_DESC modeToMatch = modeDesc;
			DXGI_MODE_DESC modeFound = {};
			result = output->FindClosestMatchingMode(&modeToMatch, &modeFound, Device);
			if (SUCCEEDED(result))
			{
				if (modeToMatch.Width == modeFound.Width && modeToMatch.Height == modeFound.Height)
				{
					modeDesc = modeFound;
				}
				else
				{
					debugf(TEXT("FindClosestMatchingMode could not find a mode with the specified resolution (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
				}
			}
			else
			{
				debugf(TEXT("FindClosestMatchingMode failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
			}
			NewX = modeDesc.Width;
			NewY = modeDesc.Height;
			output->Release();
		}
		else
		{
			debugf(TEXT("GetContainingOutput failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
		}

		debugf(TEXT("D3D11Drv: Calling Viewport->ResizeViewport(BLIT_Fullscreen | BLIT_Direct3D, %d, %d, %d)"), NewX, NewY, NewColorBytes);

		// If we are going fullscreen we want to resize the window *prior* to entering fullscreen.
		if (!Viewport->ResizeViewport(BLIT_Fullscreen | WOT_BLIT_API, NewX, NewY, NewColorBytes))
		{
			debugf(TEXT("Viewport.ResizeViewport failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
			return FALSE;
		}

		result = SwapChain->SetFullscreenState(TRUE, nullptr);
		if (FAILED(result))
		{
			debugf(TEXT("SwapChain.SetFullscreenState failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
			// Don't fail this as it can happen if the application isn't the foreground process
		}

		result = SwapChain->ResizeTarget(&modeDesc);
		if (FAILED(result))
		{
			debugf(TEXT("SwapChain.ResizeTarget failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
		}
	}
	else
	{
		if (CurrentFullscreen)
		{
			result = SwapChain->SetFullscreenState(FALSE, nullptr);
			if (FAILED(result))
			{
				debugf(TEXT("SwapChain.SetFullscreenState failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
				// Don't fail this as it can happen if the application isn't the foreground process
			}

			result = SwapChain->ResizeTarget(&modeDesc);
			if (FAILED(result))
			{
				debugf(TEXT("SwapChain.ResizeTarget failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
			}
		}

		debugf(TEXT("D3D11Drv: Calling Viewport->ResizeViewport(BLIT_HardwarePaint | BLIT_Direct3D, %d, %d, %d)"), NewX, NewY, NewColorBytes);

		// If we exiting fullscreen, we want to resize/reposition the window *after* exiting fullscreen
		if (!Viewport->ResizeViewport(BLIT_HardwarePaint | WOT_BLIT_API, NewX, NewY, NewColorBytes))
		{
			debugf(TEXT("Viewport.ResizeViewport failed (%d, %d, %d, %d)"), NewX, NewY, NewColorBytes, (INT)Fullscreen);
			return FALSE;
		}
	}

	CurrentSizeX = NewX;
	CurrentSizeY = NewY;
	CurrentFullscreen = Fullscreen;

	BufferCount = UseVSync ? 2 : 3;
	if (!UpdateSwapChain())
		return FALSE;

	SaveConfig();

#if defined(UNREALGOLD)
	Flush();
#else
	Flush(1);
#endif

	return 1;
	unguard;
}

void UD3D11RenderDevice::ReleaseSwapChainResources()
{
	BackBuffer.reset();
	BackBufferView.reset();
}

bool UD3D11RenderDevice::UpdateSwapChain()
{
	UINT flags = DXGI_SWAP_CHAIN_FLAG_ALLOW_MODE_SWITCH;
	if (DxgiSwapChainAllowTearing)
		flags |= DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING;

	debugf(TEXT("D3D11Drv: Updating SwapChain size to %d x %d"), CurrentSizeX, CurrentSizeY);

	HRESULT result = SwapChain->ResizeBuffers(BufferCount, CurrentSizeX, CurrentSizeY, ActiveHdr ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_R8G8B8A8_UNORM, flags);
	if (FAILED(result))
	{
		return false;
	}

	SetColorSpace();

	if (CurrentSizeX && CurrentSizeY)
	{
		try
		{
			debugf(TEXT("D3D11Drv: Resizing scene buffers to %d x %d"), CurrentSizeX, CurrentSizeY);

			ResizeSceneBuffers(CurrentSizeX, CurrentSizeY, GetSettingsMultisample());
		}
		catch (const std::exception& e)
		{
			debugf(TEXT("Could not resize scene buffers: %s"), to_utf16(e.what()).c_str());
			return false;
		}
	}

	result = SwapChain->GetBuffer(0, __uuidof(ID3D11Texture2D), (void**)&BackBuffer);
	if (FAILED(result))
		return false;
	SetDebugName(BackBuffer, "BackBuffer");

	result = Device->CreateRenderTargetView(BackBuffer, nullptr, BackBufferView.TypedInitPtr());
	if (FAILED(result))
		return false;
	SetDebugName(BackBufferView, "BackBufferView");

	return true;
}

void UD3D11RenderDevice::Exit()
{
	guard(UD3D11RenderDevice::Exit);

	debugf(TEXT("D3D11Drv: exit called"));
#ifdef WOT
	WoTLogCallers(L"Exit");
#endif
#ifdef WOT
	GWoTStats.Report(TEXT("exit"), Device);
	debugf(TEXT("WOTD3D11: exit texture-jobs queued=%d done=%d from-cache=%d failed=%d discarded=%d create-max=%.3fms"),
		(INT)GWoTJobsQueued, (INT)GWoTJobsDone, (INT)GWoTJobsFromCache, (INT)GWoTJobsFailed, (INT)GWoTJobsDiscarded, GWoTJobsCreateMsMax);
	WoTJobsShutdown();
	WoTGpuRelease();
	WoTMoonShadowRelease();
	WoTSpellShadowRelease();
	WoTAORelease();
	WoTStrandsRelease();	// M4.6
	WoTGlobesRelease();	// M4.6.1
	WoTGlowRelease();	// M4.7
	WoTDistortRelease();	// M4.7
	WoTFlamesRelease();	// M4.7.1
#endif

	UnmapVertices();

	ReleaseSwapChainResources();
	if (CurrentFullscreen && SwapChain)
		SwapChain->SetFullscreenState(FALSE, nullptr);
#ifdef WOT
	if (GWoTBorderless)
	{
		GWoTBorderlessExitAt = WoTSeconds();
		WoTRestoreWindow(Viewport ? (HWND)Viewport->GetWindow() : nullptr);
	}
#endif

	PrintDebugLayerMessages();

	if (Context)
		Context->ClearState();

	Uploads.reset();
	Textures.reset();
#ifdef WOT
	WoTMaterialRelease();
#endif
	ReleasePresentPass();
	ReleaseBloomPass();
	ReleaseScenePass();
	ReleaseSceneBuffers();
	BackBufferView.reset();
	BackBuffer.reset();
	SwapChain.reset();
	SwapChain1.reset();
	Context.reset();

	if (DebugLayer)
	{
		DebugLayer->ReportLiveDeviceObjects(/*D3D11_RLDO_SUMMARY |*/ D3D11_RLDO_DETAIL | D3D11_RLDO_IGNORE_INTERNAL);
		PrintDebugLayerMessages();
	}

	InfoQueue.reset();
	DebugLayer.reset();

	if (Device)
	{
		Device->AddRef();
		int count = Device->Release();
		Device.reset();
		debugf(TEXT("D3D11Drv: D3D11Drv.Device refcount is now %d"), count - 1);
	}

	unguard;
}

void UD3D11RenderDevice::ResizeSceneBuffers(int width, int height, int multisample)
{
	multisample = std::max(multisample, 1);

	if (SceneBuffers.Width == width && SceneBuffers.Height == height && multisample == SceneBuffers.Multisample && SceneBuffers.ColorBuffer && SceneBuffers.HitBuffer && SceneBuffers.PPHitBuffer && SceneBuffers.StagingHitBuffer && SceneBuffers.DepthBuffer && SceneBuffers.PPImage[0] && SceneBuffers.PPImage[1])
		return;

	SceneBuffers.ColorBufferView.reset();
	SceneBuffers.HitBufferView.reset();
	SceneBuffers.HitBufferShaderView.reset();
	SceneBuffers.PPHitBufferView.reset();
	SceneBuffers.DepthBufferView.reset();
	for (int i = 0; i < 2; i++)
	{
		SceneBuffers.PPImageShaderView[i].reset();
		SceneBuffers.PPImageView[i].reset();
		SceneBuffers.PPImage[i].reset();
	}
	SceneBuffers.ColorBuffer.reset();
	SceneBuffers.StagingHitBuffer.reset();
	SceneBuffers.PPHitBuffer.reset();
	SceneBuffers.HitBuffer.reset();
	SceneBuffers.DepthBuffer.reset();

	for (PPBlurLevel& level : SceneBuffers.BlurLevels)
	{
		level.VTexture.reset();
		level.VTextureRTV.reset();
		level.VTextureSRV.reset();
		level.HTexture.reset();
		level.HTextureRTV.reset();
		level.HTextureSRV.reset();
	}

	SceneBuffers.Width = width;
	SceneBuffers.Height = height;
	SceneBuffers.Multisample = multisample;

	D3D11_TEXTURE2D_DESC texDesc = {};
	texDesc.Usage = D3D11_USAGE_DEFAULT;
	texDesc.BindFlags = D3D11_BIND_RENDER_TARGET;
	texDesc.Width = SceneBuffers.Width;
	texDesc.Height = SceneBuffers.Height;
	texDesc.MipLevels = 1;
	texDesc.ArraySize = 1;
	texDesc.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
	texDesc.SampleDesc.Count = SceneBuffers.Multisample;
	texDesc.SampleDesc.Quality = SceneBuffers.Multisample > 1 ? D3D11_STANDARD_MULTISAMPLE_PATTERN : 0;
	HRESULT result = Device->CreateTexture2D(&texDesc, nullptr, SceneBuffers.ColorBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateTexture2D(ColorBuffer) failed");
	SetDebugName(SceneBuffers.ColorBuffer, "SceneBuffers.ColorBuffer");

	texDesc = {};
	texDesc.Usage = D3D11_USAGE_DEFAULT;
	texDesc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
	texDesc.Width = SceneBuffers.Width;
	texDesc.Height = SceneBuffers.Height;
	texDesc.MipLevels = 1;
	texDesc.ArraySize = 1;
	texDesc.Format = DXGI_FORMAT_R32_UINT;
	texDesc.SampleDesc.Count = SceneBuffers.Multisample;
	texDesc.SampleDesc.Quality = SceneBuffers.Multisample > 1 ? D3D11_STANDARD_MULTISAMPLE_PATTERN : 0;
	result = Device->CreateTexture2D(&texDesc, nullptr, SceneBuffers.HitBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateTexture2D(HitBuffer) failed");
	SetDebugName(SceneBuffers.HitBuffer, "SceneBuffers.HitBuffer");

	texDesc = {};
	texDesc.Usage = D3D11_USAGE_DEFAULT;
	texDesc.BindFlags = D3D11_BIND_RENDER_TARGET;
	texDesc.Width = SceneBuffers.Width;
	texDesc.Height = SceneBuffers.Height;
	texDesc.MipLevels = 1;
	texDesc.ArraySize = 1;
	texDesc.Format = DXGI_FORMAT_R32_UINT;
	texDesc.SampleDesc.Count = 1;
	texDesc.SampleDesc.Quality = 0;
	result = Device->CreateTexture2D(&texDesc, nullptr, SceneBuffers.PPHitBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateTexture2D(PPHitBuffer) failed");
	SetDebugName(SceneBuffers.PPHitBuffer, "SceneBuffers.PPHitBuffer");

	texDesc = {};
	texDesc.Usage = D3D11_USAGE_STAGING;
	texDesc.BindFlags = 0;
	texDesc.Width = SceneBuffers.Width;
	texDesc.Height = SceneBuffers.Height;
	texDesc.MipLevels = 1;
	texDesc.ArraySize = 1;
	texDesc.Format = DXGI_FORMAT_R32_UINT;
	texDesc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
	texDesc.SampleDesc.Count = 1;
	texDesc.SampleDesc.Quality = 0;
	result = Device->CreateTexture2D(&texDesc, nullptr, SceneBuffers.StagingHitBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateTexture2D(StagingHitBuffer) failed");
	SetDebugName(SceneBuffers.StagingHitBuffer, "SceneBuffers.StagingHitBuffer");

	texDesc = {};
	texDesc.Usage = D3D11_USAGE_DEFAULT;
	texDesc.BindFlags = D3D11_BIND_DEPTH_STENCIL;
	texDesc.Width = SceneBuffers.Width;
	texDesc.Height = SceneBuffers.Height;
	texDesc.MipLevels = 1;
	texDesc.ArraySize = 1;
	texDesc.Format = DXGI_FORMAT_D32_FLOAT;
	texDesc.SampleDesc.Count = SceneBuffers.Multisample;
	texDesc.SampleDesc.Quality = SceneBuffers.Multisample > 1 ? D3D11_STANDARD_MULTISAMPLE_PATTERN : 0;
	result = Device->CreateTexture2D(&texDesc, nullptr, SceneBuffers.DepthBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateTexture2D(DepthBuffer) failed");
	SetDebugName(SceneBuffers.DepthBuffer, "SceneBuffers.DepthBuffer");

	for (int i = 0; i < 2; i++)
	{
		texDesc = {};
		texDesc.Usage = D3D11_USAGE_DEFAULT;
		texDesc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
		texDesc.Width = SceneBuffers.Width;
		texDesc.Height = SceneBuffers.Height;
		texDesc.MipLevels = 1;
		texDesc.ArraySize = 1;
		texDesc.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
		texDesc.SampleDesc.Count = 1;
		texDesc.SampleDesc.Quality = 0;
		result = Device->CreateTexture2D(&texDesc, nullptr, SceneBuffers.PPImage[i].TypedInitPtr());
		ThrowIfFailed(result, "CreateTexture2D(PPImage) failed");
		SetDebugName(SceneBuffers.PPImage[i], "SceneBuffers.PPImage");
	}

	result = Device->CreateRenderTargetView(SceneBuffers.ColorBuffer, nullptr, SceneBuffers.ColorBufferView.TypedInitPtr());
	ThrowIfFailed(result, "CreateRenderTargetView(ColorBuffer) failed");
	SetDebugName(SceneBuffers.ColorBufferView, "SceneBuffers.ColorBufferView");

	result = Device->CreateRenderTargetView(SceneBuffers.HitBuffer, nullptr, SceneBuffers.HitBufferView.TypedInitPtr());
	ThrowIfFailed(result, "CreateRenderTargetView(HitBuffer) failed");
	SetDebugName(SceneBuffers.HitBufferView, "SceneBuffers.HitBufferView");

	result = Device->CreateShaderResourceView(SceneBuffers.HitBuffer, nullptr, SceneBuffers.HitBufferShaderView.TypedInitPtr());
	ThrowIfFailed(result, "CreateShaderResourceView(HitBuffer) failed");
	SetDebugName(SceneBuffers.HitBufferShaderView, "SceneBuffers.HitBufferShaderView");

	result = Device->CreateRenderTargetView(SceneBuffers.PPHitBuffer, nullptr, SceneBuffers.PPHitBufferView.TypedInitPtr());
	ThrowIfFailed(result, "CreateRenderTargetView(PPHitBuffer) failed");
	SetDebugName(SceneBuffers.PPHitBufferView, "SceneBuffers.PPHitBufferView");

	result = Device->CreateDepthStencilView(SceneBuffers.DepthBuffer, nullptr, SceneBuffers.DepthBufferView.TypedInitPtr());
	ThrowIfFailed(result, "CreateDepthStencilView(DepthBuffer) failed");
	SetDebugName(SceneBuffers.DepthBufferView, "SceneBuffers.DepthBufferView");

	for (int i = 0; i < 2; i++)
	{
		result = Device->CreateRenderTargetView(SceneBuffers.PPImage[i], nullptr, SceneBuffers.PPImageView[i].TypedInitPtr());
		ThrowIfFailed(result, "CreateRenderTargetView(PPImage) failed");
		SetDebugName(SceneBuffers.PPImageView[i], "SceneBuffers.PPImageView");

		result = Device->CreateShaderResourceView(SceneBuffers.PPImage[i], nullptr, SceneBuffers.PPImageShaderView[i].TypedInitPtr());
		ThrowIfFailed(result, "CreateShaderResourceView(PPImage) failed");
		SetDebugName(SceneBuffers.PPImageShaderView[i], "SceneBuffers.PPImageShaderView");
	}

	int bloomWidth = width;
	int bloomHeight = height;
	for (PPBlurLevel& level : SceneBuffers.BlurLevels)
	{
		bloomWidth = (bloomWidth + 1) / 2;
		bloomHeight = (bloomHeight + 1) / 2;

		texDesc = {};
		texDesc.Usage = D3D11_USAGE_DEFAULT;
		texDesc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
		texDesc.Width = bloomWidth;
		texDesc.Height = bloomHeight;
		texDesc.MipLevels = 1;
		texDesc.ArraySize = 1;
		texDesc.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
		texDesc.SampleDesc.Count = 1;
		texDesc.SampleDesc.Quality = 0;

		result = Device->CreateTexture2D(&texDesc, nullptr, level.VTexture.TypedInitPtr());
		ThrowIfFailed(result, "CreateTexture2D(SceneBuffers.BlurLevels.VTexture) failed");
		SetDebugName(level.VTexture, "SceneBuffers.BlurLevels.VTexture");

		result = Device->CreateTexture2D(&texDesc, nullptr, level.HTexture.TypedInitPtr());
		ThrowIfFailed(result, "CreateTexture2D(SceneBuffers.BlurLevels.HTexture) failed");
		SetDebugName(level.HTexture, "SceneBuffers.BlurLevels.HTexture");

		result = Device->CreateRenderTargetView(level.VTexture, nullptr, level.VTextureRTV.TypedInitPtr());
		ThrowIfFailed(result, "CreateRenderTargetView(SceneBuffers.BlurLevels.VTextureRTV) failed");
		SetDebugName(level.VTextureRTV, "SceneBuffers.BlurLevels.VTextureRTV");

		result = Device->CreateRenderTargetView(level.HTexture, nullptr, level.HTextureRTV.TypedInitPtr());
		ThrowIfFailed(result, "CreateRenderTargetView(SceneBuffers.BlurLevels.HTextureRTV) failed");
		SetDebugName(level.HTextureRTV, "SceneBuffers.BlurLevels.HTextureRTV");

		result = Device->CreateShaderResourceView(level.VTexture, nullptr, level.VTextureSRV.TypedInitPtr());
		ThrowIfFailed(result, "CreateRenderTargetView(SceneBuffers.BlurLevels.VTextureSRV) failed");
		SetDebugName(level.VTextureSRV, "SceneBuffers.BlurLevels.VTextureSRV");

		result = Device->CreateShaderResourceView(level.HTexture, nullptr, level.HTextureSRV.TypedInitPtr());
		ThrowIfFailed(result, "CreateRenderTargetView(SceneBuffers.BlurLevels.HTextureSRV) failed");
		SetDebugName(level.HTextureSRV, "SceneBuffers.BlurLevels.HTextureSRV");

		level.Width = bloomWidth;
		level.Height = bloomHeight;
	}
#ifdef WOT
	WoTAOResize(width, height, multisample);	// M4.3
#endif
}

void UD3D11RenderDevice::CreateScenePass()
{
	std::vector<D3D11_INPUT_ELEMENT_DESC> elements =
	{
		{ "AttrFlags", 0, DXGI_FORMAT_R32_UINT, 0, offsetof(SceneVertex, Flags), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrPos", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, offsetof(SceneVertex, Position), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrTexCoordOne", 0, DXGI_FORMAT_R32G32_FLOAT, 0, offsetof(SceneVertex, TexCoord), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrTexCoordTwo", 0, DXGI_FORMAT_R32G32_FLOAT, 0, offsetof(SceneVertex, TexCoord2), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrTexCoordThree", 0, DXGI_FORMAT_R32G32_FLOAT, 0, offsetof(SceneVertex, TexCoord3), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrTexCoordFour", 0, DXGI_FORMAT_R32G32_FLOAT, 0, offsetof(SceneVertex, TexCoord4), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrColor", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, offsetof(SceneVertex, Color), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrTangentU", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, offsetof(SceneVertex, TangentU), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrTangentV", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, offsetof(SceneVertex, TangentV), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrNormal", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, offsetof(SceneVertex, Normal), D3D11_INPUT_PER_VERTEX_DATA, 0 },
		{ "AttrLightDir", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, offsetof(SceneVertex, LightDir), D3D11_INPUT_PER_VERTEX_DATA, 0 }
	};

	CreateVertexShader(ScenePass.VertexShader, "ScenePass.VertexShader", ScenePass.InputLayout, "ScenePass.InputLayout", elements, "shaders/Scene.vert");
	CreatePixelShader(ScenePass.PixelShader, "ScenePass.PixelShader", "shaders/Scene.frag");
	CreatePixelShader(ScenePass.PixelShaderAlphaTest, "ScenePass.PixelShaderAlphaTest", "shaders/Scene.frag", { "ALPHATEST" });
#ifdef WOT
	CreatePixelShader(ScenePass.PixelShaderAdd, "ScenePass.PixelShaderAdd", "shaders/Scene.frag", { "BLEND_ADD" });
	CreatePixelShader(ScenePass.PixelShaderAddAlphaTest, "ScenePass.PixelShaderAddAlphaTest", "shaders/Scene.frag", { "ALPHATEST", "BLEND_ADD" });
	CreatePixelShader(ScenePass.PixelShaderMod, "ScenePass.PixelShaderMod", "shaders/Scene.frag", { "BLEND_MOD" });
	CreatePixelShader(ScenePass.PixelShaderModAlphaTest, "ScenePass.PixelShaderModAlphaTest", "shaders/Scene.frag", { "ALPHATEST", "BLEND_MOD" });
#ifdef WOT
	// M4.7: soft particles under MSAA read the multisampled scene depth
	CreatePixelShader(ScenePass.PixelShaderAddMS, "ScenePass.PixelShaderAddMS", "shaders/Scene.frag", { "BLEND_ADD", "SCENE_DEPTH_MS" });
	CreatePixelShader(ScenePass.PixelShaderAddAlphaTestMS, "ScenePass.PixelShaderAddAlphaTestMS", "shaders/Scene.frag", { "ALPHATEST", "BLEND_ADD", "SCENE_DEPTH_MS" });
	CreatePixelShader(ScenePass.PixelShaderModMS, "ScenePass.PixelShaderModMS", "shaders/Scene.frag", { "BLEND_MOD", "SCENE_DEPTH_MS" });
	CreatePixelShader(ScenePass.PixelShaderModAlphaTestMS, "ScenePass.PixelShaderModAlphaTestMS", "shaders/Scene.frag", { "ALPHATEST", "BLEND_MOD", "SCENE_DEPTH_MS" });
#endif
#endif

	CreateSceneSamplers();

	for (int i = 0; i < 2; i++)
	{
		D3D11_RASTERIZER_DESC rasterizerDesc = {};
		rasterizerDesc.FillMode = D3D11_FILL_SOLID;
		rasterizerDesc.CullMode = D3D11_CULL_NONE;
		rasterizerDesc.FrontCounterClockwise = FALSE;
		rasterizerDesc.DepthClipEnable = FALSE; // Avoid clipping the weapon. The UE1 engine clips the geometry anyway.
		rasterizerDesc.MultisampleEnable = i == 1 ? TRUE : FALSE;
		HRESULT result = Device->CreateRasterizerState(&rasterizerDesc, ScenePass.RasterizerState[i].TypedInitPtr());
		ThrowIfFailed(result, "CreateRasterizerState(ScenePass.Pipelines.RasterizerState) failed");
		SetDebugName(ScenePass.RasterizerState[i], "ScenePass.RasterizerState");
	}

	for (int i = 0; i < 32; i++)
	{
		D3D11_BLEND_DESC blendDesc = {};
		blendDesc.IndependentBlendEnable = TRUE;
		blendDesc.RenderTarget[0].BlendEnable = TRUE;
		switch (i & 3)
		{
		case 0: // PF_Translucent
			blendDesc.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
			blendDesc.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
			blendDesc.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_COLOR;
			blendDesc.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
			break;
		case 1: // PF_Modulated
			blendDesc.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].SrcBlend = D3D11_BLEND_DEST_COLOR;
			blendDesc.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_DEST_ALPHA;
			blendDesc.RenderTarget[0].DestBlend = D3D11_BLEND_SRC_COLOR;
			blendDesc.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_SRC_ALPHA;
			break;
		case 2: // PF_Highlighted
			blendDesc.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
			blendDesc.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
			blendDesc.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
			blendDesc.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
			break;
		case 3: // Hmm, is it faster to keep the blend mode enabled or to toggle it?
			blendDesc.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
			blendDesc.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
			blendDesc.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
			blendDesc.RenderTarget[0].DestBlend = D3D11_BLEND_ZERO;
			blendDesc.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ZERO;
			break;
		}
		if (i & 4) // PF_Invisible
			blendDesc.RenderTarget[0].RenderTargetWriteMask = 0;
		else
			blendDesc.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
		blendDesc.RenderTarget[1].BlendEnable = FALSE;
		blendDesc.RenderTarget[1].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
#ifdef WOT
		// M4.3: the ambient-occlusion target (baked lighting + depth): opaque, visible pipelines only, so
		// translucent and modulated effects never occlude and keep what lies behind them
		blendDesc.RenderTarget[2].BlendEnable = FALSE;
		blendDesc.RenderTarget[2].RenderTargetWriteMask = ((i & 3) == 3 && !(i & 4)) ? D3D11_COLOR_WRITE_ENABLE_ALL : 0;
#endif
		HRESULT result = Device->CreateBlendState(&blendDesc, ScenePass.Pipelines[i].BlendState.TypedInitPtr());
		ThrowIfFailed(result, "CreateBlendState(ScenePass.Pipelines.BlendState) failed");
		SetDebugName(ScenePass.Pipelines[i].BlendState, "ScenePass.Pipelines.BlendState");

		D3D11_DEPTH_STENCIL_DESC depthStencilDesc = {};
		depthStencilDesc.DepthEnable = TRUE;
		depthStencilDesc.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
		if (i & 8) // PF_Occlude
			depthStencilDesc.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
		else
			depthStencilDesc.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ZERO;
		result = Device->CreateDepthStencilState(&depthStencilDesc, ScenePass.Pipelines[i].DepthStencilState.TypedInitPtr());
		ThrowIfFailed(result, "CreateDepthStencilState(ScenePass.Pipelines.DepthStencilState) failed");
		SetDebugName(ScenePass.Pipelines[i].DepthStencilState, "ScenePass.Pipelines.DepthStencilState");

		if (i & 16) // PF_Masked
			ScenePass.Pipelines[i].PixelShader = ScenePass.PixelShaderAlphaTest;
		else
			ScenePass.Pipelines[i].PixelShader = ScenePass.PixelShader;
#ifdef WOT
		// M4.1: the fog needs the blend mode (additive fades, modulated goes neutral)
		if ((i & 3) == 0 || (i & 3) == 2)
		{
			ScenePass.Pipelines[i].PixelShader = (i & 16) ? ScenePass.PixelShaderAddAlphaTest : ScenePass.PixelShaderAdd;
			ScenePass.Pipelines[i].PixelShaderMS = (i & 16) ? ScenePass.PixelShaderAddAlphaTestMS : ScenePass.PixelShaderAddMS;
		}
		else if ((i & 3) == 1)
		{
			ScenePass.Pipelines[i].PixelShader = (i & 16) ? ScenePass.PixelShaderModAlphaTest : ScenePass.PixelShaderMod;
			ScenePass.Pipelines[i].PixelShaderMS = (i & 16) ? ScenePass.PixelShaderModAlphaTestMS : ScenePass.PixelShaderModMS;
		}
#endif

		ScenePass.Pipelines[i].PrimitiveTopology = D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST;
		ScenePass.Pipelines[i].Blended = (i & 3) != 3;
	}

	// Line pipeline
	for (int i = 0; i < 2; i++)
	{
		D3D11_BLEND_DESC blendDesc = {};
		blendDesc.IndependentBlendEnable = TRUE;
		blendDesc.RenderTarget[0].BlendEnable = TRUE;
		blendDesc.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
		blendDesc.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
		blendDesc.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
		blendDesc.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
		blendDesc.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
		blendDesc.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
		blendDesc.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
		blendDesc.RenderTarget[1].BlendEnable = FALSE;
		blendDesc.RenderTarget[1].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
		HRESULT result = Device->CreateBlendState(&blendDesc, ScenePass.LinePipeline[i].BlendState.TypedInitPtr());
		ThrowIfFailed(result, "CreateBlendState(ScenePass.LinePipeline.BlendState) failed");
		SetDebugName(ScenePass.LinePipeline[i].BlendState, "ScenePass.LinePipeline.BlendState");

		D3D11_DEPTH_STENCIL_DESC depthStencilDesc = {};
		depthStencilDesc.DepthEnable = TRUE;
		depthStencilDesc.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
		depthStencilDesc.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
		result = Device->CreateDepthStencilState(&depthStencilDesc, ScenePass.LinePipeline[i].DepthStencilState.TypedInitPtr());
		ThrowIfFailed(result, "CreateDepthStencilState(ScenePass.LinePipeline.DepthStencilState) failed");
		SetDebugName(ScenePass.LinePipeline[i].DepthStencilState, "ScenePass.LinePipeline.DepthStencilState");

		ScenePass.LinePipeline[i].PixelShader = ScenePass.PixelShader;
		ScenePass.LinePipeline[i].PrimitiveTopology = D3D11_PRIMITIVE_TOPOLOGY_LINELIST;

		if (i == 0)
		{
			ScenePass.LinePipeline[i].MinDepth = 0.0f;
			ScenePass.LinePipeline[i].MaxDepth = 0.1f;
		}
	}

	// Point pipeline
	for (int i = 0; i < 2; i++)
	{
		D3D11_BLEND_DESC blendDesc = {};
		blendDesc.IndependentBlendEnable = TRUE;
		blendDesc.RenderTarget[0].BlendEnable = TRUE;
		blendDesc.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
		blendDesc.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
		blendDesc.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
		blendDesc.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
		blendDesc.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
		blendDesc.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
		blendDesc.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
		blendDesc.RenderTarget[1].BlendEnable = FALSE;
		blendDesc.RenderTarget[1].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
		HRESULT result = Device->CreateBlendState(&blendDesc, ScenePass.PointPipeline[i].BlendState.TypedInitPtr());
		ThrowIfFailed(result, "CreateBlendState(ScenePass.LinePipeline.BlendState) failed");
		SetDebugName(ScenePass.PointPipeline[i].BlendState, "ScenePass.PointPipeline.BlendState");

		D3D11_DEPTH_STENCIL_DESC depthStencilDesc = {};
		depthStencilDesc.DepthEnable = TRUE;
		depthStencilDesc.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
		depthStencilDesc.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
		result = Device->CreateDepthStencilState(&depthStencilDesc, ScenePass.PointPipeline[i].DepthStencilState.TypedInitPtr());
		ThrowIfFailed(result, "CreateDepthStencilState(ScenePass.PointPipeline.DepthStencilState) failed");
		SetDebugName(ScenePass.PointPipeline[i].DepthStencilState, "ScenePass.PointPipeline.DepthStencilState");

		ScenePass.PointPipeline[i].PixelShader = ScenePass.PixelShader;
		ScenePass.PointPipeline[i].PrimitiveTopology = D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST;

		if (i == 0)
		{
			ScenePass.PointPipeline[i].MinDepth = 0.0f;
			ScenePass.PointPipeline[i].MaxDepth = 0.1f;
		}
	}

	D3D11_BUFFER_DESC bufDesc = {};
	bufDesc.Usage = D3D11_USAGE_DYNAMIC;
	bufDesc.ByteWidth = SceneVertexBufferSize * sizeof(SceneVertex);
	bufDesc.BindFlags = D3D11_BIND_VERTEX_BUFFER;
	bufDesc.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
	HRESULT result = Device->CreateBuffer(&bufDesc, nullptr, ScenePass.VertexBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateBuffer(ScenePass.VertexBuffer) failed");
	SetDebugName(ScenePass.VertexBuffer, "ScenePass.VertexBuffer");

	bufDesc = {};
	bufDesc.Usage = D3D11_USAGE_DYNAMIC;
	bufDesc.ByteWidth = SceneIndexBufferSize * sizeof(uint32_t);
	bufDesc.BindFlags = D3D11_BIND_INDEX_BUFFER;
	bufDesc.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
	result = Device->CreateBuffer(&bufDesc, nullptr, ScenePass.IndexBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateBuffer(ScenePass.IndexBuffer) failed");
	SetDebugName(ScenePass.IndexBuffer, "ScenePass.IndexBuffer");

	bufDesc = {};
	bufDesc.Usage = D3D11_USAGE_DEFAULT;
	bufDesc.ByteWidth = sizeof(ScenePushConstants);
	bufDesc.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
	result = Device->CreateBuffer(&bufDesc, nullptr, ScenePass.ConstantBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateBuffer(ScenePass.ConstantBuffer) failed");
	SetDebugName(ScenePass.ConstantBuffer, "ScenePass.ConstantBuffer");
#ifdef WOT
	static_assert(sizeof(WoTMaterialConstants) % 16 == 0, "constant buffer size");
	static_assert(sizeof(SceneVertex) == 128, "vertex layout");
	bufDesc = {};
	bufDesc.Usage = D3D11_USAGE_DEFAULT;
	bufDesc.ByteWidth = sizeof(WoTMaterialConstants);
	bufDesc.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
	result = Device->CreateBuffer(&bufDesc, nullptr, ScenePass.MaterialBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateBuffer(ScenePass.MaterialBuffer) failed");
	SetDebugName(ScenePass.MaterialBuffer, "ScenePass.MaterialBuffer");
#endif
}

void UD3D11RenderDevice::CreateSceneSamplers()
{
	for (int i = 0; i < 16; i++)
	{
		int dummyMipmapCount = (i >> 2) & 3;
		D3D11_FILTER filter = (i & 1) ? D3D11_FILTER_MIN_MAG_MIP_POINT : D3D11_FILTER_ANISOTROPIC;
		D3D11_TEXTURE_ADDRESS_MODE addressmode = (i & 2) ? D3D11_TEXTURE_ADDRESS_MIRROR_ONCE : D3D11_TEXTURE_ADDRESS_WRAP;
		D3D11_SAMPLER_DESC samplerDesc = {};
		samplerDesc.MinLOD = dummyMipmapCount;
		samplerDesc.MaxLOD = D3D11_FLOAT32_MAX;
		samplerDesc.ComparisonFunc = D3D11_COMPARISON_NEVER;
		samplerDesc.BorderColor[0] = 1.0f;
		samplerDesc.BorderColor[1] = 1.0f;
		samplerDesc.BorderColor[2] = 1.0f;
		samplerDesc.BorderColor[3] = 1.0f;
		samplerDesc.MaxAnisotropy = 8.0f;
		samplerDesc.MipLODBias = (float)dummyMipmapCount + LODBias;
		samplerDesc.Filter = filter;
		samplerDesc.AddressU = addressmode;
		samplerDesc.AddressV = addressmode;
		samplerDesc.AddressW = addressmode;
		HRESULT result = Device->CreateSamplerState(&samplerDesc, ScenePass.Samplers[i].TypedInitPtr());
		ThrowIfFailed(result, "CreateSamplerState(ScenePass.Samplers) failed");
		SetDebugName(ScenePass.Samplers[i], "ScenePass.Samplers");
	}

	ScenePass.LODBias = LODBias;
}

void UD3D11RenderDevice::ReleaseSceneSamplers()
{
	for (auto& sampler : ScenePass.Samplers)
	{
		sampler.reset();
	}
	ScenePass.LODBias = 0.0f;
}

void UD3D11RenderDevice::UpdateLODBias()
{
	if (ScenePass.LODBias != LODBias)
	{
		ReleaseSceneSamplers();
		CreateSceneSamplers();
	}
}

void UD3D11RenderDevice::ReleaseScenePass()
{
	ScenePass.VertexShader.reset();
	ScenePass.InputLayout.reset();
	ScenePass.VertexBuffer.reset();
	ScenePass.IndexBuffer.reset();
	ScenePass.ConstantBuffer.reset();
#ifdef WOT
	ScenePass.MaterialBuffer.reset();
#endif
	ScenePass.RasterizerState[0].reset();
	ScenePass.RasterizerState[1].reset();
	ScenePass.PixelShader.reset();
	ScenePass.PixelShaderAlphaTest.reset();
#ifdef WOT
	ScenePass.PixelShaderAdd.reset();
	ScenePass.PixelShaderAddAlphaTest.reset();
	ScenePass.PixelShaderMod.reset();
	ScenePass.PixelShaderModAlphaTest.reset();
#endif
	ReleaseSceneSamplers();
	for (auto& pipeline : ScenePass.Pipelines)
	{
		pipeline.BlendState.reset();
		pipeline.DepthStencilState.reset();
	}
	for (int i = 0; i < 2; i++)
	{
		ScenePass.LinePipeline[i].BlendState.reset();
		ScenePass.LinePipeline[i].DepthStencilState.reset();
		ScenePass.PointPipeline[i].BlendState.reset();
		ScenePass.PointPipeline[i].DepthStencilState.reset();
	}
}

void UD3D11RenderDevice::ReleaseBloomPass()
{
	BloomPass.Extract.reset();
	BloomPass.Combine.reset();
	BloomPass.BlurVertical.reset();
	BloomPass.BlurHorizontal.reset();
	BloomPass.ConstantBuffer.reset();
	BloomPass.AdditiveBlendState.reset();
}

void UD3D11RenderDevice::ReleasePresentPass()
{
	PresentPass.PPStepLayout.reset();
	PresentPass.PPStep.reset();
	PresentPass.PPStepVertexBuffer.reset();
	PresentPass.HitResolve.reset();
	for (auto& shader : PresentPass.Present) shader.reset();
	PresentPass.PresentConstantBuffer.reset();
	PresentPass.DitherTextureView.reset();
	PresentPass.DitherTexture.reset();
	PresentPass.BlendState.reset();
	PresentPass.DepthStencilState.reset();
	PresentPass.RasterizerState.reset();
}

void UD3D11RenderDevice::ReleaseSceneBuffers()
{
	SceneBuffers.ColorBufferView.reset();
	SceneBuffers.HitBufferView.reset();
	SceneBuffers.HitBufferShaderView.reset();
	SceneBuffers.PPHitBufferView.reset();
	SceneBuffers.DepthBufferView.reset();
	for (int i = 0; i < 2; i++)
	{
		SceneBuffers.PPImageShaderView[i].reset();
		SceneBuffers.PPImageView[i].reset();
		SceneBuffers.PPImage[i].reset();
	}
	SceneBuffers.ColorBuffer.reset();
	SceneBuffers.StagingHitBuffer.reset();
	SceneBuffers.PPHitBuffer.reset();
	SceneBuffers.HitBuffer.reset();
	SceneBuffers.DepthBuffer.reset();
	for (PPBlurLevel& level : SceneBuffers.BlurLevels)
	{
		level.VTexture.reset();
		level.VTextureRTV.reset();
		level.VTextureSRV.reset();
		level.HTexture.reset();
		level.HTextureRTV.reset();
		level.HTextureSRV.reset();
	}
}

UD3D11RenderDevice::ScenePipelineState* UD3D11RenderDevice::GetPipeline(DWORD PolyFlags)
{
	int index;
	if (PolyFlags & PF_Translucent)
	{
		index = 0;
	}
	else if (PolyFlags & PF_Modulated)
	{
		index = 1;
	}
	else if (PolyFlags & PF_Highlighted)
	{
		index = 2;
	}
	else
	{
		index = 3;
	}

	if (PolyFlags & PF_Invisible)
	{
		index |= 4;
	}
	if (PolyFlags & PF_Occlude)
	{
		index |= 8;
	}
	if (PolyFlags & PF_Masked)
	{
		index |= 16;
	}

	return &ScenePass.Pipelines[index];
}

void UD3D11RenderDevice::RunBloomPass()
{
	ID3D11RenderTargetView* rtvs[1] = {};
	ID3D11ShaderResourceView* srvs[1] = {};

	float blurAmount = 0.6f + BloomAmount * (1.9f / 255.0f);
	BloomPushConstants pushconstants;
	ComputeBlurSamples(7, blurAmount, pushconstants.SampleWeights);

	ID3D11Buffer* vertexBuffers[1] = { PresentPass.PPStepVertexBuffer.get() };
	ID3D11Buffer* cbs[1] = { BloomPass.ConstantBuffer.get() };
	UINT stride = sizeof(vec2);
	UINT offset = 0;
	Context->IASetVertexBuffers(0, 1, vertexBuffers, &stride, &offset);
	Context->IASetInputLayout(PresentPass.PPStepLayout);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	Context->VSSetShader(PresentPass.PPStep, nullptr, 0);
	Context->RSSetState(PresentPass.RasterizerState);
	Context->PSSetConstantBuffers(0, 1, cbs);
	Context->OMSetDepthStencilState(PresentPass.DepthStencilState, 0);
	Context->OMSetBlendState(PresentPass.BlendState, nullptr, 0xffffffff);
	Context->UpdateSubresource(BloomPass.ConstantBuffer, 0, nullptr, &pushconstants, 0, 0);

	D3D11_VIEWPORT viewport = {};
	viewport.MaxDepth = 1.0f;

	// Extract overbright pixels that we want to bloom:
	viewport.Width = SceneBuffers.BlurLevels[0].Width;
	viewport.Height = SceneBuffers.BlurLevels[0].Height;
	rtvs[0] = SceneBuffers.BlurLevels[0].VTextureRTV.get();
	srvs[0] = SceneBuffers.PPImageShaderView[0].get();
	Context->OMSetRenderTargets(1, rtvs, nullptr);
	Context->RSSetViewports(1, &viewport);
	Context->PSSetShader(BloomPass.Extract, nullptr, 0);
	Context->PSSetShaderResources(0, 1, srvs);
	Context->Draw(6, 0);

	// Blur and downscale:
	for (int i = 0; i < SceneBuffers.NumBloomLevels - 1; i++)
	{
		auto& blevel = SceneBuffers.BlurLevels[i];
		auto& next = SceneBuffers.BlurLevels[i + 1];

		viewport.Width = blevel.Width;
		viewport.Height = blevel.Height;
		Context->RSSetViewports(1, &viewport);
		BlurStep(blevel.VTextureSRV, blevel.HTextureRTV, false);
		BlurStep(blevel.HTextureSRV, blevel.VTextureRTV, true);

		// Linear downscale:
		viewport.Width = next.Width;
		viewport.Height = next.Height;
		rtvs[0] = next.VTextureRTV.get();
		srvs[0] = blevel.VTextureSRV.get();
		Context->OMSetRenderTargets(1, rtvs, nullptr);
		Context->RSSetViewports(1, &viewport);
		Context->PSSetShader(BloomPass.Combine, nullptr, 0);
		Context->PSSetShaderResources(0, 1, srvs);
		Context->Draw(6, 0);
	}

	// Blur and upscale:
	for (int i = SceneBuffers.NumBloomLevels - 1; i > 0; i--)
	{
		auto& blevel = SceneBuffers.BlurLevels[i];
		auto& next = SceneBuffers.BlurLevels[i - 1];

		viewport.Width = blevel.Width;
		viewport.Height = blevel.Height;
		Context->RSSetViewports(1, &viewport);
		BlurStep(blevel.VTextureSRV, blevel.HTextureRTV, false);
		BlurStep(blevel.HTextureSRV, blevel.VTextureRTV, true);

		// Linear upscale:
		viewport.Width = next.Width;
		viewport.Height = next.Height;
		rtvs[0] = next.VTextureRTV.get();
		srvs[0] = blevel.VTextureSRV.get();
		Context->OMSetRenderTargets(1, rtvs, nullptr);
		Context->RSSetViewports(1, &viewport);
		Context->PSSetShader(BloomPass.Combine, nullptr, 0);
		Context->PSSetShaderResources(0, 1, srvs);
		Context->Draw(6, 0);
	}

	viewport.Width = SceneBuffers.BlurLevels[0].Width;
	viewport.Height = SceneBuffers.BlurLevels[0].Height;
	Context->RSSetViewports(1, &viewport);
	BlurStep(SceneBuffers.BlurLevels[0].VTextureSRV, SceneBuffers.BlurLevels[0].HTextureRTV, false);
	BlurStep(SceneBuffers.BlurLevels[0].HTextureSRV, SceneBuffers.BlurLevels[0].VTextureRTV, true);

	// Add bloom back to scene post process texture:
	viewport.Width = SceneBuffers.Width;
	viewport.Height = SceneBuffers.Height;
	rtvs[0] = SceneBuffers.PPImageView[0].get();
	srvs[0] = SceneBuffers.BlurLevels[0].VTextureSRV.get();
	Context->OMSetRenderTargets(1, rtvs, nullptr);
	Context->OMSetBlendState(BloomPass.AdditiveBlendState, nullptr, 0xffffffff);
	Context->RSSetViewports(1, &viewport);
	Context->PSSetShader(BloomPass.Combine, nullptr, 0);
	Context->PSSetShaderResources(0, 1, srvs);
	Context->Draw(6, 0);
}

void UD3D11RenderDevice::BlurStep(ID3D11ShaderResourceView* input, ID3D11RenderTargetView* output, bool vertical)
{
	Context->OMSetRenderTargets(1, &output, nullptr);
	Context->PSSetShader(vertical ? BloomPass.BlurVertical : BloomPass.BlurHorizontal, nullptr, 0);
	Context->PSSetShaderResources(0, 1, &input);
	Context->Draw(6, 0);
}

float UD3D11RenderDevice::ComputeBlurGaussian(float n, float theta) // theta = Blur Amount
{
	return (float)((1.0f / std::sqrtf(2 * 3.14159265359f * theta)) * std::expf(-(n * n) / (2.0f * theta * theta)));
}

void UD3D11RenderDevice::ComputeBlurSamples(int sampleCount, float blurAmount, float* sampleWeights)
{
	sampleWeights[0] = ComputeBlurGaussian(0, blurAmount);

	float totalWeights = sampleWeights[0];

	for (int i = 0; i < sampleCount / 2; i++)
	{
		float weight = ComputeBlurGaussian(i + 1.0f, blurAmount);

		sampleWeights[i * 2 + 1] = weight;
		sampleWeights[i * 2 + 2] = weight;

		totalWeights += weight * 2;
	}

	for (int i = 0; i < sampleCount; i++)
	{
		sampleWeights[i] /= totalWeights;
	}
}

void UD3D11RenderDevice::CreateBloomPass()
{
	CreatePixelShader(BloomPass.Extract, "BloomPass.Extract", "shaders/BloomExtract.frag");
	CreatePixelShader(BloomPass.Combine, "BloomPass.Combine", "shaders/BloomCombine.frag");
	CreatePixelShader(BloomPass.BlurVertical, "BloomPass.BlurVertical", "shaders/Blur.frag", { "BLUR_VERTICAL" });
	CreatePixelShader(BloomPass.BlurHorizontal, "BloomPass.BlurHorizontal", "shaders/Blur.frag", { "BLUR_HORIZONTAL" });

	D3D11_BUFFER_DESC bufDesc = {};
	bufDesc.Usage = D3D11_USAGE_DEFAULT;
	bufDesc.ByteWidth = sizeof(BloomPushConstants);
	bufDesc.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
	HRESULT result = Device->CreateBuffer(&bufDesc, nullptr, BloomPass.ConstantBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateBuffer(BloomPass.ConstantBuffer) failed");
	SetDebugName(BloomPass.ConstantBuffer, "BloomPass.ConstantBuffer");

	D3D11_BLEND_DESC blendDesc = {};
	blendDesc.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
	blendDesc.RenderTarget[0].BlendEnable = TRUE;
	blendDesc.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
	blendDesc.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
	blendDesc.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
	blendDesc.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
	blendDesc.RenderTarget[0].DestBlend = D3D11_BLEND_ONE;
	blendDesc.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ONE;
	result = Device->CreateBlendState(&blendDesc, BloomPass.AdditiveBlendState.TypedInitPtr());
	ThrowIfFailed(result, "CreateBlendState(BloomPass.AdditiveBlendState) failed");
	SetDebugName(BloomPass.AdditiveBlendState, "BloomPass.AdditiveBlendState");
}

void UD3D11RenderDevice::CreatePresentPass()
{
	std::vector<vec2> positions =
	{
		vec2(-1.0, -1.0),
		vec2( 1.0, -1.0),
		vec2(-1.0,  1.0),
		vec2(-1.0,  1.0),
		vec2( 1.0, -1.0),
		vec2( 1.0,  1.0)
	};

	D3D11_BUFFER_DESC bufDesc = {};
	bufDesc.Usage = D3D11_USAGE_IMMUTABLE;
	bufDesc.ByteWidth = positions.size() * sizeof(vec2);
	bufDesc.BindFlags = D3D11_BIND_VERTEX_BUFFER;

	D3D11_SUBRESOURCE_DATA initData = {};
	initData.pSysMem = positions.data();

	HRESULT result = Device->CreateBuffer(&bufDesc, &initData, PresentPass.PPStepVertexBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateBuffer(PresentPass.PPStepVertexBuffer) failed");
	SetDebugName(PresentPass.PPStepVertexBuffer, "PresentPass.PPStepVertexBuffer");

	bufDesc = {};
	bufDesc.Usage = D3D11_USAGE_DEFAULT;
	bufDesc.ByteWidth = sizeof(PresentPushConstants);
	bufDesc.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
	result = Device->CreateBuffer(&bufDesc, nullptr, PresentPass.PresentConstantBuffer.TypedInitPtr());
	ThrowIfFailed(result, "CreateBuffer(PresentPass.PresentConstantBuffer) failed");
	SetDebugName(PresentPass.PresentConstantBuffer, "PresentPass.PresentConstantBuffer");

	std::vector<D3D11_INPUT_ELEMENT_DESC> elements =
	{
		{ "AttrPos", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 }
	};

	CreateVertexShader(PresentPass.PPStep, "PresentPass.PPStep", PresentPass.PPStepLayout, "PresentPass.PPStepLayout", elements, "shaders/PPStep.vert");

	static const char* transferFunctions[2] = { nullptr, "HDR_MODE" };
	static const char* gammaModes[2] = { "GAMMA_MODE_D3D9", "GAMMA_MODE_XOPENGL" };
	static const char* colorModes[4] = { nullptr, "COLOR_CORRECT_MODE0", "COLOR_CORRECT_MODE1", "COLOR_CORRECT_MODE2" };
	for (int i = 0; i < 16; i++)
	{
		std::vector<std::string> defines;
		if (transferFunctions[i & 1]) defines.push_back(transferFunctions[i & 1]);
		if (gammaModes[(i >> 1) & 1]) defines.push_back(gammaModes[(i >> 1) & 1]);
		if (colorModes[(i >> 2) & 3]) defines.push_back(colorModes[(i >> 2) & 3]);

		CreatePixelShader(PresentPass.Present[i], "PresentPass.Present", "shaders/Present.frag", defines);
	}

	CreatePixelShader(PresentPass.HitResolve, "PresentPass.HitResolve", "shaders/HitResolve.frag");

	static const float ditherdata[64] =
	{
		.0078125, .2578125, .1328125, .3828125, .0234375, .2734375, .1484375, .3984375,
		.7578125, .5078125, .8828125, .6328125, .7734375, .5234375, .8984375, .6484375,
		.0703125, .3203125, .1953125, .4453125, .0859375, .3359375, .2109375, .4609375,
		.8203125, .5703125, .9453125, .6953125, .8359375, .5859375, .9609375, .7109375,
		.0390625, .2890625, .1640625, .4140625, .0546875, .3046875, .1796875, .4296875,
		.7890625, .5390625, .9140625, .6640625, .8046875, .5546875, .9296875, .6796875,
		.1015625, .3515625, .2265625, .4765625, .1171875, .3671875, .2421875, .4921875,
		.8515625, .6015625, .9765625, .7265625, .8671875, .6171875, .9921875, .7421875
	};

	initData = {};
	initData.pSysMem = ditherdata;
	initData.SysMemPitch = sizeof(float) * 8;

	D3D11_TEXTURE2D_DESC texDesc = {};
	texDesc.Usage = D3D11_USAGE_IMMUTABLE;
	texDesc.BindFlags = D3D11_BIND_SHADER_RESOURCE;
	texDesc.Format = DXGI_FORMAT_R32_FLOAT;
	texDesc.Width = 8;
	texDesc.Height = 8;
	texDesc.MipLevels = 1;
	texDesc.ArraySize = 1;
	texDesc.SampleDesc.Count = 1;
	result = Device->CreateTexture2D(&texDesc, &initData, PresentPass.DitherTexture.TypedInitPtr());
	ThrowIfFailed(result, "CreateTexture2D(DitherTexture) failed");
	SetDebugName(PresentPass.DitherTexture, "PresentPass.DitherTexture");

	result = Device->CreateShaderResourceView(PresentPass.DitherTexture, nullptr, PresentPass.DitherTextureView.TypedInitPtr());
	ThrowIfFailed(result, "CreateShaderResourceView(DitherTexture) failed");
	SetDebugName(PresentPass.DitherTextureView, "PresentPass.DitherTextureView");

	D3D11_BLEND_DESC blendDesc = {};
	blendDesc.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
	result = Device->CreateBlendState(&blendDesc, PresentPass.BlendState.TypedInitPtr());
	ThrowIfFailed(result, "CreateBlendState(PresentPass.BlendState) failed");
	SetDebugName(PresentPass.BlendState, "PresentPass.BlendState");

	D3D11_DEPTH_STENCIL_DESC depthStencilDesc = {};
	depthStencilDesc.DepthFunc = D3D11_COMPARISON_ALWAYS;
	result = Device->CreateDepthStencilState(&depthStencilDesc, PresentPass.DepthStencilState.TypedInitPtr());
	ThrowIfFailed(result, "CreateDepthStencilState(PresentPass.DepthStencilState) failed");
	SetDebugName(PresentPass.DepthStencilState, "PresentPass.DepthStencilState");

	D3D11_RASTERIZER_DESC rasterizerDesc = {};
	rasterizerDesc.FillMode = D3D11_FILL_SOLID;
	rasterizerDesc.CullMode = D3D11_CULL_NONE;
	result = Device->CreateRasterizerState(&rasterizerDesc, PresentPass.RasterizerState.TypedInitPtr());
	ThrowIfFailed(result, "CreateRasterizerState(PresentPass.RasterizerState) failed");
	SetDebugName(PresentPass.RasterizerState, "PresentPass.RasterizerState");
}

#if defined(UNREALGOLD)

void UD3D11RenderDevice::Flush()
{
	guard(UD3D11RenderDevice::Flush);

	DrawBatches();
	ClearTextureCache();

#ifndef WOT
	if (UsePrecache && !GIsEditor)
		PrecacheOnFlip = 1;
#endif

	unguard;
}

#else

void UD3D11RenderDevice::Flush(UBOOL AllowPrecache)
{
	guard(UD3D11RenderDevice::Flush);

	DrawBatches();
	ClearTextureCache();

#ifndef WOT
	if (AllowPrecache && UsePrecache && !GIsEditor)
		PrecacheOnFlip = 1;
#endif

	unguard;
}

#endif

#ifdef WOT
// M3.3 B1: moonlight from the INI; WOT_FILL_LIGHT="r g b dx dy dz" (M3.2 diagnostic) still overrides
// it for reproducing M3.2 runs (BSP only, no visibility test). M4: also called at run time (WOTLOOK);
// the original look switches it off without touching the INI values.
void UD3D11RenderDevice::ApplyMoonSettings()
{
	WoTMoonSettings Moon;
	Moon.On = !!MoonLight && MoonLightIntensity > 0.0f && !GWoTLookOriginal;
	Moon.Color = FVector(MoonLightColorR, MoonLightColorG, MoonLightColorB) * Max(MoonLightIntensity, 0.0f);
	Moon.Dir = FVector(MoonLightDirX, MoonLightDirY, MoonLightDirZ);
	Moon.Shadows = !!MoonLightShadows;
	Moon.Meshes = !!MoonLightMeshes;
	Moon.Sky = Clamp(MoonLightSky, 0.0f, 2.0f);
	wchar_t Fill[256] = {};
	float F[6] = { 0, 0, 0, 0, 0, 1 };
	if (GetEnvironmentVariableW(L"WOT_FILL_LIGHT", Fill, 256) &&
		swscanf_s(Fill, L"%f %f %f %f %f %f", &F[0], &F[1], &F[2], &F[3], &F[4], &F[5]) >= 3)
	{
		Moon.On = true;
		Moon.Color = FVector(F[0], F[1], F[2]);
		Moon.Dir = FVector(F[3], F[4], F[5]);
		Moon.Shadows = false;
		Moon.Meshes = false;
		Moon.Sky = 0.0f;
	}
	WoTMoonConfigure(Moon);
}

// M4.2: spell lights from the INI (quality preset -> light count, shadowed lights, map size).
void UD3D11RenderDevice::ApplySpellSettings()
{
	WoTSpellLightSettings S;
	int Q = Clamp(SpellLightQuality, 0, 3);
	S.On = !!SpellLights && Q > 0;
	S.Intensity = Clamp(SpellLightIntensity, 0.0f, 4.0f);
	S.MaxLights = Q == 1 ? 4 : Q == 2 ? 8 : 12;
	WoTSpellLightsConfigure(S);
	SpellShadow.MaxLights = !SpellLightShadows || Q < 2 ? 0 : Q == 2 ? 1 : 2;
	SpellShadow.WantRes = Q >= 3 ? 1024 : 512;
	debugf(TEXT("WOTD3D11: spell light shadows: %d light(s), %dx%d per face"), SpellShadow.MaxLights, SpellShadow.WantRes, SpellShadow.WantRes);
}

// M4.3: ambient occlusion from the INI (WOTLOOK AO changes it for the session only).
void UD3D11RenderDevice::ApplyAOSettings()
{
	AOPass.Mode = Clamp(AmbientOcclusion, 0, 2);
	AOPass.Intensity = Clamp(AOIntensity, 0.0f, 1.0f);
	AOPass.Radius = Clamp(AORadius, 8.0f, 400.0f);
	wchar_t AOView[8] = {};	// M4.5: process-only diagnostic WOT_AO_VIEW=1 occlusion, 2 depth (never an INI option)
	if (GetEnvironmentVariableW(L"WOT_AO_VIEW", AOView, 8))
		AOPass.DebugView = Clamp(_wtoi(AOView), 0, 2);
	debugf(TEXT("WOTD3D11: ambient occlusion mode=%d intensity=%.2f radius=%.0f (multisample=%d)"), AOPass.Mode, AOPass.Intensity, AOPass.Radius,
		SceneBuffers.Multisample);
}

// The engine stores a config bool as its property's bit mask (ADR-027).
static DWORD WoTBoolMask(UObject* O, const TCHAR* Name)
{
	UBoolProperty* P = Cast<UBoolProperty>(FindField<UProperty>(O->GetClass(), Name));
	return P ? P->BitMask : 1u;
}

// M4 C1 - the owner's comparison, live in game: "WOTLOOK ORIGINAL" draws the original 1999 textures
// without moonlight, normal maps or HD overrides; "WOTLOOK REMASTER" restores this renderer's
// improvements; "WOTLOOK TOGGLE"; "WOTLOOK MOON <intensity>" sets the moonlight (0 = off).
// Nothing is saved: the INI keeps the player's settings.
void UD3D11RenderDevice::SetLook(bool Original)
{
	if (Original == GWoTLookOriginal)
		return;
	DrawBatches();
	if (Original)
	{
		SavedNormalMapping = NormalMapping;
		NormalMapping = 0;
	}
	else
		NormalMapping = SavedNormalMapping;
	GWoTLookOriginal = Original;
	ApplyMoonSettings();
	ClearTextureCache();	// re-upload: original textures, or the overrides again (background jobs)
	debugf(TEXT("WOTD3D11: look %s (moon=%d intensity=%.3f normalmapping=%d)"), Original ? TEXT("ORIGINAL") : TEXT("REMASTER"),
		(INT)WoTMoon().On, MoonLightIntensity, (INT)!!NormalMapping);
}
#endif

UBOOL UD3D11RenderDevice::Exec(const TCHAR* Cmd, FOutputDevice& Ar)
{
	guard(UD3D11RenderDevice::Exec);

#ifdef WOT
	if (ParseCommand(&Cmd, TEXT("WOTSTRANDS")))
		return WoTStrandsExec(Cmd, Ar);	// M4.6
	if (ParseCommand(&Cmd, TEXT("WOTFLAMES")))	// M4.7.1: WOTFLAMES [0|1|2|3] - procedural flame volumes off / low / high (half resolution) / full resolution
	{
		if (*Cmd)
			FlameQuality = std::min(std::max(appAtoi(Cmd), 0), 3);
		Ar.Logf(TEXT("flames=%d quality=%d drawn=%d look=%s"), (INT)(FlamePass.Ok && FlameQuality > 0 && !GWoTLookOriginal), (INT)FlameQuality,
			(INT)FlamePass.Max, GWoTLookOriginal ? TEXT("original") : TEXT("remaster"));
		return 1;
	}
	if (ParseCommand(&Cmd, TEXT("WOTGLOBES")))	// M4.6.1: WOTGLOBES [0|1] - the opaque Light Orb globe on/off (A/B)
	{
		if (*Cmd)
			GlobePass.Enabled = appAtoi(Cmd) != 0;
		Ar.Logf(TEXT("globes=%d drawn=%d"), (INT)(GlobePass.Ok && GlobePass.Enabled), GlobePass.Drawn);
		return 1;
	}
	if (ParseCommand(&Cmd, TEXT("WOTLOOK")))
	{
		if (ParseCommand(&Cmd, TEXT("ORIGINAL")))
			SetLook(true);
		else if (ParseCommand(&Cmd, TEXT("REMASTER")))
			SetLook(false);
		else if (ParseCommand(&Cmd, TEXT("TOGGLE")))
			SetLook(!GWoTLookOriginal);
		else if (ParseCommand(&Cmd, TEXT("FOG")))
		{
			// M4.1: WOTLOOK FOG <density> [start] [max opacity] [r g b]; WOTLOOK FOG 0 = off
			float V[6] = { 0.0f, 180.0f, 0.6f, 0.03f, 0.034f, 0.04f };
			for (int k = 0; k < 6; k++)
			{
				while (*Cmd == ' ')
					Cmd++;
				if (!*Cmd)
					break;
				V[k] = appAtof(Cmd);
				while (*Cmd && *Cmd != ' ')
					Cmd++;
			}
			WoTFogSettings Fog = WoTFog();	// M4.3: keeps the ground layer and the scattering
			Fog.On = V[0] > 0.0f;
			Fog.Density = Clamp(V[0], 0.0f, 0.05f);
			Fog.Start = Max(V[1], 0.0f);
			Fog.MaxOpacity = Clamp(V[2], 0.0f, 1.0f);
			Fog.Color = FVector(Clamp(V[3], 0.0f, 1.0f), Clamp(V[4], 0.0f, 1.0f), Clamp(V[5], 0.0f, 1.0f));
			WoTFogConfigure(Fog);
			static int FogLogged = 0;
			if (FogLogged++ < 40)
				debugf(TEXT("WOTD3D11: fog on=%d density=%.6f start=%.0f max=%.2f colour=%.3f %.3f %.3f"), (INT)WoTFog().On,
					Fog.Density, Fog.Start, Fog.MaxOpacity, Fog.Color.X, Fog.Color.Y, Fog.Color.Z);
		}
		else if (ParseCommand(&Cmd, TEXT("GROUNDFOG")))
		{
			// M4.3: WOTLOOK GROUNDFOG <density> <base z> [falloff] [max opacity] [scatter]; density 0 = no layer
			float V[5] = { 0.0f, 0.0f, 120.0f, 0.6f, 0.15f };
			for (int k = 0; k < 5; k++)
			{
				while (*Cmd == ' ')
					Cmd++;
				if (!*Cmd)
					break;
				V[k] = appAtof(Cmd);
				while (*Cmd && *Cmd != ' ')
					Cmd++;
			}
			WoTFogSettings Fog = WoTFog();
			Fog.On = Fog.Density > 0.0f && Fog.MaxOpacity > 0.0f;
			Fog.GroundDensity = Clamp(V[0], 0.0f, 0.05f);
			Fog.GroundBaseZ = V[1];
			Fog.GroundFalloff = Clamp(V[2], 8.0f, 4000.0f);
			Fog.GroundMax = Clamp(V[3], 0.0f, 1.0f);
			Fog.Scatter = Clamp(V[4], 0.0f, 2.0f);
			WoTFogConfigure(Fog);
			static int GroundLogged = 0;
			if (GroundLogged++ < 20)
				debugf(TEXT("WOTD3D11: ground fog density=%.6f base=%.0f falloff=%.0f max=%.2f scatter=%.2f"), Fog.GroundDensity, Fog.GroundBaseZ,
					Fog.GroundFalloff, Fog.GroundMax, Fog.Scatter);
		}
		else if (ParseCommand(&Cmd, TEXT("SOFT")))	// M4.6.1: WOTLOOK SOFT 0|1 - soft particles at run time (A/B)
		{
			SoftParticles = appAtoi(Cmd) ? 1 : 0;
			Ar.Logf(TEXT("soft=%d"), (INT)SoftParticles);
			return 1;
		}
		else if (ParseCommand(&Cmd, TEXT("SHADOWS")))
		{
			// M4.3: WOTLOOK SHADOWS 0|1 - character moon shadows and spell-light shadows (session only)
			int On = appAtoi(Cmd);
			CharacterShadows = On ? WoTBoolMask(this, TEXT("CharacterShadows")) : 0;
			SpellLightShadows = On ? WoTBoolMask(this, TEXT("SpellLightShadows")) : 0;
			ApplySpellSettings();
		}
		else if (ParseCommand(&Cmd, TEXT("AOVIEW")))
		{
			// M4.3: WOTLOOK AOVIEW 0|1|2 - comparison views: 1 occlusion only, 2 linear depth
			AOPass.DebugView = Clamp(appAtoi(Cmd), 0, 2);
		}
		else if (ParseCommand(&Cmd, TEXT("AO")))
		{
			// M4.3: WOTLOOK AO 0|1|2 [intensity] [radius] - off / low / high, this session only
			AmbientOcclusion = Clamp(appAtoi(Cmd), 0, 2);
			while (*Cmd && *Cmd != ' ') Cmd++;
			while (*Cmd == ' ') Cmd++;
			if (*Cmd)
			{
				AOIntensity = appAtof(Cmd);
				while (*Cmd && *Cmd != ' ') Cmd++;
				while (*Cmd == ' ') Cmd++;
				if (*Cmd)
					AORadius = appAtof(Cmd);
			}
			ApplyAOSettings();
		}
		else if (ParseCommand(&Cmd, TEXT("SPELL")))
		{
			// M4.2: WOTLOOK SPELL 0|1 (per-pixel spell lights on/off, this session only); every WOTLOOK reply reports spell=<0|1>
			SpellLights = appAtoi(Cmd) ? WoTBoolMask(this, TEXT("SpellLights")) : 0;
			ApplySpellSettings();
		}
		else if (ParseCommand(&Cmd, TEXT("MOON")))
		{
			MoonLightIntensity = Clamp(appAtof(Cmd), 0.0f, 1.0f);
			MoonLight = MoonLightIntensity > 0.0f ? WoTBoolMask(this, TEXT("MoonLight")) : 0;
			ApplyMoonSettings();
			debugf(TEXT("WOTD3D11: moonlight intensity %.3f (on=%d)"), MoonLightIntensity, (INT)WoTMoon().On);
		}
		Ar.Logf(TEXT("%s moon=%.3f fog=%.6f spell=%d ao=%d shadows=%d"), GWoTLookOriginal ? TEXT("ORIGINAL") : TEXT("REMASTER"), WoTMoon().On ? MoonLightIntensity : 0.0f,
			WoTFog().On ? WoTFog().Density : 0.0f, WoTSpellLightsHandledProbe(), WoTAOActive() ? AOPass.Mode : 0, CharacterShadows ? 1 : 0);
		return 1;
	}
#endif
	if (ParseCommand(&Cmd, TEXT("DGL")))
	{
		if (ParseCommand(&Cmd, TEXT("BUFFERTRIS")))
		{
			return 1;
		}
		else if (ParseCommand(&Cmd, TEXT("BUILD")))
		{
			return 1;
		}
		else if (ParseCommand(&Cmd, TEXT("AA")))
		{
			return 1;
		}
		return 0;
	}
	else if (ParseCommand(&Cmd, TEXT("GetRes")))
	{
		struct Resolution
		{
			int X;
			int Y;

			// For sorting highest resolution first
			bool operator<(const Resolution& other) const { if (X != other.X) return X > other.X; else return Y > other.Y; }
		};

		std::set<Resolution> resolutions;

		// Always include what the monitor is currently using
		resolutions.insert({ DesktopResolution.Width, DesktopResolution.Height });

		IDXGIOutput* output = nullptr;
		HRESULT result = SwapChain->GetContainingOutput(&output);
		if (SUCCEEDED(result))
		{
			UINT numModes = 0;
			result = output->GetDisplayModeList(ActiveHdr ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_R8G8B8A8_UNORM, 0, &numModes, nullptr);
			if (SUCCEEDED(result))
			{
				std::vector<DXGI_MODE_DESC> descs(numModes);
				result = output->GetDisplayModeList(ActiveHdr ? DXGI_FORMAT_R16G16B16A16_FLOAT : DXGI_FORMAT_R8G8B8A8_UNORM, 0, &numModes, descs.data());
				if (SUCCEEDED(result))
				{
					for (const DXGI_MODE_DESC& desc : descs)
					{
						resolutions.insert({ (int)desc.Width, (int)desc.Height });
					}
				}
			}
			output->Release();
		}

		FString Str;
		for (const Resolution& resolution : resolutions)
		{
			Str += FString::Printf(TEXT("%ix%i "), (INT)resolution.X, (INT)resolution.Y);
		}
		Ar.Log(*Str.LeftChop(1));
		return 1;
	}
	else
	{
#if !defined(UNREALGOLD)
		return URenderDevice::Exec(Cmd, Ar);
#else
		return 0;
#endif
	}

	unguard;
}

void UD3D11RenderDevice::MapVertices(bool nextBuffer)
{
	if (!SceneVertices)
	{
		D3D11_MAPPED_SUBRESOURCE mappedVertexBuffer = {};
		HRESULT result = Context->Map(ScenePass.VertexBuffer, 0, nextBuffer ? D3D11_MAP_WRITE_DISCARD : D3D11_MAP_WRITE_NO_OVERWRITE, 0, &mappedVertexBuffer);
		if (SUCCEEDED(result))
		{
			SceneVertices = (SceneVertex*)mappedVertexBuffer.pData;
		}
	}

	if (!SceneIndexes)
	{
		D3D11_MAPPED_SUBRESOURCE mappedIndexBuffer = {};
		HRESULT result = Context->Map(ScenePass.IndexBuffer, 0, nextBuffer ? D3D11_MAP_WRITE_DISCARD : D3D11_MAP_WRITE_NO_OVERWRITE, 0, &mappedIndexBuffer);
		if (SUCCEEDED(result))
		{
			SceneIndexes = (uint32_t*)mappedIndexBuffer.pData;
		}
	}
}

void UD3D11RenderDevice::UnmapVertices()
{
	if (SceneVertices)
	{
		Context->Unmap(ScenePass.VertexBuffer, 0);
		SceneVertices = nullptr;
	}

	if (SceneIndexes)
	{
		Context->Unmap(ScenePass.IndexBuffer, 0);
		SceneIndexes = nullptr;
	}
}

void UD3D11RenderDevice::Lock(FPlane InFlashScale, FPlane InFlashFog, FPlane ScreenClear, DWORD RenderLockFlags, BYTE* InHitData, INT* InHitSize)
{
	guard(UD3D11RenderDevice::Lock);

	Timers.DrawBatches.Reset();
	Timers.DrawComplexSurface.Reset();
	Timers.DrawGouraudPolygon.Reset();
	Timers.DrawTile.Reset();
	Timers.DrawGouraudTriangles.Reset();
	Timers.TextureCache.Reset();
	Timers.TextureUpload.Reset();

	nulltex = Textures->GetNullTexture();
#ifdef WOT
	WoTJobsPump(this);	// M3.3: GPU creation of finished background loads, before anything is drawn
	WoTMoonShadowRender();	// M3.3: moon shadow map of a newly loaded level (once per level)
	{
		// M4.2: shadow maps of the shadowed spell lights (level of the last scene, if still alive)
		ULevel* L = (ULevel*)LastLockLevel;
		if (L && UObject::GetIndexedObject(LastLockLevelIndex) != L)
			L = nullptr;
		WoTSpellShadowRender(L);
	}
#endif

	int wantedBufferCount = UseVSync ? 2 : 3;
	if (BufferCount != wantedBufferCount)
	{
		BufferCount = wantedBufferCount;
		ReleaseSwapChainResources();
		UpdateSwapChain();
	}

	if (CurrentSizeX && CurrentSizeY)
	{
		try
		{
			ResizeSceneBuffers(CurrentSizeX, CurrentSizeY, GetSettingsMultisample());
		}
		catch (const std::exception& e)
		{
			debugf(TEXT("Could not resize scene buffers: %s"), to_utf16(e.what()).c_str());
			return;
		}
	}

	HitData = InHitData;
	HitSize = InHitSize;

	FlashScale = InFlashScale;
	FlashFog = InFlashFog;
#ifdef WOT
	GWoTStats.LastFlashScale = InFlashScale;
	GWoTStats.LastFlashFog = InFlashFog;
	WoTGpuBegin(Device, Context);
#endif

	FLOAT color[4] = { ScreenClear.X, ScreenClear.Y, ScreenClear.Z, ScreenClear.W };
	FLOAT zero[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
	ID3D11RenderTargetView* views[3] = { SceneBuffers.ColorBufferView, SceneBuffers.HitBufferView, nullptr };
	Context->ClearRenderTargetView(SceneBuffers.ColorBufferView, color);
	Context->ClearRenderTargetView(SceneBuffers.HitBufferView, zero);
	Context->ClearDepthStencilView(SceneBuffers.DepthBufferView, D3D11_CLEAR_DEPTH, 1.0f, 0);
#ifdef WOT
	views[2] = WoTDepthTarget();	// M4.3: baked lighting + depth for the ambient occlusion (M4.6: also soft particles, strands)
	if (views[2])
		WoTAOClear();
	SoftDepthBound = false;
	{
		ID3D11ShaderResourceView* NoDepth[1] = { nullptr };
		Context->PSSetShaderResources(10, 1, NoDepth);	// M4.6: last frame's soft-particle binding
	}
	StrandPass.Drawn = false;
	StrandPass.ViewValid = false;
	Context->OMSetRenderTargets(views[2] ? 3 : 2, views, SceneBuffers.DepthBufferView);
#else
	Context->OMSetRenderTargets(2, views, SceneBuffers.DepthBufferView);
#endif

	UINT stride = sizeof(SceneVertex);
	UINT offset = 0;
	ID3D11Buffer* vertexBuffers[1] = { ScenePass.VertexBuffer.get() };
	ID3D11Buffer* cbs[1] = { ScenePass.ConstantBuffer.get() };
	Context->IASetVertexBuffers(0, 1, vertexBuffers, &stride, &offset);
	Context->IASetIndexBuffer(ScenePass.IndexBuffer, DXGI_FORMAT_R32_UINT, 0);
	Context->IASetInputLayout(ScenePass.InputLayout);
	Context->VSSetShader(ScenePass.VertexShader, nullptr, 0);
	Context->VSSetConstantBuffers(0, 1, cbs);
#ifdef WOT
	ID3D11Buffer* materialCbs[1] = { ScenePass.MaterialBuffer.get() };
	Context->PSSetConstantBuffers(1, 1, materialCbs);
	WoTMoonShadowBind();
	WoTSpellShadowBind();
#endif
	Context->RSSetState(ScenePass.RasterizerState[SceneBuffers.Multisample > 1]);

	D3D11_RECT box = {};
	box.right = CurrentSizeX;
	box.bottom = CurrentSizeY;
	Context->RSSetScissorRects(1, &box);

	MapVertices(true);

	SceneConstants.HitIndex = 0;
	ForceHitIndex = -1;

	IsLocked = true;

	unguard;
}

void UD3D11RenderDevice::DrawStats(FSceneNode* Frame)
{
	Super::DrawStats(Frame);

	CycleTimer::SetActive(true);

#if defined(OLDUNREAL469SDK)
	GRender->ShowStat(
		CurrentFrame,
		TEXT("D3D11: Draw calls: %d, Complex surfaces: %d, Gouraud polygons: %d, Tiles: %d; Uploads: %d, Rect Uploads: %d, Buffers Used: %d\r\n"),
		Stats.DrawCalls,
		Stats.ComplexSurfaces,
		Stats.GouraudPolygons,
		Stats.Tiles,
		Stats.Uploads,
		Stats.RectUploads,
		Stats.BuffersUsed);

	GRender->ShowStat(
		CurrentFrame,
		TEXT("D3D11: DrawBatches: %f ms, Complex surfaces: %f ms, Polygons: %f ms, Tiles: %f ms, Cache %f ms, Upload %f ms\r\n"),
		Timers.DrawBatches.TimeMS(),
		Timers.DrawComplexSurface.TimeMS(),
		Timers.DrawGouraudPolygon.TimeMS() + Timers.DrawGouraudTriangles.TimeMS(),
		Timers.DrawTile.TimeMS(),
		Timers.TextureCache.TimeMS(),
		Timers.TextureUpload.TimeMS());
#endif

	Stats.DrawCalls = 0;
	Stats.ComplexSurfaces = 0;
	Stats.GouraudPolygons = 0;
	Stats.Tiles = 0;
	Stats.Uploads = 0;
	Stats.RectUploads = 0;
	Stats.BuffersUsed = 1;
}

PresentPushConstants UD3D11RenderDevice::GetPresentPushConstants()
{
	PresentPushConstants pushconstants;
	pushconstants.HdrScale = 0.8f + HdrScale * (3.0f / 255.0f);
	if (WOT_ISORTHO(Viewport))
	{
		pushconstants.GammaCorrection = { 1.0f };
		pushconstants.Contrast = 1.0f;
		pushconstants.Saturation = 1.0f;
		pushconstants.Brightness = 0.0f;
	}
	else
	{
		float brightness = Clamp(WOT_CLIENT_BRIGHTNESS(Viewport) * 2.0, 0.05, 2.99);

		if (GammaMode == 0)
		{
			float invGammaRed = 1.0f / Max(brightness + GammaOffset + GammaOffsetRed, 0.001f);
			float invGammaGreen = 1.0f / Max(brightness + GammaOffset + GammaOffsetGreen, 0.001f);
			float invGammaBlue = 1.0f / Max(brightness + GammaOffset + GammaOffsetBlue, 0.001f);
			pushconstants.GammaCorrection = vec4(invGammaRed, invGammaGreen, invGammaBlue, 0.0f);
		}
		else
		{
			float invGammaRed = (GammaOffset + GammaOffsetRed + 2.0f) > 0.0f ? 1.0f / (GammaOffset + GammaOffsetRed + 1.0f) : 1.0f;
			float invGammaGreen = (GammaOffset + GammaOffsetGreen + 2.0f) > 0.0f ? 1.0f / (GammaOffset + GammaOffsetGreen + 1.0f) : 1.0f;
			float invGammaBlue = (GammaOffset + GammaOffsetBlue + 2.0f) > 0.0f ? 1.0f / (GammaOffset + GammaOffsetBlue + 1.0f) : 1.0f;
			pushconstants.GammaCorrection = vec4(invGammaRed, invGammaGreen, invGammaBlue, brightness);
		}

		// pushconstants.Contrast = clamp(Contrast, 0.1f, 3.f);
		if (Contrast >= 128)
		{
			pushconstants.Contrast = 1.0f + (Contrast - 128) / 127.0f * 3.0f;
		}
		else
		{
			pushconstants.Contrast = Max(Contrast / 128.0f, 0.1f);
		}

		// pushconstants.Saturation = clamp(Saturation, -1.0f, 1.0f);
		pushconstants.Saturation = 1.0f - 2.0f * (255 - Saturation) / 255.0f;

		// pushconstants.Brightness = clamp(LinearBrightness, -1.8f, 1.8f);
		if (LinearBrightness >= 128)
		{
			pushconstants.Brightness = (LinearBrightness - 128) / 127.0f * 1.8f;
		}
		else
		{
			pushconstants.Brightness = (128 - LinearBrightness) / 128.0f * -1.8f;
		}
	}
	return pushconstants;
}

void UD3D11RenderDevice::Unlock(UBOOL Blit)
{
#ifdef WOT
	WoTTraceCall(TEXT("unlock"), nullptr, nullptr, nullptr, 0.0f, Blit, true);
#endif
	guard(UD3D11RenderDevice::Unlock);

	if (!IsLocked) // Don't trust the engine.
		return;

#ifdef WOT
	if (!StrandPass.Drawn && Blit)
		WoTStrandsDraw();	// M4.6: no canvas this frame
#endif
	DrawBatches();
	UnmapVertices();

	Batch.SceneIndexStart = 0;
	SceneVertexPos = 0;
	SceneIndexPos = 0;

	if (Blit)
	{
#ifdef WOT
		WoTAORun();	// M4.3
#endif
		if (SceneBuffers.Multisample > 1)
		{
			Context->ResolveSubresource(SceneBuffers.PPImage[0], 0, SceneBuffers.ColorBuffer, 0, DXGI_FORMAT_R16G16B16A16_FLOAT);
		}
		else
		{
			Context->CopyResource(SceneBuffers.PPImage[0], SceneBuffers.ColorBuffer);
		}

		if (Bloom)
		{
			RunBloomPass();
		}

		ID3D11RenderTargetView* rtvs[1] = { BackBufferView.get() };
		Context->OMSetRenderTargets(1, rtvs, nullptr);

		D3D11_VIEWPORT viewport = {};
		viewport.Width = CurrentSizeX;
		viewport.Height = CurrentSizeY;
		viewport.MaxDepth = 1.0f;
		Context->RSSetViewports(1, &viewport);

		PresentPushConstants pushconstants = GetPresentPushConstants();

		// Select present shader based on what the user is actually using
		int presentShader = 0;
		if (ActiveHdr) presentShader |= 1;
		if (GammaMode == 1) presentShader |= 2;
		if (pushconstants.Brightness != 0.0f || pushconstants.Contrast != 1.0f || pushconstants.Saturation != 1.0f) presentShader |= (Clamp(GrayFormula, 0, 2) + 1) << 2;

		UINT stride = sizeof(vec2);
		UINT offset = 0;
		ID3D11Buffer* vertexBuffers[1] = { PresentPass.PPStepVertexBuffer.get()};
		ID3D11ShaderResourceView* psResources[] = { SceneBuffers.PPImageShaderView[0], PresentPass.DitherTextureView};
		ID3D11Buffer* cbs[1] = { PresentPass.PresentConstantBuffer.get() };
		Context->IASetVertexBuffers(0, 1, vertexBuffers, &stride, &offset);
		Context->IASetInputLayout(PresentPass.PPStepLayout);
		Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
		Context->VSSetShader(PresentPass.PPStep, nullptr, 0);
		Context->RSSetState(PresentPass.RasterizerState);
		Context->PSSetShader(PresentPass.Present[presentShader], nullptr, 0);
		Context->PSSetConstantBuffers(0, 1, cbs);
		Context->PSSetShaderResources(0, 2, psResources);
		Context->OMSetDepthStencilState(PresentPass.DepthStencilState, 0);
		Context->OMSetBlendState(PresentPass.BlendState, nullptr, 0xffffffff);
		Context->UpdateSubresource(PresentPass.PresentConstantBuffer, 0, nullptr, &pushconstants, 0, 0);
		Context->Draw(6, 0);

		#ifdef WOT
		WoTGpuEnd(Context);
		double PresentBegin = WoTNowMs();
		#endif
		if (SwapChain1)
		{
			UINT flags = 0;
			if (!UseVSync && !CurrentFullscreen && DxgiSwapChainAllowTearing)
				flags |= DXGI_PRESENT_ALLOW_TEARING;

			DXGI_PRESENT_PARAMETERS presentParams = {};
			SwapChain1->Present1(UseVSync ? 1 : 0, flags, &presentParams);
		}
		else
		{
			SwapChain->Present(UseVSync ? 1 : 0, 0);
		}
#ifdef WOT
		GWoTStats.OnWait(WoTNowMs() - PresentBegin);	// Present blocks on vsync/queue: not CPU work
		GWoTStats.OnWait(WoTFrameLimit(FPSLimit));
		GWoTStats.OnPresent();
		if (StatsEveryFrames > 0 && GWoTStats.Frames > 0 && GWoTStats.Frames % StatsEveryFrames == 0)
		{
			GWoTStats.Report(TEXT("periodic"), Device);
			debugf(TEXT("WOTD3D11: periodic scene-node constant refreshes=%d (M4.5 A3: draws on a node other than the last SetSceneNode)"), (INT)WoTNodeSwitches);
			WoTNodeSwitches = 0;
			debugf(TEXT("WOTD3D11: normal-mapped facets=%.1f vertices=%.1f cpu=%.4fms (light selection %.4fms) per frame (last %d frames) lights=%d materials=%d mesh-nm-polys=%.1f"),
				GWoTNMFacets / (double)StatsEveryFrames, GWoTNMVertices / (double)StatsEveryFrames,
				GWoTNMCpuMs / StatsEveryFrames, GWoTLightSelectMs / StatsEveryFrames, StatsEveryFrames, (INT)WoTLights().size(),
				WoTMaterialCount(), GWoTNMMeshPolys / (double)StatsEveryFrames);
			{
				long Hits, Misses, Cells;
				WoTLightCacheStats(Hits, Misses, Cells);
				if (Hits + Misses)
					debugf(TEXT("WOTD3D11: static-light cache hits=%d misses=%d cells=%d"), (INT)Hits, (INT)Misses, (INT)Cells);
			}
			if (WoTMoon().On)
				debugf(TEXT("WOTD3D11: moonlight per frame mesh-light-cpu=%.4fms shadow-map=%d res=%d texel=%.2f"),
					GWoTMeshLightMs / StatsEveryFrames, (INT)WoTMoonShadow(0).Ready, WoTMoonShadow(0).Res, WoTMoonShadow(0).TexelWorld);
			GWoTNMFacets = GWoTNMVertices = GWoTNMMeshPolys = 0;
			GWoTNMCpuMs = GWoTLightSelectMs = GWoTMeshLightMs = 0.0;
		}
#endif

		Batch.Pipeline = nullptr;
		Batch.Tex = nullptr;
		Batch.Lightmap = nullptr;
		Batch.Detailtex = nullptr;
		Batch.Macrotex = nullptr;
		Batch.SceneIndexStart = 0;

		UpdateLODBias();
	}
#ifdef WOT
	if (!Blit) WoTGpuEnd(Context);
#endif

	if (HitData)
	{
		D3D11_BOX box = {};
		box.left = Viewport->HitX;
		box.right = Viewport->HitX + Viewport->HitXL;
		box.top = SceneBuffers.Height - Viewport->HitY - Viewport->HitYL;
		box.bottom = SceneBuffers.Height - Viewport->HitY;
		box.front = 0;
		box.back = 1;

		// Resolve multisampling
		if (SceneBuffers.Multisample > 1)
		{
			ID3D11RenderTargetView* rtvs[1] = { SceneBuffers.PPHitBufferView.get() };
			Context->OMSetRenderTargets(1, rtvs, nullptr);

			D3D11_VIEWPORT viewport = {};
			viewport.TopLeftX = box.left;
			viewport.TopLeftY = box.top;
			viewport.Width = box.right - box.left;
			viewport.Height = box.bottom - box.top;
			viewport.MaxDepth = 1.0f;
			Context->RSSetViewports(1, &viewport);

			UINT stride = sizeof(vec2);
			UINT offset = 0;
			ID3D11Buffer* vertexBuffers[1] = { PresentPass.PPStepVertexBuffer.get() };
			ID3D11ShaderResourceView* srvs[1] = { SceneBuffers.HitBufferShaderView.get() };
			Context->IASetVertexBuffers(0, 1, vertexBuffers, &stride, &offset);
			Context->IASetInputLayout(PresentPass.PPStepLayout);
			Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
			Context->VSSetShader(PresentPass.PPStep, nullptr, 0);
			Context->RSSetState(PresentPass.RasterizerState);
			Context->PSSetShader(PresentPass.HitResolve, nullptr, 0);
			Context->PSSetShaderResources(0, 1, srvs);
			Context->OMSetDepthStencilState(PresentPass.DepthStencilState, 0);
			Context->OMSetBlendState(PresentPass.BlendState, nullptr, 0xffffffff);

			Context->Draw(6, 0);
		}
		else
		{
			Context->CopySubresourceRegion(SceneBuffers.PPHitBuffer, 0, box.left, box.top, 0, SceneBuffers.HitBuffer, 0, &box);
		}

		// Copy the hit buffer to a mappable texture, but only the part we want to examine
		Context->CopySubresourceRegion(SceneBuffers.StagingHitBuffer, 0, 0, 0, 0, SceneBuffers.PPHitBuffer, 0, &box);

		// Lock the buffer and look for the last hit
		int hit = 0;
		D3D11_MAPPED_SUBRESOURCE mapping = {};
		HRESULT result = Context->Map(SceneBuffers.StagingHitBuffer, 0, D3D11_MAP_READ, 0, &mapping);
		if (SUCCEEDED(result))
		{
			int width = Viewport->HitXL;
			int height = Viewport->HitYL;
			for (int y = 0; y < height; y++)
			{
				const INT* line = (const INT*)(((const char*)mapping.pData) + y * mapping.RowPitch);
				for (int x = 0; x < width; x++)
				{
					hit = std::max(hit, line[x]);
				}
			}
			Context->Unmap(SceneBuffers.StagingHitBuffer, 0);
		}
		hit--;

		hit = std::max(hit, ForceHitIndex);

		if (hit >= 0 && hit < (int)HitQueries.size())
		{
			const HitQuery& query = HitQueries[hit];
			memcpy(HitData, HitBuffer.data() + query.Start, query.Count);
			*HitSize = query.Count;
		}
		else
		{
			*HitSize = 0;
		}
	}

	Context->OMSetRenderTargets(0, nullptr, nullptr);

	HitQueryStack.clear();
	HitQueries.clear();
	HitBuffer.clear();
	HitData = nullptr;
	HitSize = nullptr;

	IsLocked = false;

	PrintDebugLayerMessages();

	unguard;
}

void UD3D11RenderDevice::PushHit(const BYTE* Data, INT Count)
{
	guard(UD3D11RenderDevice::PushHit);

	if (Count <= 0) return;
	HitQueryStack.insert(HitQueryStack.end(), Data, Data + Count);

	SetHitLocation();

	unguard;
}

void UD3D11RenderDevice::PopHit(INT Count, UBOOL bForce)
{
	guard(UD3D11RenderDevice::PopHit);

	if (bForce) // Force hit what we are popping
		ForceHitIndex = HitQueries.size() - 1;

	HitQueryStack.resize(HitQueryStack.size() - Count);

	SetHitLocation();

	unguard;
}

void UD3D11RenderDevice::SetHitLocation()
{
	DrawBatches();

	if (!HitQueryStack.empty())
	{
		INT index = HitQueries.size();

		HitQuery query;
		query.Start = HitBuffer.size();
		query.Count = HitQueryStack.size();
		HitQueries.push_back(query);

		HitBuffer.insert(HitBuffer.end(), HitQueryStack.begin(), HitQueryStack.end());

		SceneConstants.HitIndex = index + 1;
	}
	else
	{
		SceneConstants.HitIndex = 0;
	}

	Context->UpdateSubresource(ScenePass.ConstantBuffer, 0, nullptr, &SceneConstants, 0, 0);
}

#if defined(OLDUNREAL469SDK)

UBOOL UD3D11RenderDevice::SupportsTextureFormat(ETextureFormat Format)
{
	guard(UD3D11RenderDevice::SupportsTextureFormat);

	return Uploads->SupportsTextureFormat(Format) ? TRUE : FALSE;

	unguard;
}

void UD3D11RenderDevice::UpdateTextureRect(FTextureInfo& Info, INT U, INT V, INT UL, INT VL)
{
	guardSlow(UD3D11RenderDevice::UpdateTextureRect);

	Textures->UpdateTextureRect(&Info, U, V, UL, VL);

	unguardSlow;
}

#endif

void UD3D11RenderDevice::DrawComplexSurface(FSceneNode* Frame, FSurfaceInfo& Surface, FSurfaceFacet& Facet)
{
	WOT_TRACE("surface", Frame, nullptr, 0.0f, Surface.PolyFlags);
	guardSlow(UD3D11RenderDevice::DrawComplexSurface);
#ifdef WOT
	WoTEnsureFrame(Frame);	// M4.5 A3
#endif

	Timers.DrawComplexSurface.Clock();
	ActiveTimer = &Timers.DrawComplexSurface;

	DWORD PolyFlags = ApplyPrecedenceRules(Surface.PolyFlags);

	ComplexSurfaceInfo info;
	info.facet = &Facet;
	info.tex = Textures->GetTexture(Surface.Texture, !!(PolyFlags & PF_Masked));
	info.lightmap = Textures->GetTexture(Surface.LightMap, false);
	info.macrotex = Textures->GetTexture(Surface.MacroTexture, false);
	info.detailtex = Textures->GetTexture(Surface.DetailTexture, false);
	info.fogmap = (Surface.FogMap && Surface.FogMap->Mips[0] && Surface.FogMap->Mips[0]->DataPtr) ?
		Textures->GetTexture(Surface.FogMap, false) : nulltex;
	info.editorcolor = nullptr;

#if defined(UNREALGOLD)
	if (Surface.DetailTexture && Surface.FogMap) info.detailtex = nulltex;
#else
	if ((Surface.DetailTexture && Surface.FogMap) || (!DetailTextures)) info.detailtex = nulltex;
#endif

	if (info.fogmap != nulltex)
		info.detailtex = info.fogmap;

#ifdef WOT
	GWoTStats.OnDraw(0, Surface.PolyFlags);
	GWoTStats.OnSurface(Surface.LightMap, Surface.MacroTexture, Surface.DetailTexture, Surface.FogMap, PolyFlags);
	// Local source-surface locator: report geometry metadata, never asset pixels.
	static wchar_t Locate[512] = {};
	static bool LocateRead = false;
	if (!LocateRead)
	{
		GetEnvironmentVariableW(L"WOT_HD_LOCATE", Locate, 512);
		LocateRead = true;
	}
	// M3.1: each distinct facet once (up to 400), in WORLD space via Frame->Uncoords, with the
	// texture axes (texels per world unit), the texel coordinate range of its polygons and the
	// owning camera, so orientation/UV continuity can be checked. Never logs pixels.
	static auto* Seen = new std::set<long long>();	// never freed: engine allocator (see WoTHDTextures)
	if (Seen->size() < 400 && Surface.Texture && Surface.Texture->Texture && Facet.Polys &&
		Locate[0] &&
		appStricmp(Locate, Surface.Texture->Texture->GetPathName()) == 0)
	{
		FVector Center(0, 0, 0);
		int Count = 0;
		FLOAT UMin = 1e9f, UMax = -1e9f, VMin = 1e9f, VMax = -1e9f;
		FVector XA = Facet.MapCoords.XAxis, YA = Facet.MapCoords.YAxis;
		FLOAT UBase = (XA | Facet.MapCoords.Origin) + Surface.Texture->Pan.X;
		FLOAT VBase = (YA | Facet.MapCoords.Origin) + Surface.Texture->Pan.Y;
		for (FSavedPoly* P = Facet.Polys; P; P = P->Next)
			for (int i = 0; i < P->NumPts; i++)
			{
				const FVector& V = P->Pts[i]->Point;
				Center += V;
				Count++;
				FLOAT U = (V | XA) - UBase, W = (V | YA) - VBase;
				UMin = Min(UMin, U); UMax = Max(UMax, U); VMin = Min(VMin, W); VMax = Max(VMax, W);
			}
		if (Count) Center /= (FLOAT)Count;
		FVector World = Center.TransformPointBy(Frame->Uncoords);
		FVector WU = XA.TransformVectorBy(Frame->Uncoords), WV = YA.TransformVectorBy(Frame->Uncoords);
		FVector N = (WU ^ WV).SafeNormal();
		long long Key = ((long long)appRound(World.X / 4) * 73856093LL) ^ ((long long)appRound(World.Y / 4) * 19349663LL)
			^ ((long long)appRound(World.Z / 4) * 83492791LL);
		if (Seen->insert(Key).second)
			debugf(TEXT("WOTD3D11: located %s world=(%.1f %.1f %.1f) normal=(%.3f %.3f %.3f) uaxis=(%.4f %.4f %.4f) vaxis=(%.4f %.4f %.4f) u=[%.1f %.1f] v=[%.1f %.1f] cam=(%.1f %.1f %.1f) lightmap=%d detail=%d"),
				Locate, World.X, World.Y, World.Z, N.X, N.Y, N.Z, WU.X, WU.Y, WU.Z, WV.X, WV.Y, WV.Z,
				UMin, UMax, VMin, VMax, Frame->Coords.Origin.X, Frame->Coords.Origin.Y, Frame->Coords.Origin.Z,
				Surface.LightMap != nullptr, Surface.DetailTexture != nullptr);
	}
	// M3.3: WOT_LIST_TEXTURES=1 lists each distinct BSP texture once (engine paths only; used to
	// pick textures for the synthetic material stress test).
	static int ListTextures = -1;
	if (ListTextures < 0)
	{
		wchar_t B[8] = {};
		ListTextures = GetEnvironmentVariableW(L"WOT_LIST_TEXTURES", B, 8) ? 1 : 0;
	}
	static auto* Listed = new std::set<UTexture*>();	// never freed: engine allocator
	if (ListTextures && Surface.Texture && Surface.Texture->Texture && Listed->size() < 1000 && Listed->insert(Surface.Texture->Texture).second)
		debugf(TEXT("WOTD3D11: texture-used surface %s %dx%d lightmap=%d"), Surface.Texture->Texture->GetPathName(),
			Surface.Texture->USize, Surface.Texture->VSize, Surface.LightMap != nullptr);
	// M3.2: optional normal-mapped material (descriptor in HDTextures, see WoTMaterials.h).
	if (NormalMapping && Surface.Texture && Surface.Texture->Texture && Facet.Polys)
	{
		WoTMaterial* Mat = WoTMaterialStress(Facet.Polys->Pts[0]->Point.TransformPointBy(Frame->Uncoords));
		if (!Mat)
			Mat = WoTMaterialFor(Surface.Texture->Texture);
		if (Mat && WoTMaterialEnsureLoaded(this, *Mat, nulltex))
			info.material = Mat;
	}
#endif
	SetPipeline(PolyFlags);
	SetDescriptorSet(PolyFlags, info);

#ifdef WOT
	if (info.material)
		DrawComplexSurfaceFacesNM(Frame, Surface, info);
	else
#endif
	DrawComplexSurfaceFaces(info);

	Stats.ComplexSurfaces++;
	Timers.DrawComplexSurface.Unclock();
	ActiveTimer = nullptr;

	if (!GIsEditor || (PolyFlags & (PF_Selected | PF_FlatShaded)) == 0)
		return;

	// Editor highlight surface (so stupid this is delegated to the renderdev as the engine could just issue a second call):

	SetPipeline(PF_Highlighted);
	SetDescriptorSet(PF_Highlighted);

	vec4 editorcolor;
	if (PolyFlags & PF_FlatShaded)
	{
		editorcolor.x = Surface.FlatColor.R / 255.0f;
		editorcolor.y = Surface.FlatColor.G / 255.0f;
		editorcolor.z = Surface.FlatColor.B / 255.0f;
		editorcolor.w = 0.85f;
		if (PolyFlags & PF_Selected)
		{
			editorcolor.x *= 1.5f;
			editorcolor.y *= 1.5f;
			editorcolor.z *= 1.5f;
			editorcolor.w = 1.0f;
		}
	}
	else
	{
		editorcolor = vec4(0.0f, 0.0f, 0.05f, 0.20f);
	}
	info.editorcolor = &editorcolor;

	DrawComplexSurfaceFaces(info);

	unguardSlow;
}

#ifdef WOT
FVector WoTFacetNormal(const FSurfaceFacet* Facet);
#endif

#ifdef USE_SSE2

// Calculates dot(vec4, vec4). All elements will hold the result.
inline __m128 sse_dot4(__m128 v0, __m128 v1)
{
	v0 = _mm_mul_ps(v0, v1);

	v1 = _mm_shuffle_ps(v0, v0, _MM_SHUFFLE(2, 3, 0, 1));
	v0 = _mm_add_ps(v0, v1);
	v1 = _mm_shuffle_ps(v0, v0, _MM_SHUFFLE(0, 1, 2, 3));
	v0 = _mm_add_ps(v0, v1);

	return v0;
}

void UD3D11RenderDevice::DrawComplexSurfaceFaces(const ComplexSurfaceInfo& info)
{
	uint32_t flags = 0;
	if (info.lightmap != nulltex) flags |= 1;
	if (info.macrotex != nulltex) flags |= 2;
	if (info.detailtex != nulltex && info.fogmap == nulltex) flags |= 4;
	if (info.fogmap != nulltex) flags |= 8;
	if (LightMode == 1) flags |= 64;

	__m128 mflags = _mm_castsi128_ps(_mm_cvtsi32_si128(flags));
	__m128 maskClearW = _mm_castsi128_ps(_mm_setr_epi32(0xffffffff, 0xffffffff, 0xffffffff, 0));
	__m128 xaxis = _mm_and_ps(_mm_loadu_ps((float*)&info.facet->MapCoords.XAxis), maskClearW);
	__m128 yaxis = _mm_and_ps(_mm_loadu_ps((float*)&info.facet->MapCoords.YAxis), maskClearW);
	__m128 origin = _mm_and_ps(_mm_loadu_ps((float*)&info.facet->MapCoords.Origin), maskClearW);

	__m128 UDot = sse_dot4(xaxis, origin);
	__m128 VDot = sse_dot4(yaxis, origin);
	__m128 UVDot = _mm_shuffle_ps(UDot, VDot, _MM_SHUFFLE(0, 0, 0, 0));
	UVDot = _mm_shuffle_ps(UVDot, UVDot, _MM_SHUFFLE(2, 0, 2, 0));

	float UPan = info.tex->PanX;
	float VPan = info.tex->PanY;
	float LMUPan = info.lightmap->PanX - 0.5f * info.lightmap->UScale;
	float LMVPan = info.lightmap->PanY - 0.5f * info.lightmap->VScale;
	__m128 pan0 = _mm_add_ps(UVDot, _mm_setr_ps(UPan, VPan, LMUPan, LMVPan));

	float MacroUPan = info.macrotex->PanX;
	float MacroVPan = info.macrotex->PanY;
	float DetailUPan = info.fogmap == nulltex ? info.detailtex->PanX : info.fogmap->PanX - 0.5f * info.fogmap->UScale;
	float DetailVPan = info.fogmap == nulltex ? info.detailtex->PanY : info.fogmap->PanY - 0.5f * info.fogmap->VScale;
	__m128 pan1 = _mm_add_ps(UVDot, _mm_setr_ps(MacroUPan, MacroVPan, DetailUPan, DetailVPan));

	float UMult = info.tex->UMult;
	float VMult = info.tex->VMult;
	float LMUMult = info.lightmap->UMult;
	float LMVMult = info.lightmap->VMult;
	__m128 mult0 = _mm_setr_ps(UMult, VMult, LMUMult, LMVMult);

	float MacroUMult = info.macrotex->UMult;
	float MacroVMult = info.macrotex->VMult;
	float DetailUMult = info.fogmap == nulltex ? info.detailtex->UMult : info.fogmap->UMult;
	float DetailVMult = info.fogmap == nulltex ? info.detailtex->VMult : info.fogmap->VMult;
	__m128 mult1 = _mm_setr_ps(MacroUMult, MacroVMult, DetailUMult, DetailVMult);

	__m128 color = info.editorcolor ? _mm_loadu_ps(&info.editorcolor->x) : _mm_set_ps1(1.0f);
#ifdef WOT
	FVector FacetN = WoTFacetNormal(info.facet);
	__m128 normal = _mm_setr_ps(FacetN.X, FacetN.Y, FacetN.Z, 1.0f);
#endif

	for (FSavedPoly* Poly = info.facet->Polys; Poly; Poly = Poly->Next)
	{
		auto pts = Poly->Pts;
		uint32_t vcount = Poly->NumPts;
		if (vcount < 3) continue;

		uint32_t icount = (vcount - 2) * 3;
		auto alloc = ReserveVertices(vcount, icount);
		if (alloc.vptr)
		{
			SceneVertex* vptr = alloc.vptr;
			uint32_t* iptr = alloc.iptr;
			uint32_t vpos = alloc.vpos;

			for (uint32_t i = 0; i < vcount; i++)
			{
				__m128 point = _mm_and_ps(_mm_loadu_ps((float*)&pts[i]->Point), maskClearW);
				__m128 u = sse_dot4(xaxis, point);
				__m128 v = sse_dot4(yaxis, point);
				__m128 uv = _mm_shuffle_ps(u, v, _MM_SHUFFLE(0, 0, 0, 0));
				uv = _mm_shuffle_ps(uv, uv, _MM_SHUFFLE(2, 0, 2, 0));

				__m128 pos = _mm_or_ps(_mm_shuffle_ps(point, point, _MM_SHUFFLE(2, 1, 0, 3)), mflags);
				__m128 uv0 = _mm_mul_ps(_mm_sub_ps(uv, pan0), mult0);
				__m128 uv1 = _mm_mul_ps(_mm_sub_ps(uv, pan1), mult1);

				_mm_store_ps((float*)vptr, pos);
				_mm_store_ps((float*)vptr + 4, uv0);
				_mm_store_ps((float*)vptr + 8, uv1);
				_mm_store_ps((float*)vptr + 12, color);
#ifdef WOT
				_mm_store_ps((float*)vptr + 24, normal);
#endif
				vptr++;
			}

			for (uint32_t i = vpos + 2; i < vpos + vcount; i++)
			{
				*(iptr++) = vpos;
				*(iptr++) = i - 1;
				*(iptr++) = i;
			}

			UseVertices(vcount, icount);
		}
	}
}

#else

void UD3D11RenderDevice::DrawComplexSurfaceFaces(const ComplexSurfaceInfo& info)
{
	uint32_t flags = 0;
	if (info.lightmap != nulltex) flags |= 1;
	if (info.macrotex != nulltex) flags |= 2;
	if (info.detailtex != nulltex && info.fogmap == nulltex) flags |= 4;
	if (info.fogmap != nulltex) flags |= 8;
	if (LightMode == 1) flags |= 64;

	FVector xaxis = info.facet->MapCoords.XAxis;
	FVector yaxis = info.facet->MapCoords.YAxis;
	float UDot = xaxis | info.facet->MapCoords.Origin;
	float VDot = yaxis | info.facet->MapCoords.Origin;

	float UPan = UDot + info.tex->PanX;
	float VPan = VDot + info.tex->PanY;
	float LMUPan = UDot + info.lightmap->PanX - 0.5f * info.lightmap->UScale;
	float LMVPan = VDot + info.lightmap->PanY - 0.5f * info.lightmap->VScale;
	float MacroUPan = UDot + info.macrotex->PanX;
	float MacroVPan = VDot + info.macrotex->PanY;
	float DetailUPan = UDot + (info.fogmap == nulltex ? info.detailtex->PanX : info.fogmap->PanX - 0.5f * info.fogmap->UScale);
	float DetailVPan = VDot + (info.fogmap == nulltex ? info.detailtex->PanY : info.fogmap->PanY - 0.5f * info.fogmap->VScale);

	float UMult = info.tex->UMult;
	float VMult = info.tex->VMult;
	float LMUMult = info.lightmap->UMult;
	float LMVMult = info.lightmap->VMult;
	float MacroUMult = info.macrotex->UMult;
	float MacroVMult = info.macrotex->VMult;
	float DetailUMult = info.fogmap == nulltex ? info.detailtex->UMult : info.fogmap->UMult;
	float DetailVMult = info.fogmap == nulltex ? info.detailtex->VMult : info.fogmap->VMult;

	vec4 color = info.editorcolor ? *info.editorcolor : vec4(1.0f);
#ifdef WOT
	FVector FacetN = WoTFacetNormal(info.facet);
#endif

	for (FSavedPoly* Poly = info.facet->Polys; Poly; Poly = Poly->Next)
	{
		auto pts = Poly->Pts;
		uint32_t vcount = Poly->NumPts;
		if (vcount < 3) continue;

		uint32_t icount = (vcount - 2) * 3;
		auto alloc = ReserveVertices(vcount, icount);
		if (alloc.vptr)
		{
			SceneVertex* vptr = alloc.vptr;
			uint32_t* iptr = alloc.iptr;
			uint32_t vpos = alloc.vpos;

			for (uint32_t i = 0; i < vcount; i++)
			{
				FVector point = pts[i]->Point;
				FLOAT u = xaxis | point;
				FLOAT v = yaxis | point;

				vptr->Flags = flags;
				vptr->Position.x = point.X;
				vptr->Position.y = point.Y;
				vptr->Position.z = point.Z;
				vptr->TexCoord.s = (u - UPan) * UMult;
				vptr->TexCoord.t = (v - VPan) * VMult;
				vptr->TexCoord2.s = (u - LMUPan) * LMUMult;
				vptr->TexCoord2.t = (v - LMVPan) * LMVMult;
				vptr->TexCoord3.s = (u - MacroUPan) * MacroUMult;
				vptr->TexCoord3.t = (v - MacroVPan) * MacroVMult;
				vptr->TexCoord4.s = (u - DetailUPan) * DetailUMult;
				vptr->TexCoord4.t = (v - DetailVPan) * DetailVMult;
				vptr->Color = color;
#ifdef WOT
				vptr->Normal = vec4(FacetN.X, FacetN.Y, FacetN.Z, 1.0f);
#endif
				vptr++;
			}

			for (uint32_t i = vpos + 2; i < vpos + vcount; i++)
			{
				*(iptr++) = vpos;
				*(iptr++) = i - 1;
				*(iptr++) = i;
			}

			UseVertices(vcount, icount);
		}
	}
}

#endif

#ifdef WOT
// M3.2: geometric normal of a facet in camera space (Newell's method over its first usable
// polygon), oriented towards the camera at the origin - the engine only submits BSP faces that
// face the viewer, so this is also the lit side.
FVector WoTFacetNormal(const FSurfaceFacet* Facet)
{
	for (FSavedPoly* Poly = Facet->Polys; Poly; Poly = Poly->Next)
	{
		if (Poly->NumPts < 3)
			continue;
		FVector N(0, 0, 0), C(0, 0, 0);
		for (int i = 0; i < Poly->NumPts; i++)
		{
			const FVector& A = Poly->Pts[i]->Point;
			const FVector& B = Poly->Pts[(i + 1) % Poly->NumPts]->Point;
			N.X += (A.Y - B.Y) * (A.Z + B.Z);
			N.Y += (A.Z - B.Z) * (A.X + B.X);
			N.Z += (A.X - B.X) * (A.Y + B.Y);
			C += A;
		}
		if (N.SizeSquared() < 1e-12f)
			continue;
		N = N.SafeNormal();
		if ((N | C) > 0.0f)	// C/NumPts lies on the plane; the camera is at the origin
			N = -N;
		return N;
	}
	return FVector(0, 0, -1);
}

// Tangent frame for a texture mapping u = (XAxis . P), v = (YAxis . P) on a plane with normal N:
// the in-plane gradients are inverted (dual basis) so TU = dP/du and TV = dP/dv also for skewed
// or non-uniformly scaled axes; a mirrored axis simply flips its tangent.
static void WoTTangentFrame(const FVector& XAxis, const FVector& YAxis, const FVector& N, FLOAT USign, FLOAT VSign, FVector& TU, FVector& TV)
{
	FVector GU = XAxis - N * (XAxis | N), GV = YAxis - N * (YAxis | N);
	FLOAT A = GU | GU, B = GU | GV, C = GV | GV, Det = A * C - B * B;
	if (Abs(Det) < 1e-20f)
	{
		TU = GU.SafeNormal();
		TV = (N ^ TU).SafeNormal();
	}
	else
	{
		TU = ((GU * C - GV * B) / Det).SafeNormal();
		TV = ((GV * A - GU * B) / Det).SafeNormal();
	}
	TU *= USign;
	TV *= VSign;
}

void UD3D11RenderDevice::DrawComplexSurfaceFacesNM(FSceneNode* Frame, FSurfaceInfo& Surface, const ComplexSurfaceInfo& info)
{
	LARGE_INTEGER T0, T1, Freq;
	QueryPerformanceCounter(&T0);
	QueryPerformanceFrequency(&Freq);
	const WoTMaterial& M = *info.material;
	uint32_t flags = 128u | ((uint32_t)M.Slot << 8);
	if (info.lightmap != nulltex) flags |= 1;
	if (info.macrotex != nulltex) flags |= 2;
	if (info.detailtex != nulltex && info.fogmap == nulltex) flags |= 4;
	if (info.fogmap != nulltex) flags |= 8;
	if (LightMode == 1) flags |= 64;

	const FCoords& MC = info.facet->MapCoords;
	FVector xaxis = MC.XAxis, yaxis = MC.YAxis;
	float UDot = xaxis | MC.Origin, VDot = yaxis | MC.Origin;
	float LMUPan = UDot + info.lightmap->PanX - 0.5f * info.lightmap->UScale;
	float LMVPan = VDot + info.lightmap->PanY - 0.5f * info.lightmap->VScale;
	float MacroUPan = UDot + info.macrotex->PanX;
	float MacroVPan = VDot + info.macrotex->PanY;
	float DetailUPan = UDot + (info.fogmap == nulltex ? info.detailtex->PanX : info.fogmap->PanX - 0.5f * info.fogmap->UScale);
	float DetailVPan = VDot + (info.fogmap == nulltex ? info.detailtex->PanY : info.fogmap->PanY - 0.5f * info.fogmap->VScale);
	float UMult = info.tex->UMult, VMult = info.tex->VMult;
	float LMUMult = info.lightmap->UMult, LMVMult = info.lightmap->VMult;
	float MacroUMult = info.macrotex->UMult, MacroVMult = info.macrotex->VMult;
	float DetailUMult = info.fogmap == nulltex ? info.detailtex->UMult : info.fogmap->UMult;
	float DetailVMult = info.fogmap == nulltex ? info.detailtex->VMult : info.fogmap->VMult;

	FVector N = WoTFacetNormal(info.facet);
	// Texture mapping of the material: the facet's own axes, or a planar world projection
	// (removes UV discontinuities between facets of a nearly horizontal patch). Lightmap,
	// macro and detail coordinates always keep the facet's axes.
	FVector TexX = xaxis, TexY = yaxis;
	float TexUPan = UDot + info.tex->PanX, TexVPan = VDot + info.tex->PanY;
	bool World = false;
	FVector WorldN = N.TransformVectorBy(Frame->Uncoords);
	if (M.WorldXY && Abs(WorldN.Z) >= M.ProjMinNormalZ && WorldN.X >= M.ProjNormalXMin && WorldN.X <= M.ProjNormalXMax)
	{
		World = true;
		// u = su * Pworld.X + offset; Pworld = Eye + camera-space P mapped by Uncoords, so
		// u = (su * worldX expressed in camera space) . P + su * Eye.X + offset.
		TexX = FVector(M.ProjScaleU, 0, 0).TransformVectorBy(Frame->Coords);
		TexY = FVector(0, M.ProjScaleV, 0).TransformVectorBy(Frame->Coords);
		FVector Eye = FVector(0, 0, 0).TransformPointBy(Frame->Uncoords);	// camera in world space
		TexUPan = -(Eye.X * M.ProjScaleU + M.ProjOffsetU) + info.tex->PanX;
		TexVPan = -(Eye.Y * M.ProjScaleV + M.ProjOffsetV) + info.tex->PanY;
	}
	static int MirrorU = -1;
	if (MirrorU < 0)
	{
		wchar_t B[8] = {};
		MirrorU = GetEnvironmentVariableW(L"WOT_NM_MIRROR_U", B, 8) > 0 ? 1 : 0;	// diagnostic only
	}
	FVector TU, TV;
	WoTTangentFrame(TexX, TexY, N, UMult < 0 ? -1.0f : 1.0f, VMult < 0 ? -1.0f : 1.0f, TU, TV);
	if (MirrorU)
		TU = -TU;
	FVector FixedL = M.ReliefDir.TransformVectorBy(Frame->Coords).SafeNormal();

	// Facet centre and reach for light culling.
	FVector Centre(0, 0, 0);
	int Count = 0;
	for (FSavedPoly* Poly = info.facet->Polys; Poly; Poly = Poly->Next)
		for (int i = 0; i < Poly->NumPts; i++, Count++)
			Centre += Poly->Pts[i]->Point;
	if (Count) Centre /= (FLOAT)Count;
	float Reach2 = 0.0f;
	for (FSavedPoly* Poly = info.facet->Polys; Poly; Poly = Poly->Next)
		for (int i = 0; i < Poly->NumPts; i++)
			Reach2 = Max(Reach2, (Poly->Pts[i]->Point - Centre).SizeSquared());
	float Reach = appSqrt(Reach2);
	// M3.3 A2: the lights that can reach this facet are selected once (sphere test), then each
	// vertex evaluates only those (M3.2 tested every light at every vertex: 1.1 ms for all BSP).
	int Sel[256];	// large enough for every light of a level like Arena_05 (121): no truncation
	int NumSel = 0;
	if (M.ReliefAuto)
	{
		LARGE_INTEGER S0, S1;
		QueryPerformanceCounter(&S0);
		NumSel = WoTSelectLights(Centre, Reach, Sel, 256);
		QueryPerformanceCounter(&S1);
		GWoTLightSelectMs += (S1.QuadPart - S0.QuadPart) * 1000.0 / Freq.QuadPart;
	}

	vec4 color = vec4(1.0f);
	vec4 tu(TU.X, TU.Y, TU.Z, 0.0f), tv(TV.X, TV.Y, TV.Z, 0.0f), nv(N.X, N.Y, N.Z, 1.0f);
	for (FSavedPoly* Poly = info.facet->Polys; Poly; Poly = Poly->Next)
	{
		auto pts = Poly->Pts;
		uint32_t vcount = Poly->NumPts;
		if (vcount < 3) continue;
		uint32_t icount = (vcount - 2) * 3;
		auto alloc = ReserveVertices(vcount, icount);
		if (!alloc.vptr)
			continue;
		SceneVertex* vptr = alloc.vptr;
		uint32_t* iptr = alloc.iptr;
		uint32_t vpos = alloc.vpos;
		for (uint32_t i = 0; i < vcount; i++)
		{
			FVector point = pts[i]->Point;
			FLOAT u = xaxis | point, v = yaxis | point;
			FLOAT tu0 = TexX | point, tv0 = TexY | point;
			vptr->Flags = flags;
			vptr->Position = vec3(point.X, point.Y, point.Z);
			vptr->TexCoord.s = (tu0 - TexUPan) * UMult * (MirrorU ? -1.0f : 1.0f);
			vptr->TexCoord.t = (tv0 - TexVPan) * VMult;
			vptr->TexCoord2.s = (u - LMUPan) * LMUMult;
			vptr->TexCoord2.t = (v - LMVPan) * LMVMult;
			vptr->TexCoord3.s = (u - MacroUPan) * MacroUMult;
			vptr->TexCoord3.t = (v - MacroVPan) * MacroVMult;
			vptr->TexCoord4.s = (u - DetailUPan) * DetailUMult;
			vptr->TexCoord4.t = (v - DetailVPan) * DetailVMult;
			vptr->Color = color;
			vptr->TangentU = tu;
			vptr->TangentV = tv;
			vptr->Normal = nv;
			FVector L(0, 0, 0);
			if (M.ReliefAuto)
				L = WoTDominantLightCached(point, N, Sel, NumSel);
			if (L.SizeSquared() < 1e-8f)
				L = FixedL * (M.ReliefAuto ? M.ReliefFallback : 1.0f);
			vptr->LightDir = vec4(L.X, L.Y, L.Z, 0.0f);
			vptr++;
		}
		for (uint32_t i = vpos + 2; i < vpos + vcount; i++)
		{
			*(iptr++) = vpos;
			*(iptr++) = i - 1;
			*(iptr++) = i;
		}
		UseVertices(vcount, icount);
		GWoTNMVertices += vcount;
	}
	GWoTNMFacets++;
	QueryPerformanceCounter(&T1);
	GWoTNMCpuMs += (T1.QuadPart - T0.QuadPart) * 1000.0 / Freq.QuadPart;
	// Up to 40 distinct facets: world-space frame for the tangent/orientation audit.
	static auto* Seen = new std::set<long long>();	// never freed: engine allocator
	if (Seen->size() < 40)
	{
		FVector WC = Centre.TransformPointBy(Frame->Uncoords);
		long long Key = ((long long)appRound(WC.X / 4) * 73856093LL) ^ ((long long)appRound(WC.Y / 4) * 19349663LL)
			^ ((long long)appRound(WC.Z / 4) * 83492791LL);
		if (Seen->insert(Key).second)
		{
			FVector WN = N.TransformVectorBy(Frame->Uncoords), WU = TU.TransformVectorBy(Frame->Uncoords), WV = TV.TransformVectorBy(Frame->Uncoords);
			// texel coordinates of the centre under the facet's ORIGINAL mapping (calibrates WorldXY offsets)
			FLOAT U0 = (xaxis | Centre) - (UDot + info.tex->PanX), V0 = (yaxis | Centre) - (VDot + info.tex->PanY);
			debugf(TEXT("WOTD3D11: NM facet %s centre=(%.1f %.1f %.1f) normal=(%.3f %.3f %.3f) T=(%.3f %.3f %.3f) B=(%.3f %.3f %.3f) handed=%.2f projection=%s mirror=%d texel=(%.2f %.2f) scale=(%.4f %.4f)"),
				M.Key.c_str(), WC.X, WC.Y, WC.Z, WN.X, WN.Y, WN.Z, WU.X, WU.Y, WU.Z, WV.X, WV.Y, WV.Z, (WU ^ WV) | WN,
				World ? L"worldxy" : L"texture", MirrorU, U0, V0, xaxis.Size(), yaxis.Size());
		}
	}
}
#endif

#ifdef WOT
// M3.3 B2/B3: extra lighting for lit meshes (vertex-animated actors, props). The engine's vertex
// light (P->Light) is kept; the shader ADDS the optional moonlight with the same formula and the
// same per-pixel shadow map as on BSP (colour * max(0, N.L) * shadow), so characters and the
// world share one moon. Here: per-vertex normals and the flags that enable it.
// Vertex normals come from the engine (FTransSample::Normal, camera space); clipped vertices
// may carry none (the engine's interpolation skips them), then the polygon normal is used.
// With a mesh material (MeshNormalMapping prototype) the vertices also get a per-triangle
// tangent frame from positions and UVs and the dominant level-light direction.
void UD3D11RenderDevice::WoTMeshLighting(FSceneNode* Frame, FTransTexture** Pts, int NumPts, DWORD PolyFlags, SceneVertex* V, WoTMaterial* MeshMat)
{
	static int Debug = -1;
	if (Debug < 0)
	{
		wchar_t B[8] = {};
		Debug = GetEnvironmentVariableW(L"WOT_NM_DEBUG", B, 8) ? _wtoi(B) : 0;
	}
	const WoTMoonSettings& Moon = WoTMoon();
	bool Lit = (PolyFlags & (PF_Translucent | PF_Modulated | PF_Unlit)) == 0;
	bool MoonOn = Lit && Moon.On && Moon.Meshes;
	bool SpellOn = Lit && (WoTSpellLightsActive() || WoTAOActive());	// M4.2/M4.3: spell lights and AO need the lit-mesh path
	if (!MoonOn && !MeshMat && !SpellOn && !(Lit && (Debug == 4 || Debug == 5)))
		return;
	// CPU cost is sampled on every 32nd polygon (timing every call would cost as much as the work)
	static unsigned Calls = 0;
	const bool Timed = (++Calls & 31) == 0;
	LARGE_INTEGER T0, T1, Freq;
	if (Timed)
		QueryPerformanceCounter(&T0);
	FVector A = Pts[0]->Point, B = Pts[1]->Point, C = Pts[2]->Point;
	FVector Fn = ((B - A) ^ (C - A)).SafeNormal();
	FVector Centre(0, 0, 0);
	for (int i = 0; i < NumPts; i++)
		Centre += Pts[i]->Point;
	Centre /= (FLOAT)NumPts;
	if ((Fn | Centre) > 0.0f)	// towards the viewer (camera at the origin)
		Fn = -Fn;
	uint32_t ExtraFlags = 65536;	// vertex normal valid: the shader adds the moonlight (with its shadow)
	if (!MoonOn)
		ExtraFlags |= 131072;	// ... except when the moon is off for meshes (debug views only)
	FVector TU(0, 0, 0), TV(0, 0, 0);
	int Sel[256];
	int NumSel = 0;
	FVector FixedL(0, 0, 0);
	if (MeshMat)
	{
		FLOAT du1 = Pts[1]->U - Pts[0]->U, dv1 = Pts[1]->V - Pts[0]->V;
		FLOAT du2 = Pts[2]->U - Pts[0]->U, dv2 = Pts[2]->V - Pts[0]->V;
		FLOAT R = du1 * dv2 - du2 * dv1;
		if (Abs(R) > 1e-6f)
		{
			FVector dP1 = B - A, dP2 = C - A;
			TU = (dP1 * dv2 - dP2 * dv1) / R;
			TV = (dP2 * du1 - dP1 * du2) / R;
			ExtraFlags |= 128u | 32768u | ((uint32_t)MeshMat->Slot << 8);
			float Reach = 0.0f;
			for (int i = 0; i < NumPts; i++)
				Reach = Max(Reach, (Pts[i]->Point - Centre).Size());
			if (MeshMat->ReliefAuto)
				NumSel = WoTSelectLights(Centre, Reach, Sel, 256);
			FixedL = MeshMat->ReliefDir.TransformVectorBy(Frame->Coords).SafeNormal();
			GWoTNMMeshPolys++;
		}
	}
	for (int i = 0; i < NumPts; i++, V++)
	{
		FTransTexture* P = Pts[i];
		FVector N(P->Normal.X, P->Normal.Y, P->Normal.Z);
		float Len2 = N.SizeSquared();
		if (Len2 < 0.5f || Len2 > 1.5f || (N | Fn) < -0.2f)
			N = Fn;
		else
			N *= 1.0f / appSqrt(Len2);
		V->Normal = vec4(N.X, N.Y, N.Z, 1.0f);
		V->Flags |= ExtraFlags;
		if (ExtraFlags & 128u)
		{
			FVector T = (TU - N * (N | TU)).SafeNormal();
			FVector Bt = N ^ T;
			if ((Bt | TV) < 0.0f)
				Bt = -Bt;	// mirrored UVs: keep the handedness of this triangle
			V->TangentU = vec4(T.X, T.Y, T.Z, 0.0f);
			V->TangentV = vec4(Bt.X, Bt.Y, Bt.Z, 0.0f);
			FVector Ld(0, 0, 0);
			if (MeshMat->ReliefAuto)
				Ld = WoTDominantLight(P->Point, N, Sel, NumSel);
			if (Ld.SizeSquared() < 1e-8f)
				Ld = FixedL * (MeshMat->ReliefAuto ? MeshMat->ReliefFallback : 1.0f);
			V->LightDir = vec4(Ld.X, Ld.Y, Ld.Z, 0.0f);
		}
	}
	if (Timed)
	{
		QueryPerformanceCounter(&T1);
		QueryPerformanceFrequency(&Freq);
		GWoTMeshLightMs += 32.0 * (T1.QuadPart - T0.QuadPart) * 1000.0 / Freq.QuadPart;
	}
}
#endif

void UD3D11RenderDevice::DrawGouraudPolygon(FSceneNode* Frame, FTextureInfo& Info, FTransTexture** Pts, int NumPts, DWORD PolyFlags, FSpanBuffer* Span)
{
	WOT_TRACE("gouraud", Frame, Span, 0.0f, PolyFlags);
#ifdef WOT
	GWoTStats.OnDraw(1, PolyFlags);
#endif
	guardSlow(UD3D11RenderDevice::DrawGouraudPolygon);

	if (NumPts < 3) return; // This can apparently happen!!
#ifdef WOT
	WoTEnsureFrame(Frame);	// M4.5 A3
#endif

	Timers.DrawGouraudPolygon.Clock();
	ActiveTimer = &Timers.DrawGouraudPolygon;

	PolyFlags = ApplyPrecedenceRules(PolyFlags);

	CachedTexture* tex = Textures->GetTexture(&Info, !!(PolyFlags & PF_Masked));
#ifdef WOT
	// M3.2: the WOT_HD_LOCATE locator also reports mesh (Gouraud) polygons using the texture.
	static wchar_t GLocate[512] = {};
	static bool GLocateRead = false;
	if (!GLocateRead)
	{
		GetEnvironmentVariableW(L"WOT_HD_LOCATE", GLocate, 512);
		GLocateRead = true;
	}
	static auto* GSeen = new std::set<long long>();	// never freed: engine allocator
	if (GLocate[0] && GSeen->size() < 200 && Info.Texture && appStricmp(GLocate, Info.Texture->GetPathName()) == 0)
	{
		FVector C(0, 0, 0);
		for (int i = 0; i < NumPts; i++)
			C += Pts[i]->Point;
		C /= (FLOAT)NumPts;
		FVector W = C.TransformPointBy(Frame->Uncoords);
		FVector N = ((Pts[1]->Point - Pts[0]->Point) ^ (Pts[2]->Point - Pts[0]->Point)).SafeNormal().TransformVectorBy(Frame->Uncoords);
		long long Key = ((long long)appRound(W.X / 8) * 73856093LL) ^ ((long long)appRound(W.Y / 8) * 19349663LL) ^ ((long long)appRound(W.Z / 8) * 83492791LL);
		if (GSeen->insert(Key).second)
			debugf(TEXT("WOTD3D11: located-gouraud %s world=(%.1f %.1f %.1f) normal=(%.3f %.3f %.3f) pts=%d polyflags=%08x uv0=(%.1f %.1f)"),
				GLocate, W.X, W.Y, W.Z, N.X, N.Y, N.Z, NumPts, PolyFlags, Pts[0]->U, Pts[0]->V);
	}
#endif

#ifdef WOT
	// M3.3 B3 prototype: a material descriptor on a mesh skin (MeshNormalMapping=True only).
	WoTMaterial* MeshMat = nullptr;
	if (NormalMapping && MeshNormalMapping && Info.Texture && (PolyFlags & (PF_Translucent | PF_Modulated | PF_Unlit)) == 0)
	{
		MeshMat = WoTMaterialFor(Info.Texture);
		if (MeshMat && (MeshMat->Key == L"@all" || !WoTMaterialEnsureLoaded(this, *MeshMat, nulltex)))
			MeshMat = nullptr;
	}
	{
		// WOT_LIST_TEXTURES=1 also lists mesh skins once (engine paths only)
		static int ListMesh = -1;
		if (ListMesh < 0)
		{
			wchar_t B[8] = {};
			ListMesh = GetEnvironmentVariableW(L"WOT_LIST_TEXTURES", B, 8) ? 1 : 0;
		}
		static auto* ListedMesh = new std::set<UTexture*>();	// never freed: engine allocator
		if (ListMesh && Info.Texture && ListedMesh->size() < 1000 && ListedMesh->insert(Info.Texture).second)
			debugf(TEXT("WOTD3D11: texture-used gouraud %s %dx%d polyflags=%08x"), Info.Texture->GetPathName(), Info.USize, Info.VSize, PolyFlags);
	}
	SetPipeline(PolyFlags);
	if (MeshMat)
		SetDescriptorSet(PolyFlags, tex, false, WoTMaterialNormal(MeshMat), WoTMaterialRoughness(MeshMat));
	else
		SetDescriptorSet(PolyFlags, tex);
#else
	SetPipeline(PolyFlags);
	SetDescriptorSet(PolyFlags, tex);
#endif

	float UMult = tex->UMult;
	float VMult = tex->VMult;

	int flags = (PolyFlags & (PF_RenderFog | PF_Translucent | PF_Modulated)) == PF_RenderFog ? 16 : 0;
	if ((PolyFlags & (PF_Translucent | PF_Modulated)) == 0 && LightMode == 2) flags |= 32;

#ifdef USE_SSE2
	__m128 mflags = _mm_castsi128_ps(_mm_cvtsi32_si128(flags));
	__m128 maskClearW = _mm_castsi128_ps(_mm_setr_epi32(0xffffffff, 0xffffffff, 0xffffffff, 0));
#endif

	auto alloc = ReserveVertices(NumPts, (NumPts - 2) * 3);
	if (alloc.vptr)
	{
		SceneVertex* vptr = alloc.vptr;
		uint32_t* iptr = alloc.iptr;
		uint32_t vpos = alloc.vpos;

#ifdef USE_SSE2
		if (PolyFlags & PF_Modulated)
		{
			SceneVertex* vertex = vptr;
			__m128 color = _mm_set_ps1(1.0f);
			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = Pts[i];

				__m128 point = _mm_and_ps(_mm_loadu_ps((float*)&P->Point), maskClearW);
				__m128 fog = _mm_loadu_ps((float*)&P->Fog);
				__m128 pos = _mm_or_ps(_mm_shuffle_ps(point, point, _MM_SHUFFLE(2, 1, 0, 3)), mflags);
				__m128 uvzero = _mm_setr_ps(P->U * UMult, P->V * VMult, 0.0f, 0.0f);
				__m128 uv0 = _mm_shuffle_ps(uvzero, fog, _MM_SHUFFLE(1, 0, 1, 0));
				__m128 uv1 = _mm_shuffle_ps(fog, uvzero, _MM_SHUFFLE(1, 0, 1, 0));

				_mm_store_ps((float*)vertex, pos);
				_mm_store_ps((float*)vertex + 4, uv0);
				_mm_store_ps((float*)vertex + 8, uv1);
				_mm_store_ps((float*)vertex + 12, color);
				vertex++;
			}
		}
		else
		{
			SceneVertex* vertex = vptr;
			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = Pts[i];

				__m128 point = _mm_and_ps(_mm_loadu_ps((float*)&P->Point), maskClearW);
				__m128 fog = _mm_loadu_ps((float*)&P->Fog);
				__m128 pos = _mm_or_ps(_mm_shuffle_ps(point, point, _MM_SHUFFLE(2, 1, 0, 3)), mflags);
				__m128 uvzero = _mm_setr_ps(P->U * UMult, P->V * VMult, 0.0f, 0.0f);
				__m128 uv0 = _mm_shuffle_ps(uvzero, fog, _MM_SHUFFLE(1, 0, 1, 0));
				__m128 uv1 = _mm_shuffle_ps(fog, uvzero, _MM_SHUFFLE(1, 0, 1, 0));
				__m128 color = _mm_and_ps(_mm_loadu_ps((float*)&P->Light), maskClearW);
				color = _mm_or_ps(color, _mm_setr_ps(0.0f, 0.0f, 0.0f, 1.0f));

				_mm_store_ps((float*)vertex, pos);
				_mm_store_ps((float*)vertex + 4, uv0);
				_mm_store_ps((float*)vertex + 8, uv1);
				_mm_store_ps((float*)vertex + 12, color);
				vertex++;
			}
		}
#else
		if (PolyFlags & PF_Modulated)
		{
			SceneVertex* vertex = vptr;

			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = Pts[i];
				vertex->Flags = flags;
				vertex->Position.x = P->Point.X;
				vertex->Position.y = P->Point.Y;
				vertex->Position.z = P->Point.Z;
				vertex->TexCoord.s = P->U * UMult;
				vertex->TexCoord.t = P->V * VMult;
				vertex->TexCoord2.s = P->Fog.X;
				vertex->TexCoord2.t = P->Fog.Y;
				vertex->TexCoord3.s = P->Fog.Z;
				vertex->TexCoord3.t = P->Fog.W;
				vertex->TexCoord4.s = 0.0f;
				vertex->TexCoord4.t = 0.0f;
				vertex->Color.r = 1.0f;
				vertex->Color.g = 1.0f;
				vertex->Color.b = 1.0f;
				vertex->Color.a = 1.0f;
				vertex++;
			}
		}
		else
		{
			SceneVertex* vertex = vptr;
			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = Pts[i];
				vertex->Flags = flags;
				vertex->Position.x = P->Point.X;
				vertex->Position.y = P->Point.Y;
				vertex->Position.z = P->Point.Z;
				vertex->TexCoord.s = P->U * UMult;
				vertex->TexCoord.t = P->V * VMult;
				vertex->TexCoord2.s = P->Fog.X;
				vertex->TexCoord2.t = P->Fog.Y;
				vertex->TexCoord3.s = P->Fog.Z;
				vertex->TexCoord3.t = P->Fog.W;
				vertex->TexCoord4.s = 0.0f;
				vertex->TexCoord4.t = 0.0f;
				vertex->Color.r = P->Light.X;
				vertex->Color.g = P->Light.Y;
				vertex->Color.b = P->Light.Z;
				vertex->Color.a = 1.0f;
				vertex++;
			}
		}
#endif

#ifdef WOT
		WoTMeshLighting(Frame, Pts, NumPts, PolyFlags, vptr, MeshMat);
		if ((SpellShadow.MaxLights > 0 && WoTSpellLightsActive()) || (CharacterShadows && WoTMoon().On && WoTMoon().Shadows))
			WoTSpellShadowCollectMesh(Frame, Pts, NumPts, PolyFlags);	// M4.2/M4.3: casters for next frame's shadow maps
#endif

		uint32_t vstart = vpos;
		uint32_t vcount = NumPts;
		for (uint32_t i = vstart + 2; i < vstart + vcount; i++)
		{
			*(iptr++) = vstart;
			*(iptr++) = i - 1;
			*(iptr++) = i;
		}

		UseVertices(NumPts, (NumPts - 2) * 3);
	}

	Stats.GouraudPolygons++;
	Timers.DrawGouraudPolygon.Unclock();
	ActiveTimer = nullptr;

	unguardSlow;
}

#if defined(OLDUNREAL469SDK)

static void EnviroMap(const FSceneNode* Frame, FTransTexture& P, FLOAT UScale, FLOAT VScale)
{
	FVector T = P.Point.UnsafeNormal().MirrorByVector(P.Normal).TransformVectorBy(Frame->Uncoords);
	P.U = (T.X + 1.0f) * 0.5f * 256.0f * UScale;
	P.V = (T.Y + 1.0f) * 0.5f * 256.0f * VScale;
}

void UD3D11RenderDevice::DrawGouraudTriangles(const FSceneNode* Frame, const FTextureInfo& Info, FTransTexture* const Pts, INT NumPts, DWORD PolyFlags, DWORD DataFlags, FSpanBuffer* Span)
{
	WOT_TRACE("triangles", Frame, Span, 0.0f, PolyFlags);
	guardSlow(UD3D11RenderDevice::DrawGouraudTriangles);

	if (NumPts < 3) return; // This can apparently happen!!
#ifdef WOT
	WoTEnsureFrame(Frame);	// M4.5 A3
#endif

	Timers.DrawGouraudTriangles.Clock();
	ActiveTimer = &Timers.DrawGouraudTriangles;

	PolyFlags = ApplyPrecedenceRules(PolyFlags);

	if (PolyFlags & PF_Environment)
	{
		FLOAT UScale = Info.UScale * Info.USize * (1.0f / 256.0f);
		FLOAT VScale = Info.VScale * Info.VSize * (1.0f / 256.0f);

		for (INT i = 0; i < NumPts; i++)
			::EnviroMap(Frame, Pts[i], UScale, VScale);
	}

	CachedTexture* tex = Textures->GetTexture(const_cast<FTextureInfo*>(&Info), !!(PolyFlags & PF_Masked));

	SetPipeline(PolyFlags);
	SetDescriptorSet(PolyFlags, tex);

	float UMult = tex->UMult;
	float VMult = tex->VMult;
	int flags = (PolyFlags & (PF_RenderFog | PF_Translucent | PF_Modulated)) == PF_RenderFog ? 16 : 0;
	if ((PolyFlags & (PF_Translucent | PF_Modulated)) == 0 && LightMode == 2) flags |= 32;

#ifdef USE_SSE2
	__m128 mflags = _mm_castsi128_ps(_mm_cvtsi32_si128(flags));
	__m128 maskClearW = _mm_castsi128_ps(_mm_setr_epi32(0xffffffff, 0xffffffff, 0xffffffff, 0));
#endif

	auto alloc = ReserveVertices(NumPts, (NumPts - 2) * 3);
	if (alloc.vptr)
	{
		SceneVertex* vptr = alloc.vptr;
		uint32_t* iptr = alloc.iptr;
		uint32_t vpos = alloc.vpos;

#ifdef USE_SSE2
		if (PolyFlags & PF_Modulated)
		{
			SceneVertex* vertex = vptr;
			__m128 color = _mm_set_ps1(1.0f);
			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = &Pts[i];

				__m128 point = _mm_and_ps(_mm_loadu_ps((float*)&P->Point), maskClearW);
				__m128 fog = _mm_loadu_ps((float*)&P->Fog);
				__m128 pos = _mm_or_ps(_mm_shuffle_ps(point, point, _MM_SHUFFLE(2, 1, 0, 3)), mflags);
				__m128 uvzero = _mm_setr_ps(P->U * UMult, P->V * VMult, 0.0f, 0.0f);
				__m128 uv0 = _mm_shuffle_ps(uvzero, fog, _MM_SHUFFLE(1, 0, 1, 0));
				__m128 uv1 = _mm_shuffle_ps(fog, uvzero, _MM_SHUFFLE(1, 0, 1, 0));

				_mm_store_ps((float*)vertex, pos);
				_mm_store_ps((float*)vertex + 4, uv0);
				_mm_store_ps((float*)vertex + 8, uv1);
				_mm_store_ps((float*)vertex + 12, color);
				vertex++;
			}
		}
		else
		{
			SceneVertex* vertex = vptr;
			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = &Pts[i];

				__m128 point = _mm_and_ps(_mm_loadu_ps((float*)&P->Point), maskClearW);
				__m128 fog = _mm_loadu_ps((float*)&P->Fog);
				__m128 pos = _mm_or_ps(_mm_shuffle_ps(point, point, _MM_SHUFFLE(2, 1, 0, 3)), mflags);
				__m128 uvzero = _mm_setr_ps(P->U * UMult, P->V * VMult, 0.0f, 0.0f);
				__m128 uv0 = _mm_shuffle_ps(uvzero, fog, _MM_SHUFFLE(1, 0, 1, 0));
				__m128 uv1 = _mm_shuffle_ps(fog, uvzero, _MM_SHUFFLE(1, 0, 1, 0));
				__m128 color = _mm_and_ps(_mm_loadu_ps((float*)&P->Light), maskClearW);
				color = _mm_or_ps(color, _mm_setr_ps(0.0f, 0.0f, 0.0f, 1.0f));

				_mm_store_ps((float*)vertex, pos);
				_mm_store_ps((float*)vertex + 4, uv0);
				_mm_store_ps((float*)vertex + 8, uv1);
				_mm_store_ps((float*)vertex + 12, color);
				vertex++;
			}
		}
#else
		if (PolyFlags & PF_Modulated)
		{
			SceneVertex* vertex = vptr;
			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = &Pts[i];
				vertex->Flags = flags;
				vertex->Position.x = P->Point.X;
				vertex->Position.y = P->Point.Y;
				vertex->Position.z = P->Point.Z;
				vertex->TexCoord.s = P->U * UMult;
				vertex->TexCoord.t = P->V * VMult;
				vertex->TexCoord2.s = P->Fog.X;
				vertex->TexCoord2.t = P->Fog.Y;
				vertex->TexCoord3.s = P->Fog.Z;
				vertex->TexCoord3.t = P->Fog.W;
				vertex->TexCoord4.s = 0.0f;
				vertex->TexCoord4.t = 0.0f;
				vertex->Color.r = 1.0f;
				vertex->Color.g = 1.0f;
				vertex->Color.b = 1.0f;
				vertex->Color.a = 1.0f;
				vertex++;
			}
		}
		else
		{
			SceneVertex* vertex = vptr;
			for (INT i = 0; i < NumPts; i++)
			{
				FTransTexture* P = &Pts[i];
				vertex->Flags = flags;
				vertex->Position.x = P->Point.X;
				vertex->Position.y = P->Point.Y;
				vertex->Position.z = P->Point.Z;
				vertex->TexCoord.s = P->U * UMult;
				vertex->TexCoord.t = P->V * VMult;
				vertex->TexCoord2.s = P->Fog.X;
				vertex->TexCoord2.t = P->Fog.Y;
				vertex->TexCoord3.s = P->Fog.Z;
				vertex->TexCoord3.t = P->Fog.W;
				vertex->TexCoord4.s = 0.0f;
				vertex->TexCoord4.t = 0.0f;
				vertex->Color.r = P->Light.X;
				vertex->Color.g = P->Light.Y;
				vertex->Color.b = P->Light.Z;
				vertex->Color.a = 1.0f;
				vertex++;
			}
		}
#endif

		bool mirror = (Frame->Mirror == -1.0);

		size_t vstart = vpos;
		size_t vcount = NumPts;
		size_t icount = 0;

		if (PolyFlags & PF_TwoSided)
		{
			for (uint32_t i = 2; i < vcount; i += 3)
			{
				// If outcoded, skip it.
				if (Pts[i - 2].Flags & Pts[i - 1].Flags & Pts[i].Flags)
					continue;

				*(iptr++) = vstart + i;
				*(iptr++) = vstart + i - 1;
				*(iptr++) = vstart + i - 2;
				icount += 3;
			}
		}
		else
		{
			for (uint32_t i = 2; i < vcount; i += 3)
			{
				// If outcoded, skip it.
				if (Pts[i - 2].Flags & Pts[i - 1].Flags & Pts[i].Flags)
					continue;

				bool backface = FTriple(Pts[i - 2].Point, Pts[i - 1].Point, Pts[i].Point) <= 0.0;
				if (mirror == backface)
				{
					*(iptr++) = vstart + i - 2;
					*(iptr++) = vstart + i - 1;
					*(iptr++) = vstart + i;
					icount += 3;
				}
			}
		}

		UseVertices(vcount, icount);
	}

	Stats.GouraudPolygons++;
	Timers.DrawGouraudTriangles.Unclock();
	ActiveTimer = nullptr;

	unguardSlow;
}

#endif

#if defined(OLDUNREAL469SDK)

void UD3D11RenderDevice::DrawTileList(const FSceneNode* Frame, const FTextureInfo& Info, const FTileRect* Tiles, INT NumTiles, FSpanBuffer* Span, FLOAT Z, FPlane Color, FPlane Fog, DWORD PolyFlags)
{
	guardSlow(UD3D11RenderDevice::DrawTileList);

	Timers.DrawTile.Clock();
	ActiveTimer = &Timers.DrawTile;

	// stijn: fix for invisible actor icons in ortho viewports
	if (GIsEditor && Frame->Viewport->Actor && (WOT_ISORTHO(Frame->Viewport) || Abs(Z) <= SMALL_NUMBER))
	{
		Z = 1.f;
	}

	PolyFlags = ApplyPrecedenceRules(PolyFlags);

	CachedTexture* tex = Textures->GetTexture(const_cast<FTextureInfo*>(&Info), !!(PolyFlags & PF_Masked));
	float UMult = tex->UMult;
	float VMult = tex->VMult;
	int curclampmode = -1;

	SetPipeline(PolyFlags);

	float r, g, b, a;
	if (PolyFlags & PF_Modulated)
	{
		r = 1.0f;
		g = 1.0f;
		b = 1.0f;
	}
	else
	{
		r = Color.X;
		g = Color.Y;
		b = Color.Z;
	}
	a = 1.0f;

	float rfx2z = RFX2 * Z;
	float rfy2z = RFY2 * Z;

	for (INT i = 0; i < NumTiles; i++)
	{
		auto alloc = ReserveVertices(4, 6);
		if (!alloc.vptr)
			break;

		SceneVertex* vptr = alloc.vptr;
		uint32_t* iptr = alloc.iptr;
		uint32_t vpos = alloc.vpos;

		FLOAT X = Tiles[i].X;
		FLOAT Y = Tiles[i].Y;
		FLOAT XL = Tiles[i].XL;
		FLOAT YL = Tiles[i].YL;
		FLOAT U = Tiles[i].U;
		FLOAT V = Tiles[i].V;
		FLOAT UL = Tiles[i].UL;
		FLOAT VL = Tiles[i].VL;

		float u0 = U * UMult;
		float v0 = V * VMult;
		float u1 = (U + UL) * UMult;
		float v1 = (V + VL) * VMult;
		int clamp = (u0 >= 0.0f && u1 <= 1.00001f && v0 >= 0.0f && v1 <= 1.00001f);
		if (clamp != curclampmode)
		{
			SetDescriptorSet(PolyFlags, tex, clamp);
			curclampmode = clamp;
		}

		if (SceneBuffers.Multisample > 1)
		{
			XL = std::floor(X + XL + 0.5f);
			YL = std::floor(Y + YL + 0.5f);
			X = std::floor(X + 0.5f);
			Y = std::floor(Y + 0.5f);
			XL = XL - X;
			YL = YL - Y;
		}

		X -= Frame->FX2;
		Y -= Frame->FY2;
		XL += X;
		YL += Y;
		U *= UMult;
		UL = U + UL * UMult;
		V *= VMult;
		VL = V + VL * VMult;

		vptr[0].Flags = 0;
		vptr[0].Position.x = rfx2z * X;
		vptr[0].Position.y = rfy2z * Y;
		vptr[0].Position.z = Z;
		vptr[0].TexCoord.s = U;
		vptr[0].TexCoord.t = V;
		vptr[0].TexCoord2.s = 0.0f;
		vptr[0].TexCoord2.t = 0.0f;
		vptr[0].TexCoord3.s = 0.0f;
		vptr[0].TexCoord3.t = 0.0f;
		vptr[0].TexCoord4.s = 0.0f;
		vptr[0].TexCoord4.t = 0.0f;
		vptr[0].Color.r = r;
		vptr[0].Color.g = g;
		vptr[0].Color.b = b;
		vptr[0].Color.a = a;

		vptr[1].Flags = 0;
		vptr[1].Position.x = rfx2z * XL;
		vptr[1].Position.y = rfy2z * Y;
		vptr[1].Position.z = Z;
		vptr[1].TexCoord.s = UL;
		vptr[1].TexCoord.t = V;
		vptr[1].TexCoord2.s = 0.0f;
		vptr[1].TexCoord2.t = 0.0f;
		vptr[1].TexCoord3.s = 0.0f;
		vptr[1].TexCoord3.t = 0.0f;
		vptr[1].TexCoord4.s = 0.0f;
		vptr[1].TexCoord4.t = 0.0f;
		vptr[1].Color.r = r;
		vptr[1].Color.g = g;
		vptr[1].Color.b = b;
		vptr[1].Color.a = a;

		vptr[2].Flags = 0;
		vptr[2].Position.x = rfx2z * XL;
		vptr[2].Position.y = rfy2z * YL;
		vptr[2].Position.z = Z;
		vptr[2].TexCoord.s = UL;
		vptr[2].TexCoord.t = VL;
		vptr[2].TexCoord2.s = 0.0f;
		vptr[2].TexCoord2.t = 0.0f;
		vptr[2].TexCoord3.s = 0.0f;
		vptr[2].TexCoord3.t = 0.0f;
		vptr[2].TexCoord4.s = 0.0f;
		vptr[2].TexCoord4.t = 0.0f;
		vptr[2].Color.r = r;
		vptr[2].Color.g = g;
		vptr[2].Color.b = b;
		vptr[2].Color.a = a;

		vptr[3].Flags = 0;
		vptr[3].Position.x = rfx2z * X;
		vptr[3].Position.y = rfy2z * YL;
		vptr[3].Position.z = Z;
		vptr[3].TexCoord.s = U;
		vptr[3].TexCoord.t = VL;
		vptr[3].TexCoord2.s = 0.0f;
		vptr[3].TexCoord2.t = 0.0f;
		vptr[3].TexCoord3.s = 0.0f;
		vptr[3].TexCoord3.t = 0.0f;
		vptr[3].TexCoord4.s = 0.0f;
		vptr[3].TexCoord4.t = 0.0f;
		vptr[3].Color.r = r;
		vptr[3].Color.g = g;
		vptr[3].Color.b = b;
		vptr[3].Color.a = a;

		iptr[0] = vpos;
		iptr[1] = vpos + 1;
		iptr[2] = vpos + 2;
		iptr[3] = vpos;
		iptr[4] = vpos + 2;
		iptr[5] = vpos + 3;

		UseVertices(4, 6);
	}

	Stats.Tiles++;
	Timers.DrawTile.Unclock();
	ActiveTimer = nullptr;

	unguardSlow;
}

#endif

void UD3D11RenderDevice::DrawTile(FSceneNode* Frame, FTextureInfo& Info, FLOAT X, FLOAT Y, FLOAT XL, FLOAT YL, FLOAT U, FLOAT V, FLOAT UL, FLOAT VL, class FSpanBuffer* Span, FLOAT Z, FPlane Color, FPlane Fog, DWORD PolyFlags)
{
	WOT_TRACE("tile", Frame, Span, Z, PolyFlags);
#ifdef WOT
	// M4.6: the first canvas tile (no span buffer, Z 1) ends the 3D view: the woven strands go in now
	if (!StrandPass.Drawn && StrandPass.ViewValid && !Span && Z == 1.0f)
		WoTStrandsDraw();
	DWORD SoftFlag = (SoftParticles && Span && (PolyFlags & (PF_Translucent | PF_Modulated)) && !GWoTLookOriginal) ? 262144u : 0u;
#endif
#ifdef WOT
	GWoTStats.OnDraw(2, PolyFlags);
#endif
	guardSlow(UD3D11RenderDevice::DrawTile);

	Timers.DrawTile.Clock();
	ActiveTimer = &Timers.DrawTile;

	// stijn: fix for invisible actor icons in ortho viewports
	if (GIsEditor && Frame->Viewport->Actor && (WOT_ISORTHO(Frame->Viewport) || Abs(Z) <= SMALL_NUMBER))
	{
		Z = 1.f;
	}

	PolyFlags = ApplyPrecedenceRules(PolyFlags);

	CachedTexture* tex = Textures->GetTexture(&Info, !!(PolyFlags & PF_Masked));
#ifdef WOT
	WoTTraceMod(TEXT("tile"), Info, PolyFlags, SoftFlag | (Span ? 1u : 0u));
#endif
	float UMult = tex->UMult;
	float VMult = tex->VMult;
	float u0 = U * UMult;
	float v0 = V * VMult;
	float u1 = (U + UL) * UMult;
	float v1 = (V + VL) * VMult;
	bool clamp = (u0 >= 0.0f && u1 <= 1.00001f && v0 >= 0.0f && v1 <= 1.00001f);

	SetPipeline(PolyFlags);
	SetDescriptorSet(PolyFlags, tex, clamp);

	if (SceneBuffers.Multisample > 1)
	{
		XL = std::floor(X + XL + 0.5f);
		YL = std::floor(Y + YL + 0.5f);
		X = std::floor(X + 0.5f);
		Y = std::floor(Y + 0.5f);
		XL = XL - X;
		YL = YL - Y;
	}

	auto alloc = ReserveVertices(4, 6);
	if (alloc.vptr)
	{
		SceneVertex* vptr = alloc.vptr;
		uint32_t* iptr = alloc.iptr;
		uint32_t vpos = alloc.vpos;

		float r, g, b, a;
		if (PolyFlags & PF_Modulated)
		{
			r = 1.0f;
			g = 1.0f;
			b = 1.0f;
		}
		else
		{
			r = Color.X;
			g = Color.Y;
			b = Color.Z;
		}
		a = 1.0f;

		float rfx2z = RFX2 * Z;
		float rfy2z = RFY2 * Z;
#ifdef WOT
		// M4.6: soft-particle distance from the sprite's own world size (small stones and sparks keep their edges)
		float SoftDist = SoftFlag ? Clamp(0.25f * XL * rfx2z, 3.0f, Max(SoftParticleDistance, 3.0f)) : 0.0f;
#endif
		X -= Frame->FX2;
		Y -= Frame->FY2;
		XL += X;
		YL += Y;
		U *= UMult;
		UL = U + UL * UMult;
		V *= VMult;
		VL = V + VL * VMult;

#ifdef WOT
		vptr[0].Flags = SoftFlag;		// M4.6 soft particles
#else
		vptr[0].Flags = 0;
#endif
		vptr[0].Position.x = rfx2z * X;
		vptr[0].Position.y = rfy2z * Y;
		vptr[0].Position.z = Z;
		vptr[0].TexCoord.s = U;
		vptr[0].TexCoord.t = V;
#ifdef WOT
		vptr[0].TexCoord2.s = SoftDist;	// M4.6: this sprite's soft-particle distance
#else
		vptr[0].TexCoord2.s = 0.0f;
#endif
		vptr[0].TexCoord2.t = 0.0f;
		vptr[0].TexCoord3.s = 0.0f;
		vptr[0].TexCoord3.t = 0.0f;
		vptr[0].TexCoord4.s = 0.0f;
		vptr[0].TexCoord4.t = 0.0f;
		vptr[0].Color.r = r;
		vptr[0].Color.g = g;
		vptr[0].Color.b = b;
		vptr[0].Color.a = a;

#ifdef WOT
		vptr[1].Flags = SoftFlag;		// M4.6 soft particles
#else
		vptr[1].Flags = 0;
#endif
		vptr[1].Position.x = rfx2z * XL;
		vptr[1].Position.y = rfy2z * Y;
		vptr[1].Position.z = Z;
		vptr[1].TexCoord.s = UL;
		vptr[1].TexCoord.t = V;
#ifdef WOT
		vptr[1].TexCoord2.s = SoftDist;	// M4.6: this sprite's soft-particle distance
#else
		vptr[1].TexCoord2.s = 0.0f;
#endif
		vptr[1].TexCoord2.t = 0.0f;
		vptr[1].TexCoord3.s = 0.0f;
		vptr[1].TexCoord3.t = 0.0f;
		vptr[1].TexCoord4.s = 0.0f;
		vptr[1].TexCoord4.t = 0.0f;
		vptr[1].Color.r = r;
		vptr[1].Color.g = g;
		vptr[1].Color.b = b;
		vptr[1].Color.a = a;

#ifdef WOT
		vptr[2].Flags = SoftFlag;		// M4.6 soft particles
#else
		vptr[2].Flags = 0;
#endif
		vptr[2].Position.x = rfx2z * XL;
		vptr[2].Position.y = rfy2z * YL;
		vptr[2].Position.z = Z;
		vptr[2].TexCoord.s = UL;
		vptr[2].TexCoord.t = VL;
#ifdef WOT
		vptr[2].TexCoord2.s = SoftDist;	// M4.6: this sprite's soft-particle distance
#else
		vptr[2].TexCoord2.s = 0.0f;
#endif
		vptr[2].TexCoord2.t = 0.0f;
		vptr[2].TexCoord3.s = 0.0f;
		vptr[2].TexCoord3.t = 0.0f;
		vptr[2].TexCoord4.s = 0.0f;
		vptr[2].TexCoord4.t = 0.0f;
		vptr[2].Color.r = r;
		vptr[2].Color.g = g;
		vptr[2].Color.b = b;
		vptr[2].Color.a = a;

#ifdef WOT
		vptr[3].Flags = SoftFlag;		// M4.6 soft particles
#else
		vptr[3].Flags = 0;
#endif
		vptr[3].Position.x = rfx2z * X;
		vptr[3].Position.y = rfy2z * YL;
		vptr[3].Position.z = Z;
		vptr[3].TexCoord.s = U;
		vptr[3].TexCoord.t = VL;
#ifdef WOT
		vptr[3].TexCoord2.s = SoftDist;	// M4.6: this sprite's soft-particle distance
#else
		vptr[3].TexCoord2.s = 0.0f;
#endif
		vptr[3].TexCoord2.t = 0.0f;
		vptr[3].TexCoord3.s = 0.0f;
		vptr[3].TexCoord3.t = 0.0f;
		vptr[3].TexCoord4.s = 0.0f;
		vptr[3].TexCoord4.t = 0.0f;
		vptr[3].Color.r = r;
		vptr[3].Color.g = g;
		vptr[3].Color.b = b;
		vptr[3].Color.a = a;

		iptr[0] = vpos;
		iptr[1] = vpos + 1;
		iptr[2] = vpos + 2;
		iptr[3] = vpos;
		iptr[4] = vpos + 2;
		iptr[5] = vpos + 3;

		UseVertices(4, 6);
	}

	Stats.Tiles++;
	Timers.DrawTile.Unclock();
	ActiveTimer = nullptr;

	unguardSlow;
}

vec4 UD3D11RenderDevice::ApplyInverseGamma(vec4 color)
{
	if (WOT_ISORTHO(Viewport))
		return color;
	float brightness = Clamp(WOT_CLIENT_BRIGHTNESS(Viewport) * 2.0, 0.05, 2.99);
	float gammaRed = Max(brightness + GammaOffset + GammaOffsetRed, 0.001f);
	float gammaGreen = Max(brightness + GammaOffset + GammaOffsetGreen, 0.001f);
	float gammaBlue = Max(brightness + GammaOffset + GammaOffsetBlue, 0.001f);
	return vec4(pow(color.r, gammaRed), pow(color.g, gammaGreen), pow(color.b, gammaBlue), color.a);
}

void UD3D11RenderDevice::Draw3DLine(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FVector P1, FVector P2)
{
	guard(UD3D11RenderDevice::Draw3DLine);

	P1 = P1.TransformPointBy(Frame->Coords);
	P2 = P2.TransformPointBy(Frame->Coords);
	if (WOT_ISORTHO(Frame->Viewport))
	{
		P1.X = (P1.X) / Frame->Zoom + Frame->FX2;
		P1.Y = (P1.Y) / Frame->Zoom + Frame->FY2;
		P1.Z = 1;
		P2.X = (P2.X) / Frame->Zoom + Frame->FX2;
		P2.Y = (P2.Y) / Frame->Zoom + Frame->FY2;
		P2.Z = 1;

		if (Abs(P2.X - P1.X) + Abs(P2.Y - P1.Y) >= 0.2)
		{
			Draw2DLine(Frame, Color, LineFlags, P1, P2);
		}
		else if (Frame->Viewport->Actor->OrthoZoom < ORTHO_LOW_DETAIL)
		{
			Draw2DPoint(Frame, Color, LINE_None, P1.X - 1, P1.Y - 1, P1.X + 1, P1.Y + 1, P1.Z);
		}
	}
	else
	{
#if defined(OLDUNREAL469SDK)
		bool occlude = !!(LineFlags & LINE_DepthCued);
#else
		bool occlude = OccludeLines;
#endif
		SetPipeline(&ScenePass.LinePipeline[occlude]);
		SetDescriptorSet(PF_Highlighted);
		vec4 color = ApplyInverseGamma(vec4(Color.X, Color.Y, Color.Z, 1.0f));

		auto alloc = ReserveVertices(2, 2);
		if (alloc.vptr)
		{
			SceneVertex* vptr = alloc.vptr;
			uint32_t* iptr = alloc.iptr;
			uint32_t vpos = alloc.vpos;

			vptr[0] = { 0, vec3(P1.X, P1.Y, P1.Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };
			vptr[1] = { 0, vec3(P2.X, P2.Y, P2.Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };

			iptr[0] = vpos;
			iptr[1] = vpos + 1;

			UseVertices(2, 2);
		}
	}

	unguard;
}

void UD3D11RenderDevice::Draw2DClippedLine(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FVector P1, FVector P2)
{
	guard(UD3D11RenderDevice::Draw2DClippedLine);
	URenderDevice::Draw2DClippedLine(Frame, Color, LineFlags, P1, P2);
	unguard;
}

void UD3D11RenderDevice::Draw2DLine(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FVector P1, FVector P2)
{
	guard(UD3D11RenderDevice::Draw2DLine);

#if defined(OLDUNREAL469SDK)
	bool occlude = !!(LineFlags & LINE_DepthCued);
#else
	bool occlude = OccludeLines;
#endif
	SetPipeline(&ScenePass.LinePipeline[occlude]);
	SetDescriptorSet(PF_Highlighted);
	vec4 color = ApplyInverseGamma(vec4(Color.X, Color.Y, Color.Z, 1.0f));

	auto alloc = ReserveVertices(2, 2);
	if (alloc.vptr)
	{
		SceneVertex* vptr = alloc.vptr;
		uint32_t* iptr = alloc.iptr;
		uint32_t vpos = alloc.vpos;

		vptr[0] = { 0, vec3(RFX2 * P1.Z * (P1.X - Frame->FX2), RFY2 * P1.Z * (P1.Y - Frame->FY2), P1.Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };
		vptr[1] = { 0, vec3(RFX2 * P2.Z * (P2.X - Frame->FX2), RFY2 * P2.Z * (P2.Y - Frame->FY2), P2.Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };

		iptr[0] = vpos;
		iptr[1] = vpos + 1;

		UseVertices(2, 2);
	}

	unguard;
}

void UD3D11RenderDevice::Draw2DPoint(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FLOAT X1, FLOAT Y1, FLOAT X2, FLOAT Y2, FLOAT Z)
{
	guard(UD3D11RenderDevice::Draw2DPoint);

	// Hack to fix UED selection problem with selection brush
	if (GIsEditor) Z = 1.0f;

#if defined(OLDUNREAL469SDK)
	bool occlude = !!(LineFlags & LINE_DepthCued);
#else
	bool occlude = OccludeLines;
#endif
	SetPipeline(&ScenePass.PointPipeline[occlude]);
	SetDescriptorSet(PF_Highlighted);
	vec4 color = ApplyInverseGamma(vec4(Color.X, Color.Y, Color.Z, 1.0f));

	auto alloc = ReserveVertices(4, 6);
	if (alloc.vptr)
	{
		SceneVertex* vptr = alloc.vptr;
		uint32_t* iptr = alloc.iptr;
		uint32_t vpos = alloc.vpos;

		vptr[0] = { 0, vec3(RFX2 * Z * (X1 - Frame->FX2 - 0.5f), RFY2 * Z * (Y1 - Frame->FY2 - 0.5f), Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };
		vptr[1] = { 0, vec3(RFX2 * Z * (X2 - Frame->FX2 + 0.5f), RFY2 * Z * (Y1 - Frame->FY2 - 0.5f), Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };
		vptr[2] = { 0, vec3(RFX2 * Z * (X2 - Frame->FX2 + 0.5f), RFY2 * Z * (Y2 - Frame->FY2 + 0.5f), Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };
		vptr[3] = { 0, vec3(RFX2 * Z * (X1 - Frame->FX2 - 0.5f), RFY2 * Z * (Y2 - Frame->FY2 + 0.5f), Z), vec2(0.0f), vec2(0.0f), vec2(0.0f), vec2(0.0f), color };

		iptr[0] = vpos;
		iptr[1] = vpos + 1;
		iptr[2] = vpos + 2;
		iptr[3] = vpos;
		iptr[4] = vpos + 2;
		iptr[5] = vpos + 3;

		UseVertices(4, 6);
	}

	unguard;
}

void UD3D11RenderDevice::ClearZ(FSceneNode* Frame)
{
	WOT_TRACE("clearz", Frame, nullptr, 0.0f, 0);
	guard(UD3D11RenderDevice::ClearZ);

	DrawBatches();

	Context->ClearDepthStencilView(SceneBuffers.DepthBufferView, D3D11_CLEAR_DEPTH, 1.0f, 0);

	unguard;
}

void UD3D11RenderDevice::GetStats(TCHAR* Result)
{
	guard(UD3D11RenderDevice::GetStats);
	Result[0] = 0;
	unguard;
}

void UD3D11RenderDevice::ReadPixels(FColor* Pixels)
{
	guard(UD3D11RenderDevice::GetStats);

	UnmapVertices();

	ID3D11Texture2D* stagingTexture = nullptr;

	D3D11_TEXTURE2D_DESC texDesc = {};
	texDesc.Usage = D3D11_USAGE_STAGING;
	texDesc.BindFlags = 0;
	texDesc.Width = SceneBuffers.Width;
	texDesc.Height = SceneBuffers.Height;
	texDesc.MipLevels = 1;
	texDesc.ArraySize = 1;
	texDesc.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
	texDesc.SampleDesc.Count = 1;
	texDesc.SampleDesc.Quality = 0;
	texDesc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
	HRESULT result = Device->CreateTexture2D(&texDesc, nullptr, &stagingTexture);
	if (FAILED(result))
		return;
	SetDebugName(stagingTexture, "ReadPixels.StagingTexture");

	if (GammaCorrectScreenshots)
	{
		ID3D11RenderTargetView* rtvs[1] = { SceneBuffers.PPImageView[1].get() };
		Context->OMSetRenderTargets(1, rtvs, nullptr);

		D3D11_VIEWPORT viewport = {};
		viewport.Width = CurrentSizeX;
		viewport.Height = CurrentSizeY;
		viewport.MaxDepth = 1.0f;
		Context->RSSetViewports(1, &viewport);

		PresentPushConstants pushconstants = GetPresentPushConstants();

		// Select present shader based on what the user is actually using
		int presentShader = 0;
		if (ActiveHdr) presentShader |= 1;
		if (GammaMode == 1) presentShader |= 2;
		if (pushconstants.Brightness != 0.0f || pushconstants.Contrast != 1.0f || pushconstants.Saturation != 1.0f) presentShader |= (Clamp(GrayFormula, 0, 2) + 1) << 2;

		UINT stride = sizeof(vec2);
		UINT offset = 0;
		ID3D11Buffer* vertexBuffers[1] = { PresentPass.PPStepVertexBuffer.get() };
		ID3D11Buffer* cbs[1] = { PresentPass.PresentConstantBuffer.get() };
		ID3D11ShaderResourceView* psResources[] = { SceneBuffers.PPImageShaderView[0], PresentPass.DitherTextureView };
		Context->IASetVertexBuffers(0, 1, vertexBuffers, &stride, &offset);
		Context->IASetInputLayout(PresentPass.PPStepLayout);
		Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
		Context->VSSetShader(PresentPass.PPStep, nullptr, 0);
		Context->RSSetState(PresentPass.RasterizerState);
		Context->PSSetShader(PresentPass.Present[presentShader], nullptr, 0);
		Context->PSSetConstantBuffers(0, 1, cbs);
		Context->PSSetShaderResources(0, 2, psResources);
		Context->OMSetDepthStencilState(PresentPass.DepthStencilState, 0);
		Context->OMSetBlendState(PresentPass.BlendState, nullptr, 0xffffffff);
		Context->UpdateSubresource(PresentPass.PresentConstantBuffer, 0, nullptr, &pushconstants, 0, 0);
		Context->Draw(6, 0);

		Context->CopyResource(stagingTexture, SceneBuffers.PPImage[1]);
	}
	else
	{
		Context->CopyResource(stagingTexture, SceneBuffers.PPImage[0]);
	}

	D3D11_MAPPED_SUBRESOURCE mapped = {};
	result = Context->Map(stagingTexture, 0, D3D11_MAP_READ, 0, &mapped);
	if (SUCCEEDED(result))
	{
		uint8_t* srcpixels = (uint8_t*)mapped.pData;
		int w = CurrentSizeX;
		int h = CurrentSizeY;
		void* data = Pixels;

		for (int y = 0; y < h; y++)
		{
			int desty = GammaCorrectScreenshots ? y : (h - y - 1);
			uint8_t* dest = (uint8_t*)data + desty * w * 4;
			uint16_t* src = (uint16_t*)(srcpixels + y * mapped.RowPitch);
			for (int x = 0; x < w; x++)
			{
				float red = halfToFloatSimple(*(src++));
				float green = halfToFloatSimple(*(src++));
				float blue = halfToFloatSimple(*(src++));
				float alpha = halfToFloatSimple(*(src++));

				dest[0] = (int)clamp(std::round(blue * 255.0f), 0.0f, 255.0f);
				dest[1] = (int)clamp(std::round(green * 255.0f), 0.0f, 255.0f);
				dest[2] = (int)clamp(std::round(red * 255.0f), 0.0f, 255.0f);
				dest[3] = (int)clamp(std::round(alpha * 255.0f), 0.0f, 255.0f);
				dest += 4;
			}
		}

		Context->Unmap(stagingTexture, 0);
	}

	stagingTexture->Release();

	if (IsLocked)
		MapVertices(false);

	unguard;
}

void UD3D11RenderDevice::EndFlash()
{
	guard(UD3D11RenderDevice::EndFlash);
	if (FlashScale != FPlane(0.5f, 0.5f, 0.5f, 0.0f) || FlashFog != FPlane(0.0f, 0.0f, 0.0f, 0.0f))
	{
		DrawBatches();

		vec4 color(FlashFog.X, FlashFog.Y, FlashFog.Z, 1.0f - Min(FlashScale.X * 2.0f, 1.0f));
		vec2 zero2(0.0f);

		SceneConstants.ObjectToProjection = mat4::identity();
		SceneConstants.NearClip = vec4(0.0f, 0.0f, 0.0f, 1.0f);
		Context->UpdateSubresource(ScenePass.ConstantBuffer, 0, nullptr, &SceneConstants, 0, 0);

		SetPipeline(PF_Highlighted);
		SetDescriptorSet(0);

		auto alloc = ReserveVertices(4, 6);
		if (alloc.vptr)
		{
			SceneVertex* vptr = alloc.vptr;
			uint32_t* iptr = alloc.iptr;
			uint32_t vpos = alloc.vpos;

			vptr[0] = { 0, vec3(-1.0f, -1.0f, 0.0f), zero2, zero2, zero2, zero2, color };
			vptr[1] = { 0, vec3(1.0f, -1.0f, 0.0f), zero2, zero2, zero2, zero2, color };
			vptr[2] = { 0, vec3(1.0f,  1.0f, 0.0f), zero2, zero2, zero2, zero2, color };
			vptr[3] = { 0, vec3(-1.0f,  1.0f, 0.0f), zero2, zero2, zero2, zero2, color };

			iptr[0] = vpos;
			iptr[1] = vpos + 1;
			iptr[2] = vpos + 2;
			iptr[3] = vpos;
			iptr[4] = vpos + 2;
			iptr[5] = vpos + 3;

			UseVertices(4, 6);
		}

		DrawBatches();
		if (CurrentFrame)
			SetSceneNode(CurrentFrame);
	}
	unguard;
}

void UD3D11RenderDevice::SetSceneNode(FSceneNode* Frame)
{
	WOT_TRACE("scenenode", Frame, nullptr, 0.0f, (DWORD)(Frame ? Frame->X * 10000 + Frame->Y : 0));
	guardSlow(UD3D11RenderDevice::SetSceneNode);

	DrawBatches();

	CurrentFrame = Frame;
	Aspect = Frame->FY / Frame->FX;
#ifdef WOT
	RProjZ = WoTFovTan(Frame);
#else
	RProjZ = (float)appTan(radians(Viewport->Actor->FovAngle) * 0.5);
#endif
	RFX2 = 2.0f * RProjZ / Frame->FX;
	RFY2 = 2.0f * RProjZ * Aspect / Frame->FY;

	SceneViewport = {};
	SceneViewport.TopLeftX = Frame->XB;
	SceneViewport.TopLeftY = SceneBuffers.Height - Frame->YB - Frame->Y;
	SceneViewport.Width = Frame->X;
	SceneViewport.Height = Frame->Y;
	SceneViewport.MinDepth = 0.1f;
	SceneViewport.MaxDepth = 1.0f;
	Context->RSSetViewports(1, &SceneViewport);

	SceneConstants.ObjectToProjection = mat4::frustum(-RProjZ, RProjZ, -Aspect * RProjZ, Aspect * RProjZ, 1.0f, 32768.0f, handedness::left, clipzrange::zero_positive_w);
#ifdef WOT
	WoTAONoteView(Frame, RProjZ, Aspect * RProjZ);
#endif
	SceneConstants.NearClip = vec4(Frame->NearClip.X, Frame->NearClip.Y, Frame->NearClip.Z, Frame->NearClip.W);

	Context->UpdateSubresource(ScenePass.ConstantBuffer, 0, nullptr, &SceneConstants, 0, 0);
#ifdef WOT
	WoTFrameConstants(Frame);
	WoTStrandsNoteView(Frame);	// M4.6
#endif

	unguardSlow;
}

#ifdef WOT
// M4.5 A3: the per-node material constants (camera origin and basis, moon/fog, spell and relief light
// positions in camera space, caster centre). They used to be filled only in SetSceneNode; the engine
// draws the sky zone through a child scene node (other camera origin, same rotation) and the main
// level's surfaces could then be drawn with the sky node's constants, so everything reconstructed in
// world space (moon shadows, relief/spell light positions, character-shadow casters) depended on
// whether a sky surface was in view - the "lighting changes when looking up or down" defect. Every 3D
// draw now checks its own node (WoTEnsureFrame) and refreshes the constants when it differs.
void UD3D11RenderDevice::WoTFrameConstants(FSceneNode* Frame)
{
	WoTConstantsFrame = Frame;
	// M4.1: also with fog only, and once more after everything was switched off, so the shader
	// never keeps a stale moon or fog from an earlier frame (WOTLOOK ORIGINAL at run time).
	static bool MaterialBufferLive = false;
	bool FogOn = WoTFog().On && !GWoTLookOriginal;
	GWoTSoftDistance = (SoftParticles && !GWoTLookOriginal && WoTDepthTarget() && AOPass.BaseSRV) ? std::max(SoftParticleDistance, 1.0f) : 0.0f;	// M4.6
	if (NormalMapping || WoTMoon().On || FogOn || MaterialBufferLive || WoTSpellLightSettingsGet().On || GWoTSoftDistance > 0.0f)
	{
		if (NormalMapping || WoTMoon().On)
		{
			WoTLightsUpdate(Frame);
			WoTMoonShadowRequest(Frame);
		}
		WoTSpellLightsUpdate(Frame);	// M4.2
		WoTDynamicCasterSetup(!!CharacterShadows && !GWoTLookOriginal, FVector(0, 0, 0).TransformPointBy(Frame->Uncoords));	// M4.3
		if (Frame->Level)
		{
			LastLockLevel = Frame->Level;
			LastLockLevelIndex = Frame->Level->GetIndex();
		}
		WoTMaterialConstants Mc;
		WoTMaterialFillConstants(Frame, Mc);
		Context->UpdateSubresource(ScenePass.MaterialBuffer, 0, nullptr, &Mc, 0, 0);
		MaterialBufferLive = NormalMapping || WoTMoon().On || FogOn || WoTSpellLightsActive() || GWoTSoftDistance > 0.0f;
	}
}

void UD3D11RenderDevice::WoTEnsureFrame(const FSceneNode* Frame)
{
	if (!Frame || Frame == WoTConstantsFrame)
		return;
	DrawBatches();
	WoTNodeSwitches++;
	if (WoTNodeSwitchLogged < 4)
	{
		WoTNodeSwitchLogged++;
		FVector A = WoTConstantsFrame ? FVector(0, 0, 0).TransformPointBy(WoTConstantsFrame->Uncoords) : FVector(0, 0, 0);
		FVector B = FVector(0, 0, 0).TransformPointBy(Frame->Uncoords);
		debugf(TEXT("WOTD3D11: draw on scene node %p (eye %.0f %.0f %.0f) while the constants were built for %p (eye %.0f %.0f %.0f): refreshed"),
			Frame, B.X, B.Y, B.Z, WoTConstantsFrame, A.X, A.Y, A.Z);
	}
	WoTFrameConstants((FSceneNode*)Frame);
}
#endif

void UD3D11RenderDevice::PrecacheTexture(FTextureInfo& Info, DWORD PolyFlags)
{
	guard(UD3D11RenderDevice::PrecacheTexture);
	PolyFlags = ApplyPrecedenceRules(PolyFlags);
	Textures->GetTexture(&Info, !!(PolyFlags & PF_Masked));
	unguard;
}

void UD3D11RenderDevice::ClearTextureCache()
{
	Textures->ClearCache();
}

void UD3D11RenderDevice::AddDrawBatch()
{
	if (Batch.SceneIndexStart != SceneIndexPos)
	{
		Batch.SceneIndexEnd = SceneIndexPos;
		QueuedBatches.push_back(Batch);
		Batch.SceneIndexStart = SceneIndexPos;
	}
}

void UD3D11RenderDevice::DrawBatches(bool nextBuffer)
{
	AddDrawBatch();

	if (ActiveTimer)
		ActiveTimer->Unclock();
	Timers.DrawBatches.Clock();

	UnmapVertices();

	for (const DrawBatchEntry& entry : QueuedBatches)
		DrawEntry(entry);
	QueuedBatches.clear();

	MapVertices(nextBuffer);

	if (nextBuffer)
	{
		SceneVertexPos = 0;
		SceneIndexPos = 0;
		Stats.BuffersUsed++;
	}

	Batch.SceneIndexStart = SceneIndexPos;

	Timers.DrawBatches.Unclock();
	if (ActiveTimer)
		ActiveTimer->Clock();
}

void UD3D11RenderDevice::DrawEntry(const DrawBatchEntry& entry)
{
	size_t icount = entry.SceneIndexEnd - entry.SceneIndexStart;

#ifdef WOT
	enum { NumViews = 6 };
#else
	enum { NumViews = 4 };
#endif
	ID3D11ShaderResourceView* views[NumViews] =
	{
		entry.Tex->View,
		entry.Lightmap->View,
		entry.Macrotex->View,
		entry.Detailtex->View
#ifdef WOT
		, entry.Normalmap ? entry.Normalmap->View.get() : nulltex->View.get()
		, entry.Roughmap ? entry.Roughmap->View.get() : nulltex->View.get()
#endif
	};

	ID3D11SamplerState* samplers[NumViews] =
	{
		ScenePass.Samplers[entry.TexSamplerMode],
		ScenePass.Samplers[0],
		ScenePass.Samplers[entry.MacrotexSamplerMode],
		ScenePass.Samplers[entry.DetailtexSamplerMode]
#ifdef WOT
		, ScenePass.Samplers[0], ScenePass.Samplers[0]
#endif
	};

	if (SceneViewport.MinDepth != entry.Pipeline->MinDepth || SceneViewport.MaxDepth != entry.Pipeline->MaxDepth)
	{
		SceneViewport.MinDepth = entry.Pipeline->MinDepth;
		SceneViewport.MaxDepth = entry.Pipeline->MaxDepth;
		Context->RSSetViewports(1, &SceneViewport);
	}

#ifdef WOT
	// M4.6 soft particles: blended batches read the scene depth (AO base target, t10) instead of writing it
	if (SoftParticles && AOPass.BaseSRV && WoTDepthTarget() && entry.Pipeline->Blended != SoftDepthBound)
	{
		ID3D11RenderTargetView* Rts[3] = { SceneBuffers.ColorBufferView, SceneBuffers.HitBufferView, WoTDepthTarget() };
		if (entry.Pipeline->Blended)
		{
			Context->OMSetRenderTargets(2, Rts, SceneBuffers.DepthBufferView);
			ID3D11ShaderResourceView* Depth[1] = { AOPass.BaseSRV.get() };
			Context->PSSetShaderResources(10, 1, Depth);
		}
		else
		{
			ID3D11ShaderResourceView* NoDepth[1] = { nullptr };
			Context->PSSetShaderResources(10, 1, NoDepth);
			Context->OMSetRenderTargets(3, Rts, SceneBuffers.DepthBufferView);
		}
		SoftDepthBound = entry.Pipeline->Blended;
	}
#endif
	Context->PSSetSamplers(0, NumViews, samplers);
	Context->PSSetShaderResources(0, NumViews, views);
#ifdef WOT
	// M4.7: under MSAA the blended pipelines read the multisampled scene depth (Texture2DMS) when it is bound
	Context->PSSetShader(SceneBuffers.Multisample > 1 && entry.Pipeline->PixelShaderMS && SoftDepthBound ? entry.Pipeline->PixelShaderMS : entry.Pipeline->PixelShader, nullptr, 0);
#else
	Context->PSSetShader(entry.Pipeline->PixelShader, nullptr, 0);
#endif

	Context->OMSetBlendState(entry.Pipeline->BlendState, nullptr, 0xffffffff);
	Context->OMSetDepthStencilState(entry.Pipeline->DepthStencilState, 0);

	Context->IASetPrimitiveTopology(entry.Pipeline->PrimitiveTopology);

	Context->DrawIndexed(icount, entry.SceneIndexStart, 0);
	Stats.DrawCalls++;
#ifdef WOT
	GWoTStats.FrameDrawCalls++;
#endif
}

void UD3D11RenderDevice::CreateVertexShader(ComPtr<ID3D11VertexShader>& outShader, const std::string& shaderName, ComPtr<ID3D11InputLayout>& outInputLayout, const std::string& inputLayoutName, const std::vector<D3D11_INPUT_ELEMENT_DESC>& elements, const std::string& filename, const std::vector<std::string> defines)
{
	std::vector<uint8_t> bytecode = CompileHlsl(filename, "vs", defines);
	HRESULT result = Device->CreateVertexShader(bytecode.data(), bytecode.size(), nullptr, outShader.TypedInitPtr());
	ThrowIfFailed(result, ("CreateVertexShader(" + shaderName + ") failed").c_str());
	SetDebugName(outShader, shaderName.c_str());

	result = Device->CreateInputLayout(elements.data(), (UINT)elements.size(), bytecode.data(), bytecode.size(), outInputLayout.TypedInitPtr());
	ThrowIfFailed(result, ("CreateInputLayout(" + inputLayoutName + ") failed").c_str());
	SetDebugName(outInputLayout, inputLayoutName.c_str());
}

void UD3D11RenderDevice::CreatePixelShader(ComPtr<ID3D11PixelShader>& outShader, const std::string& shaderName, const std::string& filename, const std::vector<std::string> defines)
{
	std::vector<uint8_t> bytecode = CompileHlsl(filename, "ps", defines);
	HRESULT result = Device->CreatePixelShader(bytecode.data(), bytecode.size(), nullptr, outShader.TypedInitPtr());
	ThrowIfFailed(result, ("CreatePixelShader(" + shaderName + ") failed").c_str());
	SetDebugName(outShader, shaderName.c_str());
}

void UD3D11RenderDevice::SetDebugName(ID3D11Device* obj, const char* name)
{
	if (UseDebugLayer)
		obj->SetPrivateData(WKPDID_D3DDebugObjectName, strlen(name), name);
}

void UD3D11RenderDevice::SetDebugName(ID3D11DeviceChild* obj, const char* name)
{
	if (UseDebugLayer)
		obj->SetPrivateData(WKPDID_D3DDebugObjectName, strlen(name), name);
}

std::vector<uint8_t> UD3D11RenderDevice::CompileHlsl(const std::string& filename, const std::string& shadertype, const std::vector<std::string> defines)
{
	std::string code = FileResource::readAllText(filename);

	std::string target;
	switch (FeatureLevel)
	{
	default:
	case D3D_FEATURE_LEVEL_11_1: target = shadertype + "_5_0"; break;
	case D3D_FEATURE_LEVEL_11_0: target = shadertype + "_5_0"; break;
	case D3D_FEATURE_LEVEL_10_1: target = shadertype + "_4_1"; break;
	case D3D_FEATURE_LEVEL_10_0: target = shadertype + "_4_0"; break;
	}

	std::vector<D3D_SHADER_MACRO> macros;
	for (const std::string& define : defines)
	{
		D3D_SHADER_MACRO macro = {};
		macro.Name = define.c_str();
		macro.Definition = "1";
		macros.push_back(macro);
	}
	macros.push_back({});

	ComPtr<ID3DBlob> blob;
	ComPtr<ID3DBlob> errors;
	HRESULT result = D3DCompile(code.data(), code.size(), filename.c_str(), macros.data(), nullptr, "main", target.c_str(), D3DCOMPILE_ENABLE_STRICTNESS | D3DCOMPILE_OPTIMIZATION_LEVEL3, 0, blob.TypedInitPtr(), errors.TypedInitPtr());
	if (FAILED(result))
	{
		std::string msg((const char*)errors->GetBufferPointer(), errors->GetBufferSize());
		if (!msg.empty() && msg.back() == 0) msg.pop_back();
		throw std::runtime_error("Could not compile shader '" + filename + "':" + msg);
	}
	ThrowIfFailed(result, "D3DCompile failed");

	std::vector<uint8_t> bytecode;
	bytecode.resize(blob->GetBufferSize());
	memcpy(bytecode.data(), blob->GetBufferPointer(), bytecode.size());
	return bytecode;
}
