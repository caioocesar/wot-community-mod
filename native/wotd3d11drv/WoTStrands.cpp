// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// M4.6: woven strands - the threads of the One Power as real ribbons (docs/research/WOVEN_STRANDS.md).
//
// Data: <game>\HDTextures\WoTCoop.strands.bin, written by `wotlab strands` from engine-neutral strand sets
// (AssetPipeline `assetpipeline.strand_set/1`: per strand, polyline control points at fixed time keys in a local
// frame, width, colour, opacity and a visible window [tail, head] per key). Every pattern is uploaded once into
// one structured buffer (float4: x y z width in world units, then per-key opacity/head/tail, then per-strand
// colour/phase). No geometry is built on the CPU: the vertex shader evaluates each strand (Catmull-Rom along its
// points, linear between time keys), turns it into a camera-facing ribbon at least MinPixels wide (thinner ones
// widen and dim instead of shimmering) and the pixel shader draws an emissive core + glow with pulses flowing
// along it, the visible window, an optional bright leading point and a soft fade where it meets solid
// geometry (view depth of the AO base target). Additive, depth-tested against the world, no depth write.
//
// Instances: CoopStrandFx actors of the co-op mod (client-local cosmetic actors of replicated gameplay events),
// read through the engine's reflection each frame: pattern id, time into the pattern, alpha, the pattern's
// three axes in the world (orientation and scale), tint, width scale, seed, flags.
//
// When: once per frame after the 3D view and before the canvas (the first canvas tile - no span buffer, Z 1 -
// or Unlock), so the strands are lit into the scene and the HUD stays on top (frame trace, M4.6).
#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "WoTMaterials.h"
#include "WoTHDTextures.h"
#include "WoTCompat.h"
#include "UTF16.h"

#ifdef WOT

namespace
{
	struct PatternRecord	// file layout (104 bytes)
	{
		char Name[32];
		uint32_t Id, K, S, P;
		float Duration, KeyRate;
		uint32_t Loop;
		float Mat[8];	// core width, glow, flow speed, flow frequency, flicker, head glow, depth fade (units), intensity
		uint32_t PointsOff, KeyOff, StrandOff;
		// M4.7.1 (file version 2, "WOTSTRD2"): the filaments/1 block of the set - every strand drawn as Count finer threads
		// round it: count, spread (units), twist turns, twist rate, wander, wander frequency, wander rate, width ratio,
		// opacity ratio, 3 reserved. Version 1 files: count 1 (the strand alone).
		float Fil[12];
	};
	static_assert(sizeof(PatternRecord) == 152, "strand pattern record layout");
	const size_t RECORD_V1 = 104;

	struct FrameCB
	{
		float Proj[16];
		vec4 CamOrigin;	// w: time
		vec4 CamX;		// w: focal length (pixels per unit at depth 1)
		vec4 CamY;		// w: soft fade on
		vec4 CamZ;		// w: minimum ribbon width in pixels
		vec4 Opt;		// M4.6.1: near-camera fade start/end (view depth), maximum ribbon width (pixels), white-core mix
		vec4 Opt2;		// M4.7: full-resolution pixels per glow-target pixel
	};

	struct InstCB
	{
		vec4 O, AX, AY, AZ, Tint;
		uint32_t Pat[4], Pat2[4];
		vec4 Mat, Mat2, Mat3;
		vec4 Fil0, Fil1, Fil2;	// M4.7.1: filaments (see PatternRecord.Fil)
	};

	struct Fields
	{
		UClass* Class = nullptr;
		INT Location = -1, XLevel = -1, DeleteMe = -1, Pattern = -1, Time = -1, Alpha = -1, AX = -1, AY = -1, AZ = -1,
			Tint = -1, Width = -1, Seed = -1, Flags = -1;
		DWORD DeleteMask = 0;
		bool Ok = false;
		double NextLookup = 0.0;
	};

	struct Instance
	{
		InstCB C;
		int Verts = 0;
		int Filaments = 1;
	};

	const int SEGMENTS_PER_POINT = 3;
	const int MAX_INSTANCES = 96;
}

static std::vector<PatternRecord>& Patterns()
{
	static auto* V = new std::vector<PatternRecord>();
	return *V;
}

static Fields& SFields()
{
	static Fields F;
	if (WoTNowMs() >= F.NextLookup)
	{
		F.NextLookup = WoTNowMs() + 1000.0;	// the co-op package loads after the renderer
		// M4.6.1: looked up again once a second - a network client finds the class in the front end, and the map change
		// reloads the co-op package: the old class pointer then matches nothing (nothing was drawn on clients)
		UClass* C = FindObject<UClass>(ANY_PACKAGE, TEXT("CoopStrandFx"));
		if (C != F.Class)
			F.Ok = false;
		F.Class = C;
		if (F.Class && !F.Ok)
		{
			F.Location = WoTFieldOffset(F.Class, TEXT("Location"));
			F.XLevel = WoTFieldOffset(F.Class, TEXT("XLevel"));
			F.DeleteMe = WoTFieldOffset(F.Class, TEXT("bDeleteMe"), &F.DeleteMask);
			F.Pattern = WoTFieldOffset(F.Class, TEXT("StrandPattern"));
			F.Time = WoTFieldOffset(F.Class, TEXT("StrandTime"));
			F.Alpha = WoTFieldOffset(F.Class, TEXT("StrandAlpha"));
			F.AX = WoTFieldOffset(F.Class, TEXT("StrandX"));
			F.AY = WoTFieldOffset(F.Class, TEXT("StrandY"));
			F.AZ = WoTFieldOffset(F.Class, TEXT("StrandZ"));
			F.Tint = WoTFieldOffset(F.Class, TEXT("StrandTint"));
			F.Width = WoTFieldOffset(F.Class, TEXT("StrandWidth"));
			F.Seed = WoTFieldOffset(F.Class, TEXT("StrandSeed"));
			F.Flags = WoTFieldOffset(F.Class, TEXT("StrandFlags"));
			F.Ok = F.Location >= 0 && F.XLevel >= 0 && F.Pattern >= 0 && F.Time >= 0 && F.Alpha >= 0 && F.AX >= 0 && F.AY >= 0 && F.AZ >= 0
				&& F.Tint >= 0 && F.Width >= 0 && F.Seed >= 0 && F.Flags >= 0;
			debugf(TEXT("WOTD3D11: strand reflection ok=%d (CoopStrandFx Pattern=%d Time=%d StrandX=%d Tint=%d)"), (INT)F.Ok, F.Pattern, F.Time, F.AX, F.Tint);
		}
	}
	return F;
}

static std::wstring StrandFile()
{
	wchar_t Dir[MAX_PATH];
	HMODULE Self = 0;
	GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)&StrandFile, &Self);
	GetModuleFileNameW(Self, Dir, MAX_PATH);
	*wcsrchr(Dir, L'\\') = 0;	// ...\System
	return std::wstring(Dir) + L"\\..\\HDTextures\\WoTCoop.strands.bin";
}

// Reads the strand file into the GPU buffer. False (and no strands) when missing or invalid.
static bool LoadStrands(ID3D11Device* Device, ComPtr<ID3D11Buffer>& Data, ComPtr<ID3D11ShaderResourceView>& SRV)
{
	Patterns().clear();
	Data.reset();
	SRV.reset();
	std::wstring Path = StrandFile();
	HANDLE H = CreateFileW(Path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, 0, nullptr);
	if (H == INVALID_HANDLE_VALUE)
	{
		debugf(TEXT("WOTD3D11: strands: no WoTCoop.strands.bin in HDTextures (woven strands off)"));
		return false;
	}
	LARGE_INTEGER Size;
	GetFileSizeEx(H, &Size);
	std::vector<uint8_t> Bytes((size_t)Size.QuadPart);
	DWORD Got = 0;
	BOOL Read = Bytes.empty() ? FALSE : ReadFile(H, Bytes.data(), (DWORD)Bytes.size(), &Got, nullptr);
	CloseHandle(H);
	int Version = (Bytes.size() >= 16 && memcmp(Bytes.data(), "WOTSTRD2", 8) == 0) ? 2 : 1;
	if (!Read || Got != Bytes.size() || Bytes.size() < 16 || (Version == 1 && memcmp(Bytes.data(), "WOTSTRD1", 8) != 0))
	{
		debugf(TEXT("WOTD3D11: strands: WoTCoop.strands.bin is not a strand file (woven strands off)"));
		return false;
	}
	uint32_t NumPatterns = *(const uint32_t*)(Bytes.data() + 8);
	uint32_t NumFloat4 = *(const uint32_t*)(Bytes.data() + 12);
	size_t RecSize = Version == 2 ? sizeof(PatternRecord) : RECORD_V1;
	size_t Need = 16 + (size_t)NumPatterns * RecSize + (size_t)NumFloat4 * 16;
	if (NumPatterns == 0 || NumPatterns > 256 || NumFloat4 == 0 || NumFloat4 > (1u << 22) || Bytes.size() != Need)
	{
		debugf(TEXT("WOTD3D11: strands: unexpected size (%d patterns, %d float4, %d bytes)"), (INT)NumPatterns, (INT)NumFloat4, (INT)Bytes.size());
		return false;
	}
	for (uint32_t i = 0; i < NumPatterns; i++)
	{
		PatternRecord R = {};
		memcpy(&R, Bytes.data() + 16 + i * RecSize, RecSize);
		if (Version == 1 || !(R.Fil[0] >= 1.0f))
			R.Fil[0] = 1.0f;
		R.Fil[0] = std::min(std::floor(R.Fil[0] + 0.5f), 16.0f);
		size_t End = std::max<size_t>((size_t)R.PointsOff + (size_t)R.K * R.S * R.P,
			std::max<size_t>((size_t)R.KeyOff + (size_t)R.K * R.S, (size_t)R.StrandOff + R.S));
		if (R.K < 1 || R.S < 1 || R.S > 64 || R.P < 2 || R.P > 64 || End > NumFloat4 || !(R.Duration > 0.0f) || !(R.KeyRate > 0.0f))
		{
			debugf(TEXT("WOTD3D11: strands: pattern %d rejected (K=%d S=%d P=%d)"), (INT)R.Id, (INT)R.K, (INT)R.S, (INT)R.P);
			continue;
		}
		Patterns().push_back(R);
	}
	D3D11_BUFFER_DESC B = {};
	B.ByteWidth = NumFloat4 * 16;
	B.Usage = D3D11_USAGE_IMMUTABLE;
	B.BindFlags = D3D11_BIND_SHADER_RESOURCE;
	B.MiscFlags = D3D11_RESOURCE_MISC_BUFFER_STRUCTURED;
	B.StructureByteStride = 16;
	D3D11_SUBRESOURCE_DATA Init = {};
	Init.pSysMem = Bytes.data() + 16 + (size_t)NumPatterns * RecSize;
	if (FAILED(Device->CreateBuffer(&B, &Init, Data.TypedInitPtr())))
		return false;
	D3D11_SHADER_RESOURCE_VIEW_DESC V = {};
	V.Format = DXGI_FORMAT_UNKNOWN;
	V.ViewDimension = D3D11_SRV_DIMENSION_BUFFER;
	V.Buffer.FirstElement = 0;
	V.Buffer.NumElements = NumFloat4;
	if (FAILED(Device->CreateShaderResourceView(Data, &V, SRV.TypedInitPtr())))
		return false;
	GWoTStats.OnTextureCreate(NumFloat4, 1, 16);
	debugf(TEXT("WOTD3D11: strands loaded: %d pattern(s), %d control values (%d KB)"), (INT)Patterns().size(), (INT)NumFloat4, (INT)(NumFloat4 * 16 / 1024));
	for (const PatternRecord& R : Patterns())
		debugf(TEXT("WOTD3D11: strand pattern %d %s keys=%d strands=%d points=%d duration=%.2fs loop=%d filaments=%d"), (INT)R.Id, to_utf16(std::string(R.Name, strnlen(R.Name, 32))).c_str(),
			(INT)R.K, (INT)R.S, (INT)R.P, R.Duration, (INT)R.Loop, (INT)R.Fil[0]);
	return !Patterns().empty();
}

static const PatternRecord* FindPattern(INT Id)
{
	for (const PatternRecord& R : Patterns())
		if ((INT)R.Id == Id)
			return &R;
	return nullptr;
}

ID3D11RenderTargetView* UD3D11RenderDevice::WoTDepthTarget()
{
	if (!AOPass.BaseRTV || GWoTLookOriginal)
		return nullptr;
	if (SceneBuffers.Multisample > 1)	// M4.7: a multisampled depth target for soft particles only
		return AOPass.BaseMS && SoftParticles ? AOPass.BaseRTV.get() : nullptr;
	if (WoTAOActive() || SoftParticles || WeaveStrands)
		return AOPass.BaseRTV.get();
	return nullptr;
}

// the strands, globes, glow and distortion read the scene depth as a plain texture: not under MSAA (hardware depth only)
bool UD3D11RenderDevice::WoTSoftDepthReady()
{
	return SceneBuffers.Multisample <= 1 && WoTDepthTarget() != nullptr && AOPass.BaseSRV;
}

void UD3D11RenderDevice::WoTStrandsCreate()
{
	StrandPass.Ok = false;
	try
	{
		std::vector<uint8_t> Vs = CompileHlsl("shaders/Strand.vert", "vs", {});
		ThrowIfFailed(Device->CreateVertexShader(Vs.data(), Vs.size(), nullptr, StrandPass.VS.TypedInitPtr()), "strand VS");
		CreatePixelShader(StrandPass.PS, "StrandPass.PS", "shaders/Strand.frag");
		D3D11_BUFFER_DESC B = {};
		B.Usage = D3D11_USAGE_DEFAULT;
		B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		B.ByteWidth = sizeof(FrameCB);
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, StrandPass.Frame.TypedInitPtr()), "strand frame constants");
		B.ByteWidth = sizeof(InstCB);
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, StrandPass.Inst.TypedInitPtr()), "strand instance constants");
		D3D11_BLEND_DESC Bd = {};
		Bd.RenderTarget[0].BlendEnable = TRUE;
		Bd.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].DestBlend = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ZERO;
		Bd.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_RED | D3D11_COLOR_WRITE_ENABLE_GREEN | D3D11_COLOR_WRITE_ENABLE_BLUE;
		ThrowIfFailed(Device->CreateBlendState(&Bd, StrandPass.Blend.TypedInitPtr()), "strand blend");
		D3D11_DEPTH_STENCIL_DESC Dd = {};
		Dd.DepthEnable = TRUE;
		Dd.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ZERO;
		Dd.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
		ThrowIfFailed(Device->CreateDepthStencilState(&Dd, StrandPass.Depth.TypedInitPtr()), "strand depth");
		D3D11_RASTERIZER_DESC Rd = {};
		Rd.FillMode = D3D11_FILL_SOLID;
		Rd.CullMode = D3D11_CULL_NONE;
		Rd.DepthClipEnable = TRUE;
		Rd.ScissorEnable = FALSE;
		ThrowIfFailed(Device->CreateRasterizerState(&Rd, StrandPass.Raster.TypedInitPtr()), "strand raster");
		StrandPass.Ok = true;
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: woven strands unavailable: %s"), to_utf16(E.what()).c_str());
	}
}

void UD3D11RenderDevice::WoTStrandsRelease()
{
	if (StrandPass.FramesWith > 0)
		debugf(TEXT("WOTD3D11: exit strands frames-with=%d max-instances=%d max-ribbons=%d max-vertices=%d cpu=%.4fms per such frame"),
			(INT)StrandPass.FramesWith, (INT)StrandPass.MaxInstances, (INT)StrandPass.MaxRibbons, (INT)StrandPass.MaxVertices,
			StrandPass.CpuMs / StrandPass.FramesWith);
	StrandPass.VS.reset();
	StrandPass.PS.reset();
	StrandPass.Frame.reset();
	StrandPass.Inst.reset();
	StrandPass.Data.reset();
	StrandPass.DataSRV.reset();
	StrandPass.Blend.reset();
	StrandPass.Depth.reset();
	StrandPass.Raster.reset();
	StrandPass.Ok = false;
	StrandPass.LoadTried = false;
	Patterns().clear();
}

// SetSceneNode: the master 3D view (root node, full view) - the canvas later reuses the same node.
void UD3D11RenderDevice::WoTStrandsNoteView(FSceneNode* Frame)
{
	if (!Frame || Frame->Parent || Frame->X < 64 || Frame->Y < 64 || StrandPass.Drawn)
		return;
	StrandPass.Coords = Frame->Coords;
	memcpy(StrandPass.Proj, &SceneConstants.ObjectToProjection, sizeof(StrandPass.Proj));
	StrandPass.Viewport = SceneViewport;
	StrandPass.Focal = (Frame->FX * 0.5f) / std::max(RProjZ, 1e-4f);
	StrandPass.Level = Frame->Level;
	StrandPass.ViewValid = true;
}

void UD3D11RenderDevice::WoTStrandsDraw()
{
	WoTGpuFxMark(Context, true);		// M4.7.1: GPU time of the effects pass (sampled frames only)
	WoTStrandsDrawPass();
	WoTGpuFxMark(Context, false);
}

void UD3D11RenderDevice::WoTStrandsDrawPass()
{
	StrandPass.Drawn = true;
	StrandPass.Begun = false;
	StrandPass.Instances = StrandPass.Ribbons = StrandPass.Vertices = 0;
	GlobePass.Drawn = 0;
	if (!StrandPass.Ok || !StrandPass.ViewValid || !StrandPass.Level || GWoTLookOriginal)
		return;
	if (!WeaveStrands)
	{
		double T1 = WoTNowMs();
		WoTFlamesDraw();	// M4.7.1: nor do the flames
		WoTDistortDraw();	// M4.7: distortion does not depend on the strands being on
		if (StrandPass.Begun)
		{
			WoTStrandsRestoreScenePass();
			StrandPass.CpuMs += WoTNowMs() - T1;
		}
		return;
	}
	if (!WeaveStrands || GWoTLookOriginal || !StrandPass.Ok || !StrandPass.ViewValid || !StrandPass.Level)
		return;
	double T0 = WoTNowMs();
	StrandPass.Last.clear();
	StrandPass.LastVerts.clear();
	GlobePass.Last.clear();
	WoTGlobesDraw();	// M4.6.1: the Light Orb's globe first - the threads that form it are drawn over it
	WoTFlamesDraw();	// M4.7.1: fire volumes first - the threads that make the fire are drawn over it
	WoTStrandsDrawRibbons();
	if (StrandPass.Begun && StrandGlow && GlowPass.Ok)
		WoTGlowDraw();	// M4.7: their local glow
	WoTDistortDraw();	// M4.7: air pressure, heat, pressure rings (reads the scene so far, glow included)
	if (StrandPass.Begun)
	{
		WoTStrandsRestoreScenePass();
		StrandPass.CpuMs += WoTNowMs() - T0;
		StrandPass.FramesWith++;
	}
}

// Shared by the globes and the ribbons: everything queued so far belongs under them; the frame constants; one
// render target (scene colour), the scene depth buffer read-only, no input assembler. Once per frame, on demand.
bool UD3D11RenderDevice::WoTStrandsBegin()
{
	if (StrandPass.Begun)
		return true;
	StrandPass.Begun = true;
	DrawBatches();
	FrameCB Fc = {};
	memcpy(Fc.Proj, StrandPass.Proj, sizeof(Fc.Proj));
	const FCoords& C = StrandPass.Coords;
	bool Soft = WoTSoftDepthReady();
	Fc.CamOrigin = vec4(C.Origin.X, C.Origin.Y, C.Origin.Z, (float)(WoTNowMs() * 0.001));
	Fc.CamX = vec4(C.XAxis.X, C.XAxis.Y, C.XAxis.Z, StrandPass.Focal);
	Fc.CamY = vec4(C.YAxis.X, C.YAxis.Y, C.YAxis.Z, Soft ? 1.0f : 0.0f);
	Fc.CamZ = vec4(C.ZAxis.X, C.ZAxis.Y, C.ZAxis.Z, 4.0f);	// a ribbon (core + halo) is never narrower than 4 pixels
	// M4.6.1 (owner: "strange ribbons crossing the first-person camera"): a thread fades out before it reaches the
	// camera and is never wider than a few percent of the view; its core runs to white (luminous threads)
	Fc.Opt = vec4(StrandPass.NearFade[0], StrandPass.NearFade[1], std::max(6.0f, StrandPass.MaxWidth * StrandPass.Viewport.Height), StrandPass.WhiteCore);
	Fc.Opt2 = vec4(SceneBuffers.BlurLevels[0].Width > 0 ? (float)SceneBuffers.Width / SceneBuffers.BlurLevels[0].Width : 2.0f,
		StrandPass.Viewport.Width, StrandPass.Viewport.Height, 0.0f);
	Context->UpdateSubresource(StrandPass.Frame, 0, nullptr, &Fc, 0, 0);
	ID3D11RenderTargetView* Rt[1] = { SceneBuffers.ColorBufferView.get() };
	Context->OMSetRenderTargets(1, Rt, SceneBuffers.DepthBufferView);
	Context->IASetInputLayout(nullptr);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	ID3D11Buffer* NoVb[1] = { nullptr };
	UINT Zero = 0;
	Context->IASetVertexBuffers(0, 1, NoVb, &Zero, &Zero);
	Context->OMSetDepthStencilState(StrandPass.Depth, 0);
	Context->RSSetState(StrandPass.Raster);
	Context->RSSetViewports(1, &StrandPass.Viewport);
	return true;
}

void UD3D11RenderDevice::WoTStrandsDrawRibbons()
{
	Fields& F = SFields();
	if (!F.Ok)
		return;
	UObject* Found[MAX_INSTANCES];
	int N = WoTGatherFromLevel((ULevel*)StrandPass.Level, F.Class, Found, MAX_INSTANCES);
	bool Listed = N >= 0;
	if (N < 0)
	{
		N = 0;
		for (FObjectIterator It(F.Class); It && N < MAX_INSTANCES; ++It)
			Found[N++] = *It;
	}
	{
		// M4.6.1 diagnostic (process-only): WOT_TRACE_STRANDS=1 - what the gather finds, once a second
		static int Trace = -1;
		static double Next = 0.0;
		if (Trace < 0)
		{
			wchar_t B[8];
			Trace = GetEnvironmentVariableW(L"WOT_TRACE_STRANDS", B, 8) ? 1 : 0;
		}
		if (Trace && WoTNowMs() >= Next)
		{
			Next = WoTNowMs() + 1000.0;
			int SameLevel = 0, Alive = 0;
			for (int i = 0; i < N; i++)
			{
				BYTE* A = (BYTE*)Found[i];
				SameLevel += *(void**)(A + F.XLevel) == StrandPass.Level;
				Alive += *(float*)(A + F.Alpha) > 0.002f;
			}
			debugf(TEXT("WOTD3D11: strand trace listed=%d found=%d same-level=%d alpha>0=%d class=%p level=%p data=%d"), (INT)Listed, N, SameLevel, Alive,
				F.Class, StrandPass.Level, (INT)!!StrandPass.DataSRV);
		}
	}
	if (N == 0)
		return;
	if (!StrandPass.LoadTried)
	{
		StrandPass.LoadTried = true;
		LoadStrands(Device, StrandPass.Data, StrandPass.DataSRV);
	}
	if (!StrandPass.DataSRV)
		return;

	Instance Insts[MAX_INSTANCES];
	int NI = 0;
	for (int i = 0; i < N; i++)
	{
		BYTE* A = (BYTE*)Found[i];
		if (*(void**)(A + F.XLevel) != StrandPass.Level)
			continue;
		if (F.DeleteMe >= 0 && (*(DWORD*)(A + F.DeleteMe) & F.DeleteMask))
			continue;
		float Alpha = *(float*)(A + F.Alpha);
		if (!(Alpha > 0.002f))
			continue;
		const PatternRecord* R = FindPattern(*(INT*)(A + F.Pattern));
		if (!R)
			continue;
		FVector L = *(FVector*)(A + F.Location), X = *(FVector*)(A + F.AX), Y = *(FVector*)(A + F.AY), Z = *(FVector*)(A + F.AZ);
		FVector Tint = *(FVector*)(A + F.Tint);
		Instance& I = Insts[NI];
		I.C.O = vec4(L.X, L.Y, L.Z, *(float*)(A + F.Time));
		I.C.AX = vec4(X.X, X.Y, X.Z, std::min(Alpha, 4.0f));
		I.C.AY = vec4(Y.X, Y.Y, Y.Z, *(float*)(A + F.Seed));
		I.C.AZ = vec4(Z.X, Z.Y, Z.Z, (float)*(INT*)(A + F.Flags));
		I.C.Tint = vec4(Tint.X, Tint.Y, Tint.Z, std::max(*(float*)(A + F.Width), 0.01f));
		I.C.Pat[0] = R->PointsOff; I.C.Pat[1] = R->K; I.C.Pat[2] = R->S; I.C.Pat[3] = R->P;
		I.C.Pat2[0] = R->KeyOff; I.C.Pat2[1] = R->StrandOff; I.C.Pat2[2] = R->Loop; I.C.Pat2[3] = SEGMENTS_PER_POINT;
		I.C.Mat = vec4(R->Duration, R->KeyRate, R->Mat[0], R->Mat[1]);
		I.C.Mat2 = vec4(R->Mat[2], R->Mat[3], R->Mat[4], R->Mat[5]);
		I.C.Mat3 = vec4(std::max(R->Mat[6], 1.0f), R->Mat[7], 1.5f, 0.0f);
		I.C.Fil0 = vec4(R->Fil[0], R->Fil[1], R->Fil[2], R->Fil[3]);
		I.C.Fil1 = vec4(R->Fil[4], R->Fil[5], R->Fil[6], R->Fil[7]);
		I.C.Fil2 = vec4(R->Fil[8], 0.0f, 0.0f, 0.0f);
		I.Filaments = StrandFilaments ? (int)R->Fil[0] : 1;	// WOTSTRANDS FILAMENTS 0: the strands alone (quality / A-B)
		I.Verts = (int)R->S * ((int)R->P - 1) * SEGMENTS_PER_POINT * 6;
		StrandPass.Ribbons += (int)R->S * I.Filaments;
		StrandPass.Vertices += I.Verts * I.Filaments;
		NI++;
	}
	if (NI == 0)
		return;

	WoTStrandsBegin();
	bool Soft = WoTSoftDepthReady();
	ID3D11Buffer* Cbs[2] = { StrandPass.Frame.get(), StrandPass.Inst.get() };
	Context->VSSetShader(StrandPass.VS, nullptr, 0);
	Context->VSSetConstantBuffers(0, 2, Cbs);
	ID3D11ShaderResourceView* VsSrv[1] = { StrandPass.DataSRV.get() };
	Context->VSSetShaderResources(0, 1, VsSrv);
	Context->PSSetShader(StrandPass.PS, nullptr, 0);
	Context->PSSetConstantBuffers(0, 2, Cbs);
	ID3D11ShaderResourceView* PsSrv[2] = { StrandPass.DataSRV.get(), Soft ? AOPass.BaseSRV.get() : nullptr };
	Context->PSSetShaderResources(0, 2, PsSrv);
	Context->OMSetBlendState(StrandPass.Blend, nullptr, 0xffffffff);
	for (int i = 0; i < NI; i++)
	{
		Context->UpdateSubresource(StrandPass.Inst, 0, nullptr, &Insts[i].C, 0, 0);
		Context->DrawInstanced(Insts[i].Verts, Insts[i].Filaments, 0, 0);	// M4.7.1: one instance per filament
		GWoTStats.FrameDrawCalls++;
	}
	StrandPass.Last.assign((const uint8_t*)Insts, (const uint8_t*)(Insts + NI));	// M4.7: the glow pass draws them again
	StrandPass.LastVerts.clear();
	for (int i = 0; i < NI; i++)
		StrandPass.LastVerts.push_back(Insts[i].Verts | (Insts[i].Filaments << 24));
	StrandPass.Instances = NI;
	StrandPass.MaxInstances = std::max<long>(StrandPass.MaxInstances, NI);
	StrandPass.MaxRibbons = std::max<long>(StrandPass.MaxRibbons, StrandPass.Ribbons);
	StrandPass.MaxVertices = std::max<long>(StrandPass.MaxVertices, StrandPass.Vertices);
	if (StrandPass.Logged < 3)
	{
		StrandPass.Logged++;
		debugf(TEXT("WOTD3D11: strands drawn: %d instance(s), %d ribbon(s), %d vertices, soft=%d"), NI, StrandPass.Ribbons, StrandPass.Vertices, (INT)Soft);
	}
}

// M4.7 local glow: the frame's globes and ribbons again, glow shaders, into the half-resolution blur target; blurred at two
// radii (half and quarter resolution, the bloom pass's own blur); the sum added to the scene colour. Only the One Power
// glows - no threshold over the whole image, no global bloom.
void UD3D11RenderDevice::WoTGlowDraw()
{
	auto& L0 = SceneBuffers.BlurLevels[0];
	auto& L1 = SceneBuffers.BlurLevels[1];
	if (!L0.VTextureRTV || !L1.VTextureRTV || (StrandPass.Last.empty() && GlobePass.Last.empty()))
		return;
	double T0 = WoTNowMs();
	float Zero[4] = { 0, 0, 0, 0 };
	Context->ClearRenderTargetView(L0.VTextureRTV, Zero);
	ID3D11RenderTargetView* Rt[1] = { L0.VTextureRTV.get() };
	Context->OMSetRenderTargets(1, Rt, nullptr);
	D3D11_VIEWPORT Vp = {};
	Vp.Width = (float)L0.Width;
	Vp.Height = (float)L0.Height;
	Vp.MaxDepth = 1.0f;
	Context->RSSetViewports(1, &Vp);
	Context->OMSetBlendState(StrandPass.Blend, nullptr, 0xffffffff);
	bool Soft = WoTSoftDepthReady();
	ID3D11ShaderResourceView* Depth = Soft ? AOPass.BaseSRV.get() : nullptr;
	if (!GlobePass.Last.empty() && GlowPass.GlobePS)
	{
		ID3D11Buffer* Cbs[2] = { StrandPass.Frame.get(), GlobePass.Inst.get() };
		Context->VSSetShader(GlobePass.VS, nullptr, 0);
		Context->VSSetConstantBuffers(0, 2, Cbs);
		Context->PSSetShader(GlowPass.GlobePS, nullptr, 0);
		Context->PSSetConstantBuffers(0, 2, Cbs);
		ID3D11ShaderResourceView* Srv[2] = { nullptr, Depth };
		Context->PSSetShaderResources(0, 2, Srv);
		for (size_t i = 0; i + 64 <= GlobePass.Last.size(); i += 64)
		{
			Context->UpdateSubresource(GlobePass.Inst, 0, nullptr, GlobePass.Last.data() + i, 0, 0);
			Context->Draw(6, 0);
		}
	}
	if (!StrandPass.Last.empty() && GlowPass.StrandPS)
	{
		ID3D11Buffer* Cbs[2] = { StrandPass.Frame.get(), StrandPass.Inst.get() };
		Context->VSSetShader(StrandPass.VS, nullptr, 0);
		Context->VSSetConstantBuffers(0, 2, Cbs);
		ID3D11ShaderResourceView* VsSrv[1] = { StrandPass.DataSRV.get() };
		Context->VSSetShaderResources(0, 1, VsSrv);
		Context->PSSetShader(GlowPass.StrandPS, nullptr, 0);
		Context->PSSetConstantBuffers(0, 2, Cbs);
		ID3D11ShaderResourceView* Srv[2] = { StrandPass.DataSRV.get(), Depth };
		Context->PSSetShaderResources(0, 2, Srv);
		for (size_t i = 0; i < StrandPass.LastVerts.size(); i++)
		{
			Context->UpdateSubresource(StrandPass.Inst, 0, nullptr, StrandPass.Last.data() + i * sizeof(Instance), 0, 0);
			Context->DrawInstanced(StrandPass.LastVerts[i] & 0xffffff, std::max(StrandPass.LastVerts[i] >> 24, 1), 0, 0);
		}
	}
	ID3D11ShaderResourceView* NoSrv[2] = { nullptr, nullptr };
	Context->VSSetShaderResources(0, 1, NoSrv);
	Context->PSSetShaderResources(0, 2, NoSrv);

	// blur: the bloom pass's separable gaussian, near radius at half resolution, wide radius at quarter resolution
	BloomPushConstants Pc;
	ComputeBlurSamples(7, GlowRadius, Pc.SampleWeights);
	ID3D11Buffer* Vb[1] = { PresentPass.PPStepVertexBuffer.get() };
	UINT Stride = sizeof(vec2), Offset = 0;
	Context->IASetVertexBuffers(0, 1, Vb, &Stride, &Offset);
	Context->IASetInputLayout(PresentPass.PPStepLayout);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	Context->VSSetShader(PresentPass.PPStep, nullptr, 0);
	Context->RSSetState(PresentPass.RasterizerState);
	Context->OMSetDepthStencilState(PresentPass.DepthStencilState, 0);
	Context->OMSetBlendState(PresentPass.BlendState, nullptr, 0xffffffff);
	ID3D11SamplerState* Smp[1] = { GlowPass.Sampler.get() };
	Context->PSSetSamplers(0, 1, Smp);
	Context->UpdateSubresource(BloomPass.ConstantBuffer, 0, nullptr, &Pc, 0, 0);
	ID3D11Buffer* Bcb[1] = { BloomPass.ConstantBuffer.get() };
	Context->PSSetConstantBuffers(0, 1, Bcb);
	BlurStep(L0.VTextureSRV, L0.HTextureRTV, false);
	BlurStep(L0.HTextureSRV, L0.VTextureRTV, true);
	ID3D11ShaderResourceView* NoOne[1] = { nullptr };
	Context->PSSetShaderResources(0, 1, NoOne);
	Vp.Width = (float)L1.Width;
	Vp.Height = (float)L1.Height;
	Context->RSSetViewports(1, &Vp);
	ID3D11RenderTargetView* Rt1[1] = { L1.VTextureRTV.get() };
	Context->OMSetRenderTargets(1, Rt1, nullptr);
	Context->PSSetShader(BloomPass.Combine, nullptr, 0);
	ID3D11ShaderResourceView* Src0[1] = { L0.VTextureSRV.get() };
	Context->PSSetShaderResources(0, 1, Src0);
	Context->Draw(6, 0);
	Context->PSSetShaderResources(0, 1, NoOne);
	BlurStep(L1.VTextureSRV, L1.HTextureRTV, false);
	BlurStep(L1.HTextureSRV, L1.VTextureRTV, true);
	Context->PSSetShaderResources(0, 1, NoOne);

	// composite into the scene colour (additive), before the canvas: the HUD never glows
	vec4 W(GlowNear, GlowWide, GlowIntensity, 0.0f);
	Context->UpdateSubresource(GlowPass.Constants, 0, nullptr, &W, 0, 0);
	ID3D11Buffer* Gcb[1] = { GlowPass.Constants.get() };
	Context->PSSetConstantBuffers(0, 1, Gcb);
	Context->RSSetViewports(1, &StrandPass.Viewport);
	ID3D11RenderTargetView* Rtc[1] = { SceneBuffers.ColorBufferView.get() };
	Context->OMSetRenderTargets(1, Rtc, nullptr);
	Context->OMSetBlendState(StrandPass.Blend, nullptr, 0xffffffff);
	Context->PSSetShader(GlowPass.Composite, nullptr, 0);
	ID3D11ShaderResourceView* Both[2] = { L0.VTextureSRV.get(), L1.VTextureSRV.get() };
	Context->PSSetShaderResources(0, 2, Both);
	Context->Draw(6, 0);
	Context->PSSetShaderResources(0, 2, NoSrv);
	GWoTStats.FrameDrawCalls += 8;
	GlowPass.FramesWith++;
	GlowPass.CpuMs += WoTNowMs() - T0;
	if (GlowPass.Logged < 2)
	{
		GlowPass.Logged++;
		debugf(TEXT("WOTD3D11: glow drawn: %d ribbon instance(s), %d globe(s), target %dx%d / %dx%d"), (INT)StrandPass.LastVerts.size(),
			(INT)(GlobePass.Last.size() / 64), L0.Width, L0.Height, L1.Width, L1.Height);
	}
}

void UD3D11RenderDevice::WoTGlowCreate()
{
	GlowPass.Ok = false;
	try
	{
		CreatePixelShader(GlowPass.StrandPS, "GlowPass.StrandPS", "shaders/Strand.frag", { "GLOW" });
		CreatePixelShader(GlowPass.GlobePS, "GlowPass.GlobePS", "shaders/Globe.frag", { "GLOW" });
		CreatePixelShader(GlowPass.Composite, "GlowPass.Composite", "shaders/GlowComposite.frag");
		D3D11_BUFFER_DESC B = {};
		B.Usage = D3D11_USAGE_DEFAULT;
		B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		B.ByteWidth = 16;
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, GlowPass.Constants.TypedInitPtr()), "glow constants");
		D3D11_SAMPLER_DESC S = {};
		S.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
		S.AddressU = S.AddressV = S.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
		S.MaxLOD = D3D11_FLOAT32_MAX;
		ThrowIfFailed(Device->CreateSamplerState(&S, GlowPass.Sampler.TypedInitPtr()), "glow sampler");
		GlowPass.Ok = true;
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: local glow unavailable: %s"), to_utf16(E.what()).c_str());
	}
}

void UD3D11RenderDevice::WoTGlowRelease()
{
	if (GlowPass.FramesWith > 0)
		debugf(TEXT("WOTD3D11: exit glow frames-with=%d cpu=%.4fms per such frame"), (INT)GlowPass.FramesWith, GlowPass.CpuMs / GlowPass.FramesWith);
	GlowPass.StrandPS.reset();
	GlowPass.GlobePS.reset();
	GlowPass.Composite.reset();
	GlowPass.Constants.reset();
	GlowPass.Sampler.reset();
	GlowPass.Ok = false;
}

// Back to the scene pass as Lock set it up (the batches rebind shaders, textures, blend and depth themselves).
void UD3D11RenderDevice::WoTStrandsRestoreScenePass()
{
	ID3D11ShaderResourceView* NoSrv[2] = { nullptr, nullptr };
	Context->VSSetShaderResources(0, 1, NoSrv);
	Context->PSSetShaderResources(0, 2, NoSrv);
	ID3D11RenderTargetView* Views[3] = { SceneBuffers.ColorBufferView, SceneBuffers.HitBufferView, WoTDepthTarget() };
	ID3D11ShaderResourceView* NoDepth[1] = { nullptr };
	Context->PSSetShaderResources(10, 1, NoDepth);
	Context->OMSetRenderTargets(Views[2] ? 3 : 2, Views, SceneBuffers.DepthBufferView);
	SoftDepthBound = false;
	UINT Stride = sizeof(SceneVertex), Offset = 0;
	ID3D11Buffer* Vbs[1] = { ScenePass.VertexBuffer.get() };
	Context->IASetVertexBuffers(0, 1, Vbs, &Stride, &Offset);
	Context->IASetIndexBuffer(ScenePass.IndexBuffer, DXGI_FORMAT_R32_UINT, 0);
	Context->IASetInputLayout(ScenePass.InputLayout);
	Context->VSSetShader(ScenePass.VertexShader, nullptr, 0);
	ID3D11Buffer* Cb0[1] = { ScenePass.ConstantBuffer.get() };
	Context->VSSetConstantBuffers(0, 1, Cb0);
	ID3D11Buffer* Cb1[1] = { ScenePass.MaterialBuffer.get() };
	Context->PSSetConstantBuffers(1, 1, Cb1);
	WoTMoonShadowBind();
	WoTSpellShadowBind();
	Context->RSSetState(ScenePass.RasterizerState[SceneBuffers.Multisample > 1]);
	Context->RSSetViewports(1, &SceneViewport);
	D3D11_RECT Box = {};
	Box.right = CurrentSizeX;
	Box.bottom = CurrentSizeY;
	Context->RSSetScissorRects(1, &Box);
}

// WOTSTRANDS [0|1|RELOAD]
bool UD3D11RenderDevice::WoTStrandsExec(const TCHAR* Cmd, FOutputDevice& Ar)
{
	if (ParseCommand(&Cmd, TEXT("NEAR")))		// WOTSTRANDS NEAR <start> <end>: the near-camera fade (view depth, units)
	{
		StrandPass.NearFade[0] = std::max(0.0f, (float)appAtof(Cmd));
		while (*Cmd && *Cmd != ' ') Cmd++;
		StrandPass.NearFade[1] = std::max(StrandPass.NearFade[0] + 1.0f, (float)appAtof(Cmd));
	}
	else if (ParseCommand(&Cmd, TEXT("MAXWIDTH")))	// WOTSTRANDS MAXWIDTH <fraction of the view height>
		StrandPass.MaxWidth = std::max(0.002f, (float)appAtof(Cmd));
	else if (ParseCommand(&Cmd, TEXT("GLOW")))		// WOTSTRANDS GLOW <0|1> [intensity] [near] [wide] [radius] (M4.7 local glow)
	{
		StrandGlow = appAtoi(Cmd) ? 1 : 0;
		float V[4] = { GlowIntensity, GlowNear, GlowWide, GlowRadius };
		for (int i = 0; i < 4; i++)
		{
			while (*Cmd && *Cmd != ' ') Cmd++;
			while (*Cmd == ' ') Cmd++;
			if (*Cmd)
				V[i] = (float)appAtof(Cmd);
		}
		GlowIntensity = std::max(V[0], 0.0f);
		GlowNear = std::max(V[1], 0.0f);
		GlowWide = std::max(V[2], 0.0f);
		GlowRadius = std::min(std::max(V[3], 0.5f), 6.0f);
	}
	else if (ParseCommand(&Cmd, TEXT("DISTORT")))	// WOTSTRANDS DISTORT <0|1> [strength scale] (M4.7)
	{
		Distortion = appAtoi(Cmd) ? 1 : 0;
		while (*Cmd && *Cmd != ' ') Cmd++;
		while (*Cmd == ' ') Cmd++;
		if (*Cmd)
			DistortStrength = std::min(std::max((float)appAtof(Cmd), 0.0f), 3.0f);
	}
	else if (ParseCommand(&Cmd, TEXT("FILAMENTS")))	// WOTSTRANDS FILAMENTS <0|1> (M4.7.1): the fine threads round each strand
		StrandFilaments = appAtoi(Cmd) ? 1 : 0;
	else if (ParseCommand(&Cmd, TEXT("CORE")))		// WOTSTRANDS CORE <0..1>: how far the core runs to white
		StrandPass.WhiteCore = std::min(std::max((float)appAtof(Cmd), 0.0f), 1.0f);
	else if (ParseCommand(&Cmd, TEXT("RELOAD")))
	{
		StrandPass.LoadTried = true;
		LoadStrands(Device, StrandPass.Data, StrandPass.DataSRV);
	}
	else if (*Cmd)
		WeaveStrands = appAtoi(Cmd) ? 1 : 0;
	if (!StrandPass.LoadTried && StrandPass.Ok)
	{
		StrandPass.LoadTried = true;	// the co-op effects ask before their first strand: load now
		LoadStrands(Device, StrandPass.Data, StrandPass.DataSRV);
	}
	Ar.Logf(TEXT("strands=%d patterns=%d instances=%d ribbons=%d vertices=%d soft=%d look=%s near=%.0f-%.0f maxwidth=%.3f core=%.2f globes=%d glow=%d distort=%d filaments=%d"), (INT)(WeaveStrands && StrandPass.Ok), (INT)Patterns().size(),
		StrandPass.Instances, StrandPass.Ribbons, StrandPass.Vertices, (INT)WoTSoftDepthReady(), GWoTLookOriginal ? TEXT("original") : TEXT("remaster"),
		StrandPass.NearFade[0], StrandPass.NearFade[1], StrandPass.MaxWidth, StrandPass.WhiteCore, (GlobePass.Ok && GlobePass.Enabled) ? 1 : 0,
		(INT)(StrandGlow && GlowPass.Ok), (INT)(Distortion && DistortPass.Ok), (INT)StrandFilaments);
	return true;
}

#endif
