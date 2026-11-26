// ALTERED SOURCE VERSION (zlib licence, clause 2): modified for The Wheel of Time by the Wheel of Time
// Community Mod (WOT configuration, see native/wotd3d11drv/README.md). Original: dpJudas/UT99VulkanDrv a29e9ac.
#pragma once

#include "vec.h"
#include "mat.h"
#include "ComPtr.h"
#include "CycleTimer.h"
#include <set>
#include <string>

#include "TextureManager.h"
#include "UploadManager.h"
#include "CachedTexture.h"
#ifdef WOT
struct WoTMaterial;
#endif

struct SceneVertex
{
	uint32_t Flags;
	vec3 Position;
	vec2 TexCoord;
	vec2 TexCoord2;
	vec2 TexCoord3;
	vec2 TexCoord4;
	vec4 Color;
#ifdef WOT
	// WOT (M3.2): camera-space tangent frame of complex surfaces. Normal is written for every
	// BSP facet; TangentU/TangentV/LightDir only for normal-mapped materials (flag 128).
	vec4 TangentU;
	vec4 TangentV;
	vec4 Normal;
	vec4 LightDir;      // dominant light direction (length = directionality)
#endif
};

struct ScenePushConstants
{
	mat4 ObjectToProjection;
	vec4 NearClip;
	int HitIndex;
	int Padding1, Padding2, Padding3;
};

struct PresentPushConstants
{
	float Contrast;
	float Saturation;
	float Brightness;
	float HdrScale;
	vec4 GammaCorrection;
};

struct BloomPushConstants
{
	float SampleWeights[8];
};

#if defined(OLDUNREAL469SDK)
class UD3D11RenderDevice : public URenderDeviceOldUnreal469
{
public:
	DECLARE_CLASS(UD3D11RenderDevice, URenderDeviceOldUnreal469, CLASS_Config, D3D11Drv)
#else
class UD3D11RenderDevice : public URenderDevice
{
public:
	DECLARE_CLASS(UD3D11RenderDevice, URenderDevice, CLASS_Config)
#endif

	UD3D11RenderDevice();
	void StaticConstructor();

	UBOOL Init(UViewport* InViewport, INT NewX, INT NewY, INT NewColorBytes, UBOOL Fullscreen) override;
	UBOOL SetRes(INT NewX, INT NewY, INT NewColorBytes, UBOOL Fullscreen) override;
	void Exit() override;
#if defined(UNREALGOLD)
	void Flush() override;
#else
	void Flush(UBOOL AllowPrecache) override;
#endif
	UBOOL Exec(const TCHAR* Cmd, FOutputDevice& Ar);
	void Lock(FPlane FlashScale, FPlane FlashFog, FPlane ScreenClear, DWORD RenderLockFlags, BYTE* HitData, INT* HitSize) override;
	void Unlock(UBOOL Blit) override;
	void DrawComplexSurface(FSceneNode* Frame, FSurfaceInfo& Surface, FSurfaceFacet& Facet) override;
	void DrawGouraudPolygon(FSceneNode* Frame, FTextureInfo& Info, FTransTexture** Pts, int NumPts, DWORD PolyFlags, FSpanBuffer* Span) override;
	void DrawTile(FSceneNode* Frame, FTextureInfo& Info, FLOAT X, FLOAT Y, FLOAT XL, FLOAT YL, FLOAT U, FLOAT V, FLOAT UL, FLOAT VL, class FSpanBuffer* Span, FLOAT Z, FPlane Color, FPlane Fog, DWORD PolyFlags) override;
	void Draw3DLine(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FVector OrigP, FVector OrigQ);
	void Draw2DClippedLine(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FVector P1, FVector P2);
	void Draw2DLine(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FVector P1, FVector P2) override;
	void Draw2DPoint(FSceneNode* Frame, FPlane Color, DWORD LineFlags, FLOAT X1, FLOAT Y1, FLOAT X2, FLOAT Y2, FLOAT Z) override;
	void ClearZ(FSceneNode* Frame) override;
	void PushHit(const BYTE* Data, INT Count) override;
	void PopHit(INT Count, UBOOL bForce) override;
	void GetStats(TCHAR* Result) override;
	void ReadPixels(FColor* Pixels) override;
	void EndFlash() override;
	void SetSceneNode(FSceneNode* Frame) override;
	void PrecacheTexture(FTextureInfo& Info, DWORD PolyFlags) override;
	void DrawStats(FSceneNode* Frame) override;

	void SetHitLocation();

#if defined(OLDUNREAL469SDK)
	// URenderDeviceOldUnreal469 extensions
	void DrawGouraudTriangles(const FSceneNode* Frame, const FTextureInfo& Info, FTransTexture* const Pts, INT NumPts, DWORD PolyFlags, DWORD DataFlags, FSpanBuffer* Span) override;
	UBOOL SupportsTextureFormat(ETextureFormat Format) override;
	void UpdateTextureRect(FTextureInfo& Info, INT U, INT V, INT UL, INT VL) override;
	void DrawTileList(const FSceneNode* Frame, const FTextureInfo& Info, const FTileRect* Tiles, INT NumTiles, FSpanBuffer* Span, FLOAT Z, FPlane Color, FPlane Fog, DWORD PolyFlags) override;
#endif

	void SetDebugName(ID3D11Device* obj, const char* name);
	void SetDebugName(ID3D11DeviceChild* obj, const char* name);

	int InterfacePadding[64]; // For allowing URenderDeviceOldUnreal469 interface to add things

	HWND WindowHandle = 0;
	ComPtr<ID3D11Device> Device;
	D3D_FEATURE_LEVEL FeatureLevel = {};
	ComPtr<ID3D11DeviceContext> Context;
	ComPtr<IDXGISwapChain> SwapChain;
	ComPtr<IDXGISwapChain1> SwapChain1;
	ComPtr<ID3D11Debug> DebugLayer;
	ComPtr<ID3D11InfoQueue> InfoQueue;
	ComPtr<ID3D11Texture2D> BackBuffer;
	ComPtr<ID3D11RenderTargetView> BackBufferView;
	bool DxgiSwapChainAllowTearing = false;
	int BufferCount = 2;
	std::set<std::string> SeenDebugMessages;
	int TotalSeenDebugMessages = 0;

	struct PPBlurLevel
	{
		ComPtr<ID3D11Texture2D> VTexture;
		ComPtr<ID3D11RenderTargetView> VTextureRTV;
		ComPtr<ID3D11ShaderResourceView> VTextureSRV;
		ComPtr<ID3D11Texture2D> HTexture;
		ComPtr<ID3D11RenderTargetView> HTextureRTV;
		ComPtr<ID3D11ShaderResourceView> HTextureSRV;
		int Width = 0;
		int Height = 0;
	};

	struct
	{
		ComPtr<ID3D11Texture2D> ColorBuffer;
		ComPtr<ID3D11Texture2D> HitBuffer;
		ComPtr<ID3D11Texture2D> DepthBuffer;
		ComPtr<ID3D11Texture2D> PPImage[2];
		ComPtr<ID3D11Texture2D> PPHitBuffer;
		ComPtr<ID3D11Texture2D> StagingHitBuffer;
		ComPtr<ID3D11RenderTargetView> ColorBufferView;
		ComPtr<ID3D11RenderTargetView> HitBufferView;
		ComPtr<ID3D11DepthStencilView> DepthBufferView;
		ComPtr<ID3D11RenderTargetView> PPHitBufferView;
		ComPtr<ID3D11RenderTargetView> PPImageView[2];
		ComPtr<ID3D11ShaderResourceView> HitBufferShaderView;
		ComPtr<ID3D11ShaderResourceView> PPImageShaderView[2];
		enum { NumBloomLevels = 4 };
		PPBlurLevel BlurLevels[NumBloomLevels];
		int Width = 0;
		int Height = 0;
		int Multisample = 0;
	} SceneBuffers;

	struct ScenePipelineState
	{
		D3D11_PRIMITIVE_TOPOLOGY PrimitiveTopology = D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST;
		ID3D11PixelShader* PixelShader = nullptr;
		ID3D11PixelShader* PixelShaderMS = nullptr;	// WOT (M4.7): the variant reading a multisampled scene depth (MSAA soft particles)
		ComPtr<ID3D11BlendState> BlendState;
		ComPtr<ID3D11DepthStencilState> DepthStencilState;
		float MinDepth = 0.1f;
		float MaxDepth = 1.0f;
		bool Blended = false;	// WOT (M4.6): translucent/modulated/highlighted - may read the scene depth (soft particles)
	};

	struct
	{
		ComPtr<ID3D11VertexShader> VertexShader;
		ComPtr<ID3D11InputLayout> InputLayout;
		ComPtr<ID3D11Buffer> VertexBuffer;
		ComPtr<ID3D11Buffer> IndexBuffer;
		ComPtr<ID3D11Buffer> ConstantBuffer;
#ifdef WOT
		ComPtr<ID3D11Buffer> MaterialBuffer;	// WOT: pixel shader b1 (WoTMaterialConstants)
#endif
		ComPtr<ID3D11RasterizerState> RasterizerState[2];
		ComPtr<ID3D11PixelShader> PixelShader;
		ComPtr<ID3D11PixelShader> PixelShaderAlphaTest;
#ifdef WOT
		ComPtr<ID3D11PixelShader> PixelShaderAdd, PixelShaderAddAlphaTest;	// M4.1 fog per blend mode
		ComPtr<ID3D11PixelShader> PixelShaderMod, PixelShaderModAlphaTest;
		ComPtr<ID3D11PixelShader> PixelShaderAddMS, PixelShaderAddAlphaTestMS, PixelShaderModMS, PixelShaderModAlphaTestMS;	// M4.7
#endif
		ComPtr<ID3D11SamplerState> Samplers[16];
		ScenePipelineState Pipelines[32];
		ScenePipelineState LinePipeline[2];
		ScenePipelineState PointPipeline[2];
		FLOAT LODBias = 0.0f;
	} ScenePass;

	static const int SceneVertexBufferSize = 16 * 1024;
	static const int SceneIndexBufferSize = 32 * 1024;

	struct DrawBatchEntry
	{
		size_t SceneIndexStart = 0;
		size_t SceneIndexEnd = 0;
		ScenePipelineState* Pipeline = nullptr;
		CachedTexture* Tex = nullptr;
		CachedTexture* Lightmap = nullptr;
		CachedTexture* Detailtex = nullptr;
		CachedTexture* Macrotex = nullptr;
		uint32_t TexSamplerMode = 0;
		uint32_t DetailtexSamplerMode = 0;
		uint32_t MacrotexSamplerMode = 0;
#ifdef WOT
		CachedTexture* Normalmap = nullptr;	// WOT: M3.2 material maps (null = not normal-mapped)
		CachedTexture* Roughmap = nullptr;
#endif
	} Batch;
	std::vector<DrawBatchEntry> QueuedBatches;
	CachedTexture* nulltex = nullptr;

	SceneVertex* SceneVertices = nullptr;
	size_t SceneVertexPos = 0;

	uint32_t* SceneIndexes = nullptr;
	size_t SceneIndexPos = 0;

	struct
	{
		ComPtr<ID3D11VertexShader> PPStep;
		ComPtr<ID3D11InputLayout> PPStepLayout;
		ComPtr<ID3D11Buffer> PPStepVertexBuffer;
		ComPtr<ID3D11PixelShader> HitResolve;
		ComPtr<ID3D11PixelShader> Present[16];
		ComPtr<ID3D11Buffer> PresentConstantBuffer;
		ComPtr<ID3D11Texture2D> DitherTexture;
		ComPtr<ID3D11ShaderResourceView> DitherTextureView;
		ComPtr<ID3D11BlendState> BlendState;
		ComPtr<ID3D11DepthStencilState> DepthStencilState;
		ComPtr<ID3D11RasterizerState> RasterizerState;
	} PresentPass;

	struct
	{
		ComPtr<ID3D11PixelShader> Extract;
		ComPtr<ID3D11PixelShader> Combine;
		ComPtr<ID3D11PixelShader> BlurVertical;
		ComPtr<ID3D11PixelShader> BlurHorizontal;
		ComPtr<ID3D11Buffer> ConstantBuffer;
		ComPtr<ID3D11BlendState> AdditiveBlendState;
	} BloomPass;

	std::unique_ptr<TextureManager> Textures;
	std::unique_ptr<UploadManager> Uploads;

	// Configuration.
	BITFIELD UseVSync;
	FLOAT GammaOffset;
	FLOAT GammaOffsetRed;
	FLOAT GammaOffsetGreen;
	FLOAT GammaOffsetBlue;
	BYTE LinearBrightness;
	BYTE Contrast;
	BYTE Saturation;
	INT GrayFormula;
	BITFIELD Hdr;
	BYTE HdrScale;
#if !defined(OLDUNREAL469SDK)
	BITFIELD OccludeLines;
#endif
	BITFIELD Bloom;
	BYTE BloomAmount;
	FLOAT LODBias;
	BYTE AntialiasMode;
	BYTE GammaMode;
	BYTE LightMode;
	INT RefreshRate;
	BITFIELD GammaCorrectScreenshots;
	BITFIELD UseDebugLayer;
#ifdef WOT
	INT FPSLimit;        // WOT: frame cap (the engine runs too fast above ~200 fps)
	INT StatsEveryFrames; // WOT: periodic WOTD3D11 stats line in the log (0 = only at exit)
	BITFIELD HDTextures;  // WOT: load true-colour overrides from <game>\HDTextures (WoTHDTextures)
	BITFIELD NormalMapping; // WOT: draw materials with a descriptor through the normal-mapped path (WoTMaterials)
	// WOT (M3.3): background HD/material map loading and the optional moonlight (UNIFIED_LIGHTING.md)
	BITFIELD AsyncTextureLoading;
	BITFIELD MoonLight;
	BITFIELD MoonLightShadows;
	BITFIELD MoonLightMeshes;
	BITFIELD MeshNormalMapping; // prototype: descriptors on mesh skins (off by default)
	FLOAT MoonLightIntensity;
	FLOAT MoonLightColorR, MoonLightColorG, MoonLightColorB;
	FLOAT MoonLightDirX, MoonLightDirY, MoonLightDirZ;
	INT MoonLightShadowResolution;
	FLOAT MoonLightSky;
	// WOT (M4.2): per-pixel spell lights (CoopLight actors) and their shadows
	BITFIELD SpellLights;
	BITFIELD SpellLightShadows;
	FLOAT SpellLightIntensity;
	INT SpellLightQuality;      // 1 low (4 lights, no shadows), 2 medium (8, one shadowed 512), 3 high (12, two shadowed 1024)
	// WOT (M4.3): screen-space ambient occlusion (WoTAmbientOcclusion.cpp) and character moon shadows
	INT AmbientOcclusion;       // 0 off, 1 low (2 slices x 4 steps), 2 high (4 x 8)
	FLOAT AOIntensity;          // share of the baked lighting an occluded pixel loses (0..1)
	FLOAT AORadius;             // world units
	BITFIELD CharacterShadows;  // characters and props cast moon shadows (dynamic map around the camera)
#ifdef WOT
	BITFIELD SavedNormalMapping = 0;	// M4: WOTLOOK ORIGINAL keeps the setting here
	void ApplyMoonSettings();
	void ApplySpellSettings();
	INT FullscreenMode;
	UBOOL SetResBorderless(INT NewColorBytes);
	void SetLook(bool Original);
#endif
#endif

	struct
	{
		int ComplexSurfaces = 0;
		int GouraudPolygons = 0;
		int Tiles = 0;
		int DrawCalls = 0;
		int Uploads = 0;
		int RectUploads = 0;
		int BuffersUsed = 0;
	} Stats;

	struct
	{
		CycleTimer DrawBatches;
		CycleTimer DrawComplexSurface;
		CycleTimer DrawGouraudPolygon;
		CycleTimer DrawTile;
		CycleTimer DrawGouraudTriangles;
		CycleTimer TextureUpload;
		CycleTimer TextureCache;
	} Timers;

	CycleTimer* ActiveTimer = nullptr;

private:
	struct ComplexSurfaceInfo
	{
		FSurfaceFacet* facet;
		CachedTexture* tex;
		CachedTexture* lightmap;
		CachedTexture* macrotex;
		CachedTexture* detailtex;
		CachedTexture* fogmap;
		vec4* editorcolor;
#ifdef WOT
		WoTMaterial* material = nullptr;
#endif
	};
	void DrawComplexSurfaceFaces(const ComplexSurfaceInfo& info);
#ifdef WOT
	void DrawComplexSurfaceFacesNM(FSceneNode* Frame, FSurfaceInfo& Surface, const ComplexSurfaceInfo& info);
	void WoTMeshLighting(FSceneNode* Frame, FTransTexture** Pts, int NumPts, DWORD PolyFlags, SceneVertex* V, WoTMaterial* MeshMat);
public:
	// M3.3 moon shadow map (WoTMoonShadow.cpp)
	void WoTMoonShadowRequest(FSceneNode* Frame);
	void WoTMoonShadowRender();
	void WoTMoonShadowBind();
	void WoTMoonShadowRelease();
	struct
	{
		struct
		{
			ComPtr<ID3D11Texture2D> Texture;
			ComPtr<ID3D11DepthStencilView> DSV;
			ComPtr<ID3D11ShaderResourceView> SRV;
			int Res = 0;
		} Maps[2];	// 0: along the moon, 1: from the zenith (open sky)
		ComPtr<ID3D11VertexShader> VS;
		ComPtr<ID3D11InputLayout> Layout;
		ComPtr<ID3D11Buffer> Constants;
		ComPtr<ID3D11RasterizerState> Raster;
		ComPtr<ID3D11DepthStencilState> Depth;
		ComPtr<ID3D11SamplerState> Sampler;
		void* PendingLevel = nullptr;
		void* Level = nullptr;
	} MoonShadow;
	// M4.2 spell light shadows (WoTSpellShadow.cpp)
	void WoTSpellShadowRender(ULevel* Level);
	void WoTSpellShadowBind();
	void WoTSpellShadowRelease();
	void WoTSpellShadowCollectMesh(FSceneNode* Frame, FTransTexture** Pts, int NumPts, DWORD PolyFlags);
	bool WoTSpellShadowEnsure();
	bool WoTSpellShadowEnsureMaps(int Res);
	void WoTSpellShadowLevel(ULevel* Level);
	void WoTCharShadowRender();
	void WoTFrameConstants(FSceneNode* Frame);       // M4.5 A3
	void WoTEnsureFrame(const FSceneNode* Frame);    // M4.5 A3
	FSceneNode* WoTConstantsFrame = nullptr;
	long WoTNodeSwitches = 0, WoTNodeSwitchLogged = 0;
	struct
	{
		ComPtr<ID3D11Texture2D> Texture;
		ComPtr<ID3D11DepthStencilView> DSV;
		ComPtr<ID3D11ShaderResourceView> SRV;
	} CharShadow;
	struct
	{
		ComPtr<ID3D11Texture2D> Texture;
		ComPtr<ID3D11DepthStencilView> DSV[12];
		ComPtr<ID3D11ShaderResourceView> SRV;
		ComPtr<ID3D11VertexShader> VS;
		ComPtr<ID3D11InputLayout> Layout;
		ComPtr<ID3D11Buffer> Constants, LevelVB, MeshVB;
		ComPtr<ID3D11RasterizerState> Raster;
		ComPtr<ID3D11DepthStencilState> Depth;
		ComPtr<ID3D11SamplerState> Sampler;
		int Res = 0, WantRes = 1024, MaxLights = 2, LevelTris = 0;
		bool Enabled = true;
		void* Level = nullptr;
	} SpellShadow;
	void* LastLockLevel = nullptr;
	// M4.3 ambient occlusion (WoTAmbientOcclusion.cpp)
	bool WoTAOActive();
	void WoTAOCreate();
	void WoTAORelease();
	void WoTAOReleaseBuffers();
	void WoTAOResize(int Width, int Height, int Multisample);
	void WoTAOClear();
	ID3D11RenderTargetView* WoTAOTarget();
	void WoTAORun();
	void WoTAONoteView(FSceneNode* Frame, float ProjX, float ProjY);
	void ApplyAOSettings();
	struct
	{
		ComPtr<ID3D11Texture2D> Base, Occ[2];
		ComPtr<ID3D11RenderTargetView> BaseRTV, OccRTV[2];
		ComPtr<ID3D11ShaderResourceView> BaseSRV, OccSRV[2];
		ComPtr<ID3D11PixelShader> Compute, Blur, Apply, View;
		ComPtr<ID3D11Buffer> Constants;
		ComPtr<ID3D11BlendState> SubtractBlend;
		int Width = 0, Height = 0, Mode = 0, DebugView = 0, Logged = 0;
		bool BaseMS = false;	// M4.7: under MSAA the base is a multisampled scene-depth target only (soft particles; no AO)
		float Intensity = 0.7f, Radius = 56.0f;
		float LastProjX = 1.0f, LastProjY = 0.5625f;
		int LastViewX = 0, LastViewY = 0, LastViewW = 0, LastViewH = 0;
		bool Ok = false;
	} AOPass;
	INT LastLockLevelIndex = -1;
	// M4.6 woven strands (WoTStrands.cpp): GPU ribbons for the One Power threads, drawn once per frame after
	// the 3D view and before the canvas; soft particles for world sprites (depth from the AO base target)
	ID3D11RenderTargetView* WoTDepthTarget();       // the AO base target whenever depth is needed (AO, soft particles, strands)
	bool WoTSoftDepthReady();
	void WoTStrandsCreate();
	void WoTStrandsRelease();
	void WoTStrandsNoteView(FSceneNode* Frame);    // SetSceneNode: the master 3D view of this frame
	void WoTStrandsDrawPass();
	void WoTStrandsDraw();                          // first canvas tile (or Unlock): the strands of this frame
	bool WoTStrandsBegin();                         // M4.6.1: shared pass state of globes and ribbons, once per frame
	void WoTStrandsDrawRibbons();
	void WoTStrandsRestoreScenePass();
	bool WoTStrandsExec(const TCHAR* Cmd, FOutputDevice& Ar);
	struct
	{
		ComPtr<ID3D11VertexShader> VS;
		ComPtr<ID3D11PixelShader> PS;
		ComPtr<ID3D11Buffer> Frame, Inst, Data;
		ComPtr<ID3D11ShaderResourceView> DataSRV;
		ComPtr<ID3D11BlendState> Blend;
		ComPtr<ID3D11DepthStencilState> Depth;
		ComPtr<ID3D11RasterizerState> Raster;
		FCoords Coords;
		vec4 Proj[4];
		D3D11_VIEWPORT Viewport = {};
		float Focal = 1.0f;
		void* Level = nullptr;
		bool ViewValid = false, Drawn = false, Ok = false, LoadTried = false, Begun = false;
		int Instances = 0, Ribbons = 0, Vertices = 0, Logged = 0;
		long FramesWith = 0, MaxInstances = 0, MaxRibbons = 0, MaxVertices = 0;	// exit statistics
		double CpuMs = 0.0;
		std::vector<uint8_t> Last;				// M4.7: this frame's instance constants (the glow pass redraws them)
		std::vector<int> LastVerts;
		float NearFade[2] = { 10.0f, 34.0f };	// M4.6.1: threads fade out between these view depths (units)
		float MaxWidth = 0.022f;				// M4.6.1: widest ribbon, fraction of the view height
		float WhiteCore = 0.65f;				// M4.6.1: how far a thread's core runs to white
	} StrandPass;
	// M4.6.1 luminous globes (WoTGlobes.cpp): the Light Orb as a shaded sphere impostor - an opaque luminous body
	// (premultiplied alpha: the scene behind it does not show through) with a soft additive halo, depth-aware
	void WoTGlobesCreate();
	void WoTGlobesRelease();
	int WoTGlobesDraw();                            // inside the strand slot; returns the number drawn
	struct
	{
		ComPtr<ID3D11VertexShader> VS;
		ComPtr<ID3D11PixelShader> PS;
		ComPtr<ID3D11Buffer> Inst;
		ComPtr<ID3D11BlendState> Blend;
		bool Ok = false, Enabled = true;
		int Drawn = 0, Logged = 0;
		long FramesWith = 0, MaxGlobes = 0;
		std::vector<uint8_t> Last;			// M4.7: this frame's globe constants (64 bytes each) for the glow pass
	} GlobePass;
	// M4.7 local glow of the One Power (WoTStrands.cpp): globes and ribbons blurred at two radii, added to the scene
	void WoTGlowCreate();
	void WoTGlowRelease();
	void WoTGlowDraw();
	struct
	{
		ComPtr<ID3D11PixelShader> StrandPS, GlobePS, Composite;
		ComPtr<ID3D11Buffer> Constants;
		ComPtr<ID3D11SamplerState> Sampler;
		bool Ok = false;
		int Logged = 0;
		long FramesWith = 0;
		double CpuMs = 0.0;
	} GlowPass;
	BITFIELD StrandGlow;       // M4.7: local glow of strands and globes - INI (default on)
	FLOAT GlowIntensity, GlowNear, GlowWide, GlowRadius;
	INT StrandFilaments;       // M4.7.1: draw the filaments/1 threads round each strand (0 = the strands alone) - INI (default 1)
	// M4.7 screen-space distortion (WoTDistort.cpp): CoopDistort actors - pressure, heat, rings
	void WoTDistortCreate();
	void WoTDistortRelease();
	int WoTDistortDraw();
	struct
	{
		ComPtr<ID3D11VertexShader> VS;
		ComPtr<ID3D11PixelShader> PS;
		ComPtr<ID3D11Buffer> Inst;
		ComPtr<ID3D11BlendState> Blend;
		ComPtr<ID3D11SamplerState> Sampler;
		bool Ok = false;
		int Logged = 0;
		long FramesWith = 0, Max = 0;
		double CpuMs = 0.0;
	} DistortPass;
	// M4.7.1 procedural flames (WoTFlames.cpp): CoopFlame actors - ray-marched fire volumes (streams, balls, explosions)
	void WoTFlamesCreate();
	void WoTFlamesRelease();
	int WoTFlamesDraw();
	struct
	{
		ComPtr<ID3D11VertexShader> VS;
		ComPtr<ID3D11PixelShader> PS;
		ComPtr<ID3D11Buffer> Inst;
		ComPtr<ID3D11BlendState> Blend;
		ComPtr<ID3D11DepthStencilState> NoDepth;
		ComPtr<ID3D11RasterizerState> Back;
		ComPtr<ID3D11BlendState> Accumulate;	// M4.7.1: half resolution - premultiplied "over" with alpha kept
		ComPtr<ID3D11PixelShader> Composite;
		bool Ok = false;
		int Logged = 0;
		long FramesWith = 0, Max = 0;
		double CpuMs = 0.0;
	} FlamePass;
	INT FlameQuality;          // M4.7.1: INI 0 off (flipbook flames only), 1 low (8 steps), 2 high (14 steps, default) - both at half resolution -, 3 full resolution; WOTFLAMES <0..3>
	BITFIELD Distortion;       // M4.7: INI (default on); WOTSTRANDS DISTORT 0|1 [scale]
	FLOAT DistortStrength;     // M4.7: INI scale of every distortion (0..3, default 1)
	BITFIELD WeaveStrands;     // M4.6: draw the woven strands (CoopStrandFx) - INI
	BITFIELD SoftParticles;    // M4.6: world sprites fade where they meet solid geometry - INI
	FLOAT SoftParticleDistance;
	bool SoftDepthBound = false;	// M4.6: the depth target is bound as a texture (blended batches), not as render target 2
private:
#endif

	void ReleaseSwapChainResources();
	bool UpdateSwapChain();
	void SetColorSpace();
	void ResizeSceneBuffers(int width, int height, int multisample);
	void ClearTextureCache();

	void CreatePresentPass();
	void CreateBloomPass();
	void CreateScenePass();
	void ReleaseScenePass();
	void ReleaseBloomPass();
	void ReleasePresentPass();

	void CreateSceneSamplers();
	void ReleaseSceneSamplers();
	void UpdateLODBias();

	void ReleaseSceneBuffers();

	void RunBloomPass();
	void BlurStep(ID3D11ShaderResourceView* input, ID3D11RenderTargetView* output, bool vertical);
	float ComputeBlurGaussian(float n, float theta);
	void ComputeBlurSamples(int sampleCount, float blurAmount, float* sampleWeights);

	void SetPipeline(ScenePipelineState* pipeline);
	void SetPipeline(DWORD polyflags);
#ifdef WOT
	void SetDescriptorSet(DWORD polyflags, CachedTexture* tex = nullptr, bool clamp = false, CachedTexture* normalmap = nullptr, CachedTexture* roughmap = nullptr);
#else
	void SetDescriptorSet(DWORD polyflags, CachedTexture* tex = nullptr, bool clamp = false);
#endif
	void SetDescriptorSet(DWORD polyflags, const ComplexSurfaceInfo& info);

	void AddDrawBatch();
	void DrawBatches(bool nextBuffer = false);
	void DrawEntry(const DrawBatchEntry& entry);

	void PrintDebugLayerMessages();

	struct VertexReserveInfo
	{
		SceneVertex* vptr;
		uint32_t* iptr;
		uint32_t vpos;
	};

	VertexReserveInfo ReserveVertices(size_t vcount, size_t icount)
	{
		if (!SceneVertices || !SceneIndexes)
			return { nullptr, nullptr, 0 };

		// If buffers are full, flush and wait for room.
		if (SceneVertexPos + vcount > (size_t)SceneVertexBufferSize || SceneIndexPos + icount > (size_t)SceneIndexBufferSize)
		{
			// If the request is larger than our buffers we can't draw this.
			if (vcount > (size_t)SceneVertexBufferSize || icount > (size_t)SceneIndexBufferSize)
				return { nullptr, nullptr, 0 };

			DrawBatches(true);
		}

		return { SceneVertices + SceneVertexPos, SceneIndexes + SceneIndexPos, (uint32_t)SceneVertexPos };
	}

	void UseVertices(size_t vcount, size_t icount)
	{
		SceneVertexPos += vcount;
		SceneIndexPos += icount;
	}

	int GetSettingsMultisample();

	ScenePipelineState* GetPipeline(DWORD PolyFlags);

	void CreateVertexShader(ComPtr<ID3D11VertexShader>& outShader, const std::string& shaderName, ComPtr<ID3D11InputLayout>& outInputLayout, const std::string& inputLayoutName, const std::vector<D3D11_INPUT_ELEMENT_DESC>& elements, const std::string& filename, const std::vector<std::string> defines = {});
	void CreatePixelShader(ComPtr<ID3D11PixelShader>& outShader, const std::string& shaderName, const std::string& filename, const std::vector<std::string> defines = {});
	std::vector<uint8_t> CompileHlsl(const std::string& filename, const std::string& shadertype, const std::vector<std::string> defines = {});

	vec4 ApplyInverseGamma(vec4 color);

	PresentPushConstants GetPresentPushConstants();

	bool VerticesMapped() const { return SceneVertices && SceneIndexes; }
	void MapVertices(bool nextBuffer);
	void UnmapVertices();

	UBOOL UsePrecache;
	FPlane FlashScale;
	FPlane FlashFog;
	FSceneNode* CurrentFrame = nullptr;
	float Aspect;
	float RProjZ;
	float RFX2;
	float RFY2;
	ScenePushConstants SceneConstants = {};
	D3D11_VIEWPORT SceneViewport = {};
	bool DepthCuedActive = false;

	struct HitQuery
	{
		INT Start = 0;
		INT Count = 0;
	};

	BYTE* HitData = nullptr;
	INT* HitSize = nullptr;
	std::vector<BYTE> HitQueryStack;
	std::vector<HitQuery> HitQueries;
	std::vector<BYTE> HitBuffer;

	int ForceHitIndex = -1;
	HitQuery ForceHit;

	bool IsLocked = false;
	bool ActiveHdr = false;

	struct
	{
		int Width = 0;
		int Height = 0;
	} DesktopResolution;

	bool InSetResCall = false;
	UBOOL CurrentFullscreen = 0;
	int CurrentSizeX = 0;
	int CurrentSizeY = 0;

	struct DestructorLog
	{
		~DestructorLog() { debugf(TEXT("D3D11Drv: destroying instance")); }
	} logDestruction;
};

#ifdef WOT
CachedTexture* WoTMaterialNormal(WoTMaterial* M);
CachedTexture* WoTMaterialRoughness(WoTMaterial* M);
#endif

inline void ThrowIfFailed(HRESULT result, const char* msg) { if (FAILED(result)) throw std::runtime_error(msg); }

inline float GetUMult(const FTextureInfo& Info) { return 1.0f / (Info.UScale * Info.USize); }
inline float GetVMult(const FTextureInfo& Info) { return 1.0f / (Info.VScale * Info.VSize); }

inline void UD3D11RenderDevice::SetPipeline(ScenePipelineState* pipeline)
{
	if (pipeline != Batch.Pipeline)
	{
		AddDrawBatch();
		Batch.Pipeline = pipeline;
	}
}

inline void UD3D11RenderDevice::SetPipeline(DWORD PolyFlags)
{
	auto pipeline = GetPipeline(PolyFlags);
	if (pipeline != Batch.Pipeline)
	{
		AddDrawBatch();
		Batch.Pipeline = pipeline;
	}
}

#ifdef WOT
inline void UD3D11RenderDevice::SetDescriptorSet(DWORD PolyFlags, CachedTexture* tex, bool clamp, CachedTexture* normalmap, CachedTexture* roughmap)
#else
inline void UD3D11RenderDevice::SetDescriptorSet(DWORD PolyFlags, CachedTexture* tex, bool clamp)
#endif
{
	if (!tex) tex = nulltex;

	uint32_t samplermode = 0;
	if (PolyFlags & PF_NoSmooth) samplermode |= 1;
	if (clamp) samplermode |= 2;
	samplermode |= (tex->DummyMipmapCount << 2);

	if (Batch.Tex != tex || Batch.TexSamplerMode != samplermode || Batch.Lightmap != nulltex || Batch.Detailtex != nulltex || Batch.DetailtexSamplerMode != 0 || Batch.Macrotex != nulltex || Batch.MacrotexSamplerMode != 0
#ifdef WOT
		|| Batch.Normalmap != normalmap || Batch.Roughmap != roughmap
#endif
		)
	{
		AddDrawBatch();
		Batch.Tex = tex;
		Batch.Lightmap = nulltex;
		Batch.Detailtex = nulltex;
		Batch.Macrotex = nulltex;
		Batch.TexSamplerMode = samplermode;
		Batch.DetailtexSamplerMode = 0;
		Batch.MacrotexSamplerMode = 0;
#ifdef WOT
		Batch.Normalmap = normalmap;	// M3.3: mesh materials (MeshNormalMapping); null otherwise
		Batch.Roughmap = roughmap;
#endif
	}
}

inline void UD3D11RenderDevice::SetDescriptorSet(DWORD PolyFlags, const ComplexSurfaceInfo& info)
{
	uint32_t samplermode = 0;
	if (PolyFlags & PF_NoSmooth) samplermode |= 1;
	samplermode |= (info.tex->DummyMipmapCount << 2);

	int detailsamplermode = info.detailtex->DummyMipmapCount << 2;
	int macrosamplermode = info.macrotex->DummyMipmapCount << 2;

#ifdef WOT
	CachedTexture* normalmap = info.material ? WoTMaterialNormal(info.material) : nullptr;
	CachedTexture* roughmap = info.material ? WoTMaterialRoughness(info.material) : nullptr;
#endif
	if (Batch.Tex != info.tex || Batch.TexSamplerMode != samplermode || Batch.Lightmap != info.lightmap || Batch.Detailtex != info.detailtex || Batch.DetailtexSamplerMode != detailsamplermode || Batch.Macrotex != info.macrotex || Batch.MacrotexSamplerMode != macrosamplermode
#ifdef WOT
		|| Batch.Normalmap != normalmap || Batch.Roughmap != roughmap
#endif
		)
	{
		AddDrawBatch();
#ifdef WOT
		Batch.Normalmap = normalmap;	// after AddDrawBatch: the queued batch keeps its own maps
		Batch.Roughmap = roughmap;
#endif
		Batch.Tex = info.tex;
		Batch.Lightmap = info.lightmap;
		Batch.Detailtex = info.detailtex;
		Batch.Macrotex = info.macrotex;
		Batch.TexSamplerMode = samplermode;
		Batch.DetailtexSamplerMode = detailsamplermode;
		Batch.MacrotexSamplerMode = macrosamplermode;
	}
}

inline DWORD ApplyPrecedenceRules(DWORD PolyFlags)
{
	// Adjust PolyFlags according to Unreal's precedence rules.
	if (!(PolyFlags & (PF_Translucent | PF_Modulated)))
		PolyFlags |= PF_Occlude;
	else if (PolyFlags & PF_Translucent)
		PolyFlags &= ~PF_Masked;
	return PolyFlags;
}
