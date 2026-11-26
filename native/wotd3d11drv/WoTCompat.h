// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// WoT-specific glue for the D3D11 render device. WoT's engine is Unreal 226 plus Legend
// extensions: the Core/Engine classes the device touches have the 226 layout up to the fields it
// reads, but script-declared actor classes (APlayerPawn etc.) and UClient do not. Anything outside
// the verified set is resolved here by name through the engine's own reflection data instead of
// header offsets.
#pragma once

#ifdef WOT

// tan(FOV/2) of the frame, from the engine's projection (FSceneNode::Proj.Z = FX2 / tan(FOV/2)),
// so APlayerPawn::FovAngle (whose offset differs in WoT) is never read.
float WoTFovTan(const FSceneNode* Frame);

// UClient::Brightness through the property system (0..1, 0.5 if it cannot be resolved).
float WoTClientBrightness(UViewport* Viewport);

// The game never renders orthographic views (editor only).
inline bool WoTIsOrtho(UViewport*) { return false; }

// Logs the offsets of URenderDevice/UClient config properties as the engine registered them
// next to our header offsets, so a layout mismatch shows up in the first run.
void WoTLogLayout(URenderDevice* Device);

// Sets a URenderDevice boolean capability through the property system when the engine knows it
// (offset and bit mask come from the engine). Returns false if the property does not exist.
bool WoTSetDeviceBool(URenderDevice* Device, const TCHAR* Name, bool Value);

// Evidence for tests: frame times, texture sizes really created on the GPU, GPU memory.
// Written to the game log (prefix "WOTD3D11:") periodically and at exit.
struct WoTStats
{
	LONGLONG Freq = 0, Last = 0, Start = 0;
	long Frames = 0;
	double SumMs = 0.0, MaxMs = 0.0;
	long FrameHist[1000] = {};   // 0.1 ms buckets up to 100 ms
	long UploadsByLog2[16] = {}; // level-0 width of created GPU textures
	int MaxU = 0, MaxV = 0;
	long Uploads = 0, Updates = 0;
	FPlane LastFlashScale, LastFlashFog;
	long Surfaces = 0, WithLightmap = 0, WithMacro = 0, WithDetail = 0, WithFog = 0, Unlit = 0;
	int LightmapFormat = -1, LightmapMaxU = 0;
	long FlagBits[3][32] = {}; // PolyFlags bits per call type: 0 complex surface, 1 gouraud, 2 tile
	long InfoBits[8] = {};     // FTextureInfo bitfield word (offset 76) bits seen on textures

	void OnDraw(int Kind, DWORD PolyFlags) { for (int b = 0; b < 32; b++) if (PolyFlags & (1u << b)) FlagBits[Kind][b]++; }
	void OnTextureInfo(const FTextureInfo* Info) { DWORD W = *(const DWORD*)((const BYTE*)Info + 76); for (int b = 0; b < 8; b++) if (W & (1u << b)) InfoBits[b]++; }

	void OnSurface(const FTextureInfo* Lightmap, const FTextureInfo* Macro, const FTextureInfo* Detail, const FTextureInfo* Fog, DWORD PolyFlags);

	void OnPresent();
	void OnTextureCreate(int USize, int VSize, int NumMips);
	void OnTextureUpdate() { Updates++; }
	void Report(const TCHAR* Why, struct ID3D11Device* Device);
	double Percentile(double P) const;

	// M3.3 profiling: CPU work per frame = frame interval minus the time spent waiting in
	// Present (vsync) and in the frame limiter; GPU render span per sampled frame; draw calls;
	// frames longer than SpikeMs are logged with what happened during them.
	double WaitMs = 0.0;                 // waits inside the current frame interval
	long BusyHist[1000] = {};            // 0.1 ms buckets
	long GpuHist[2000] = {};             // 0.01 ms buckets up to 20 ms
	long GpuCount = 0;
	long DrawCalls = 0, DrawCallsMax = 0, FrameDrawCalls = 0;
	long Spikes = 0;
	double SpikeMs = 40.0;
	long FrameLoads = 0;                 // texture/material GPU creations applied this frame
	double FrameLoadMs = 0.0;
	void OnWait(double Ms) { WaitMs += Ms; }
	void OnGpuSample(double Ms) { GpuHist[Min(1999, (int)(Ms * 100.0))]++; GpuCount++; }
	long GpuFxHist[2000] = {};           // M4.7.1: the effects pass of the sampled frames, 0.01 ms buckets
	long GpuFxCount = 0;
	double GpuFxMax = 0.0;
	void OnGpuFxSample(double Ms) { GpuFxHist[Min(1999, (int)(Ms * 100.0))]++; GpuFxCount++; GpuFxMax = Max(GpuFxMax, Ms); }
	static double HistPercentile(const long* Hist, int Buckets, double Scale, long Count, double P);
};
extern WoTStats GWoTStats;

// Opt-in timestamp queries (WOT_GPU_TIMING=1), polled without flushing or waiting.
void WoTGpuBegin(ID3D11Device* Device, ID3D11DeviceContext* Context);
void WoTGpuEnd(ID3D11DeviceContext* Context);
void WoTGpuFxMark(ID3D11DeviceContext* Context, bool Begin);
void WoTGpuRelease();

// Sleeps/spins so frames are at least 1/FPSLimit apart (WoT runs too fast above ~200 fps).
// Returns the milliseconds spent waiting.
double WoTFrameLimit(int FPSLimit);

// Seconds-resolution helper for profiling (QueryPerformanceCounter in milliseconds).
double WoTNowMs();

// Bring-up diagnostics: own log file WoTD3D11Drv.log + first-chance exception logger.
void WoTInstallDiagnostics(HMODULE Self);
void WoTDiag(const wchar_t* Fmt, ...);
void WoTLogCallers(const wchar_t* What);
INT WoTPropertyOffset(UObject* Obj, const TCHAR* Name);

#endif
