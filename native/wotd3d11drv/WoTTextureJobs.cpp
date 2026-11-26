// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
#include "Precomp.h"
#include "WoTTextureJobs.h"
#include "WoTMaterials.h"
#include "WoTHDTextures.h"
#include "WoTCompat.h"
#include "UD3D11RenderDevice.h"
#include "CachedTexture.h"
#include "TextureManager.h"

#ifdef WOT

#include <wincodec.h>
#include <cmath>
#pragma comment(lib, "windowscodecs.lib")
#pragma comment(lib, "ole32.lib")

long GWoTJobsQueued, GWoTJobsDone, GWoTJobsFromCache, GWoTJobsFailed, GWoTJobsDiscarded;
double GWoTJobsCreateMsMax;

enum { KIND_ALBEDO = 0, KIND_NORMAL = 1, KIND_ROUGHNESS = 2 };

// Plain data only (allocated with HeapAlloc, zero-initialised): shared between threads.
struct Job
{
	Job* Next;
	int Kind;
	wchar_t Png[MAX_PATH];
	wchar_t Name[160];          // engine path / material key, for the log
	// render-thread targets
	int Masked;
	unsigned long long CacheID;
	WoTMaterial* Material;
	CachedTexture* SyncTarget;
	bool Probe;
	// results (worker)
	bool Ok, FromCache;
	int W, H, Mips;
	DXGI_FORMAT Format;
	BYTE* Data;
	SIZE_T Size;
	UINT Offset[16], Pitch[16];
	double QueuedMs, StartMs, ReadMs, DecodeMs, MipsMs, FinishedMs;
	wchar_t Error[160];
};

static CRITICAL_SECTION GLock;
static bool GLockInit = false;
static Job* GQueue = nullptr;     // FIFO (head)
static Job* GDone = nullptr;      // completed, waiting for the render thread
static long GOutstanding = 0;     // queued + running + done-not-applied (render thread view)
static HANDLE GWake = nullptr, GThread = nullptr;
static volatile LONG GStop = 0;
static bool GAsync = true;
static double GBudgetMs = 4.0;
static bool GBC7 = false, GBC5 = false, GBC4 = false;
static float GToLin[256], GThr[256];

static double NowMs() { return WoTNowMs(); }

// ---------------------------------------------------------------------------------------------
// Pure helpers (worker-safe: no engine calls, no engine allocations)

static BYTE* AllocBytes(SIZE_T Bytes)
{
	return (BYTE*)VirtualAlloc(nullptr, Bytes, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
}

static void FreeBytes(BYTE*& P)
{
	if (P)
		VirtualFree(P, 0, MEM_RELEASE);
	P = nullptr;
}

static void Fail(Job* J, const wchar_t* Why)
{
	J->Ok = false;
	wcsncpy_s(J->Error, Why, _TRUNCATE);
	FreeBytes(J->Data);
}

static int GammaCode(float A)
{
	int Lo = 0, Hi = 255;	// same threshold search as WoTHDTextures.cpp (bit-identical mips)
	while (Lo < Hi)
	{
		int Mid = (Lo + Hi + 1) >> 1;
		if (A >= GThr[Mid]) Lo = Mid; else Hi = Mid - 1;
	}
	return Lo;
}

static void MipGamma(const uint32_t* Src, int W, int H, uint32_t* Dst)
{
	int W2 = Max(W / 2, 1), H2 = Max(H / 2, 1);
	for (int y = 0; y < H2; y++)
	{
		const uint32_t* R0 = &Src[(size_t)Min(2 * y, H - 1) * W];
		const uint32_t* R1 = &Src[(size_t)Min(2 * y + 1, H - 1) * W];
		for (int x = 0; x < W2; x++)
		{
			int X0 = Min(2 * x, W - 1), X1 = Min(2 * x + 1, W - 1);
			uint32_t P[4] = { R0[X0], R0[X1], R1[X0], R1[X1] };
			uint32_t Out = 0;
			for (int c = 0; c < 3; c++)
			{
				float Acc = GToLin[(P[0] >> (8 * c)) & 255] + GToLin[(P[1] >> (8 * c)) & 255]
					+ GToLin[(P[2] >> (8 * c)) & 255] + GToLin[(P[3] >> (8 * c)) & 255];
				Out |= (uint32_t)GammaCode(Acc / 4.0f) << (8 * c);
			}
			float Alpha = (float)(P[0] >> 24) + (float)(P[1] >> 24) + (float)(P[2] >> 24) + (float)(P[3] >> 24);
			Out |= (uint32_t)Clamp((int)(Alpha / 4.0f + 0.5f), 0, 255) << 24;
			Dst[(size_t)y * W2 + x] = Out;
		}
	}
}

// Linear 2x2 mips; normals renormalised (same as the M3.2 material loader).
static void MipLinear(const uint32_t* Src, int W, int H, uint32_t* Dst, bool Normal)
{
	int W2 = Max(W / 2, 1), H2 = Max(H / 2, 1);
	for (int y = 0; y < H2; y++)
		for (int x = 0; x < W2; x++)
		{
			float Acc[4] = {};
			for (int dy = 0; dy < 2; dy++)
				for (int dx = 0; dx < 2; dx++)
				{
					uint32_t P = Src[(size_t)Min(2 * y + dy, H - 1) * W + Min(2 * x + dx, W - 1)];
					for (int c = 0; c < 4; c++)
						Acc[c] += (float)((P >> (8 * c)) & 255);
				}
			for (int c = 0; c < 4; c++)
				Acc[c] /= 4.0f;
			if (Normal)
			{
				float V[3], L = 0;
				for (int c = 0; c < 3; c++) { V[c] = Acc[c] / 127.5f - 1.0f; L += V[c] * V[c]; }
				L = L > 1e-8f ? 1.0f / sqrtf(L) : 0.0f;
				for (int c = 0; c < 3; c++) Acc[c] = (V[c] * L + 1.0f) * 127.5f;
			}
			uint32_t Out = 0;
			for (int c = 0; c < 4; c++)
				Out |= (uint32_t)Clamp((int)(Acc[c] + 0.5f), 0, 255) << (8 * c);
			Dst[(size_t)y * W2 + x] = Out;
		}
}

static bool IsPow2(int V) { return V > 0 && (V & (V - 1)) == 0; }

static int FullMips(int W, int H)
{
	int N = 1;
	while (W > 1 || H > 1) { W = Max(W / 2, 1); H = Max(H / 2, 1); N++; }
	return N;
}

// --- baked DDS cache ---------------------------------------------------------------------------

#pragma pack(push, 1)
struct DdsPixelFormat { DWORD Size, Flags, FourCC, RGBBitCount, RMask, GMask, BMask, AMask; };
struct DdsHeader
{
	DWORD Size, Flags, Height, Width, PitchOrLinearSize, Depth, MipMapCount;
	DWORD Reserved1[11];
	DdsPixelFormat Pf;
	DWORD Caps, Caps2, Caps3, Caps4, Reserved2;
};
struct DdsDx10 { DWORD DxgiFormat, ResourceDimension, MiscFlag, ArraySize, MiscFlags2; };
#pragma pack(pop)

static const DWORD WOTC_MAGIC = 0x43544F57;	// "WOTC" in Reserved1[0]; [1] version; [2..3] PNG size; [4..5] PNG write time

static int BlockBytes(DXGI_FORMAT F)
{
	switch (F)
	{
	case DXGI_FORMAT_BC7_UNORM: case DXGI_FORMAT_BC5_UNORM: case DXGI_FORMAT_BC3_UNORM: return 16;
	case DXGI_FORMAT_BC1_UNORM: case DXGI_FORMAT_BC4_UNORM: return 8;
	default: return 0;	// uncompressed
	}
}

static bool FormatAllowed(int Kind, DXGI_FORMAT F)
{
	if (F == DXGI_FORMAT_R8G8B8A8_UNORM)
		return true;
	if (Kind == KIND_ALBEDO) return F == DXGI_FORMAT_BC7_UNORM && GBC7;
	if (Kind == KIND_NORMAL) return F == DXGI_FORMAT_BC5_UNORM && GBC5;
	return F == DXGI_FORMAT_BC4_UNORM && GBC4;
}

static bool ReadAll(HANDLE F, void* Dst, DWORD Bytes)
{
	DWORD Got = 0;
	return ReadFile(F, Dst, Bytes, &Got, nullptr) && Got == Bytes;
}

// Returns true when a valid, current cache file was read into J.
static bool TryReadDds(Job* J)
{
	wchar_t Dds[MAX_PATH];
	wcscpy_s(Dds, J->Png);
	size_t L = wcslen(Dds);
	if (L < 4 || _wcsicmp(Dds + L - 4, L".png") != 0)
		return false;
	wcscpy_s(Dds + L - 4, 5, L".dds");
	WIN32_FILE_ATTRIBUTE_DATA Src = {}, Cache = {};
	if (!GetFileAttributesExW(J->Png, GetFileExInfoStandard, &Src) || !GetFileAttributesExW(Dds, GetFileExInfoStandard, &Cache))
		return false;
	double T0 = NowMs();
	HANDLE F = CreateFileW(Dds, GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
	if (F == INVALID_HANDLE_VALUE)
		return false;
	bool Ok = false;
	DWORD Magic = 0;
	DdsHeader Hd = {};
	DdsDx10 Dx = {};
	do
	{
		if (!ReadAll(F, &Magic, 4) || Magic != 0x20534444 || !ReadAll(F, &Hd, sizeof(Hd)) || Hd.Size != 124)
			break;
		if (Hd.Reserved1[0] != WOTC_MAGIC || Hd.Reserved1[1] != 1 || Hd.Reserved1[2] != Src.nFileSizeLow || Hd.Reserved1[3] != Src.nFileSizeHigh
			|| Hd.Reserved1[4] != Src.ftLastWriteTime.dwLowDateTime || Hd.Reserved1[5] != Src.ftLastWriteTime.dwHighDateTime)
		{
			wcscpy_s(J->Error, L"stale or foreign cache (PNG size/time differ): PNG used");
			break;
		}
		if (!(Hd.Pf.Flags & 4) || Hd.Pf.FourCC != 0x30315844 || !ReadAll(F, &Dx, sizeof(Dx)) || Dx.ResourceDimension != 3 || Dx.ArraySize != 1)
			break;
		DXGI_FORMAT Fmt = (DXGI_FORMAT)Dx.DxgiFormat;
		int W = (int)Hd.Width, H = (int)Hd.Height, M = (int)Max<DWORD>(Hd.MipMapCount, 1);
		if (!IsPow2(W) || !IsPow2(H) || W > 4096 || H > 4096 || M != FullMips(W, H) || M > 16 || !FormatAllowed(J->Kind, Fmt))
		{
			wcscpy_s(J->Error, L"cache format/size not usable on this device: PNG used");
			break;
		}
		int BB = BlockBytes(Fmt);
		if (BB && (W < 4 || H < 4))
			break;
		SIZE_T Total = 0;
		for (int i = 0, w = W, h = H; i < M; i++, w = Max(w / 2, 1), h = Max(h / 2, 1))
		{
			UINT Pitch = BB ? (UINT)(Max((w + 3) / 4, 1) * BB) : (UINT)(w * 4);
			UINT Rows = BB ? (UINT)Max((h + 3) / 4, 1) : (UINT)h;
			J->Offset[i] = (UINT)Total;
			J->Pitch[i] = Pitch;
			Total += (SIZE_T)Pitch * Rows;
		}
		J->Data = AllocBytes(Total);
		if (!J->Data || !ReadAll(F, J->Data, (DWORD)Total))
		{
			FreeBytes(J->Data);
			break;
		}
		J->W = W; J->H = H; J->Mips = M; J->Format = Fmt; J->Size = Total;
		Ok = true;
	} while (false);
	CloseHandle(F);
	J->ReadMs = NowMs() - T0;
	if (Ok)
	{
		J->FromCache = true;
		J->Ok = true;
	}
	return Ok;
}

// --- PNG decode + mips -------------------------------------------------------------------------

static void DecodePng(Job* J, IWICImagingFactory* Factory)
{
	double T0 = NowMs();
	IWICBitmapDecoder* Decoder = nullptr;
	IWICBitmapFrameDecode* Frame = nullptr;
	IWICFormatConverter* Conv = nullptr;
	UINT W = 0, H = 0;
	if (wcsncmp(J->Png, L"vfx:", 4) == 0)
	{
		// M4.5 D4: an AssetPipeline flipbook frame (a cell of an atlas read in place, WoTHDTextures.cpp)
		int Fw = 0, Fh = 0;
		std::vector<uint32_t> Px;
		if (!WoTVfxCell(J->Png, Fw, Fh, Px) || !IsPow2(Fw) || !IsPow2(Fh))
		{
			Fail(J, L"vfx frame unavailable");
			J->DecodeMs = NowMs() - T0;
			return;
		}
		int M = FullMips(Fw, Fh);
		SIZE_T Total = 0;
		for (int i = 0, w = Fw, h = Fh; i < M; i++, w = Max(w / 2, 1), h = Max(h / 2, 1))
		{
			J->Offset[i] = (UINT)Total;
			J->Pitch[i] = (UINT)(w * 4);
			Total += (SIZE_T)w * h * 4;
		}
		J->Data = AllocBytes(Total);
		if (!J->Data)
		{
			Fail(J, L"out of memory");
			return;
		}
		memcpy(J->Data, Px.data(), (size_t)Fw * Fh * 4);
		J->W = Fw; J->H = Fh; J->Mips = M; J->Size = Total; J->Format = DXGI_FORMAT_R8G8B8A8_UNORM;
		J->DecodeMs = NowMs() - T0;
		T0 = NowMs();
		for (int i = 1, w = J->W, h = J->H; i < J->Mips; i++, w = Max(w / 2, 1), h = Max(h / 2, 1))
			MipGamma((const uint32_t*)(J->Data + J->Offset[i - 1]), w, h, (uint32_t*)(J->Data + J->Offset[i]));
		J->MipsMs = NowMs() - T0;
		J->Ok = true;
		return;
	}
	bool Ok = Factory
		&& SUCCEEDED(Factory->CreateDecoderFromFilename(J->Png, nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand, &Decoder))
		&& SUCCEEDED(Decoder->GetFrame(0, &Frame))
		&& SUCCEEDED(Factory->CreateFormatConverter(&Conv))
		&& SUCCEEDED(Conv->Initialize(Frame, GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone, nullptr, 0.0, WICBitmapPaletteTypeCustom))
		&& SUCCEEDED(Conv->GetSize(&W, &H));
	if (Ok && (!IsPow2((int)W) || !IsPow2((int)H) || W > 4096 || H > 4096 || (J->Kind != KIND_ALBEDO && (W < 4 || H < 4))))
	{
		Fail(J, L"not a power-of-two size <= 4096");
		Ok = false;
	}
	else if (Ok)
	{
		int M = FullMips((int)W, (int)H);
		SIZE_T Total = 0;
		for (int i = 0, w = (int)W, h = (int)H; i < M; i++, w = Max(w / 2, 1), h = Max(h / 2, 1))
		{
			J->Offset[i] = (UINT)Total;
			J->Pitch[i] = (UINT)(w * 4);
			Total += (SIZE_T)w * h * 4;
		}
		J->Data = AllocBytes(Total);
		Ok = J->Data && SUCCEEDED(Conv->CopyPixels(nullptr, W * 4, W * H * 4, J->Data));
		if (Ok)
		{
			J->W = (int)W; J->H = (int)H; J->Mips = M; J->Size = Total; J->Format = DXGI_FORMAT_R8G8B8A8_UNORM;
		}
		else
			Fail(J, L"decode failed");
	}
	else
		Fail(J, L"decode failed");
	if (Conv) Conv->Release();
	if (Frame) Frame->Release();
	if (Decoder) Decoder->Release();
	J->DecodeMs = NowMs() - T0;
	if (!Ok)
		return;
	T0 = NowMs();
	for (int i = 1, w = J->W, h = J->H; i < J->Mips; i++, w = Max(w / 2, 1), h = Max(h / 2, 1))
	{
		const uint32_t* Src = (const uint32_t*)(J->Data + J->Offset[i - 1]);
		uint32_t* Dst = (uint32_t*)(J->Data + J->Offset[i]);
		if (J->Kind == KIND_ALBEDO)
			MipGamma(Src, w, h, Dst);
		else
			MipLinear(Src, w, h, Dst, J->Kind == KIND_NORMAL);
	}
	if (J->Probe)
	{
		// WOT_HD_MIP_PROBE: false-colour mip levels for this exact override only (diagnostic).
		const uint32_t Colours[] = { 0xff0000ff, 0xff00ff00, 0xffff0000, 0xff00ffff, 0xffff00ff, 0xffffff00, 0xffffffff, 0xff808080 };
		for (int i = 0, w = J->W, h = J->H; i < J->Mips; i++, w = Max(w / 2, 1), h = Max(h / 2, 1))
		{
			uint32_t* P = (uint32_t*)(J->Data + J->Offset[i]);
			for (int k = 0; k < w * h; k++)
				P[k] = Colours[Min(i, 7)];
		}
	}
	J->MipsMs = NowMs() - T0;
	J->Ok = true;
}

static void Process(Job* J, IWICImagingFactory* Factory)
{
	J->StartMs = NowMs();
	if (!J->Probe && TryReadDds(J))
	{
		J->FinishedMs = NowMs();
		return;
	}
	DecodePng(J, Factory);
	J->FinishedMs = NowMs();
}

// Synchronous mode (AsyncTextureLoading=False): same work on the render thread.
static void ProcessSync(Job* J)
{
	HRESULT Co = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
	IWICImagingFactory* Factory = nullptr;
	CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&Factory));
	Process(J, Factory);
	if (Factory) Factory->Release();
	if (SUCCEEDED(Co)) CoUninitialize();
}

static DWORD WINAPI Worker(void*)
{
	HRESULT Co = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
	IWICImagingFactory* Factory = nullptr;
	CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&Factory));
	// below normal: never compete with the game/render thread
	SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
	while (!GStop)
	{
		WaitForSingleObject(GWake, 100);
		for (;;)
		{
			EnterCriticalSection(&GLock);
			Job* J = GQueue;
			if (J)
				GQueue = J->Next;
			LeaveCriticalSection(&GLock);
			if (!J || GStop)
			{
				if (J)
				{
					EnterCriticalSection(&GLock);	// put it back for the shutdown sweep
					J->Next = GQueue;
					GQueue = J;
					LeaveCriticalSection(&GLock);
				}
				break;
			}
			J->Next = nullptr;
			Process(J, Factory);
			EnterCriticalSection(&GLock);
			Job** Tail = &GDone;
			while (*Tail)
				Tail = &(*Tail)->Next;
			*Tail = J;
			LeaveCriticalSection(&GLock);
		}
	}
	if (Factory) Factory->Release();
	if (SUCCEEDED(Co)) CoUninitialize();
	return 0;
}

// ---------------------------------------------------------------------------------------------
// Render thread

static Job* NewJob(int Kind, const std::wstring& Png, const wchar_t* Name)
{
	Job* J = (Job*)HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof(Job));
	if (!J)
		return nullptr;
	J->Kind = Kind;
	wcsncpy_s(J->Png, Png.c_str(), _TRUNCATE);
	wcsncpy_s(J->Name, Name, _TRUNCATE);
	J->QueuedMs = NowMs();
	return J;
}

static void FreeJob(Job* J)
{
	FreeBytes(J->Data);
	HeapFree(GetProcessHeap(), 0, J);
}

void WoTJobsInit(UD3D11RenderDevice* R, bool Async, double BudgetMs)
{
	WoTJobsShutdown();
	for (int i = 0; i < 256; i++)
		GToLin[i] = powf(i / 255.0f, 2.2f);
	GThr[0] = -1.0f;
	for (int k = 1; k < 256; k++)
		GThr[k] = powf((k - 0.5f) / 255.0f, 2.2f);
	auto Supported = [&](DXGI_FORMAT F)
	{
		UINT S = 0;
		UINT Need = D3D11_FORMAT_SUPPORT_TEXTURE2D | D3D11_FORMAT_SUPPORT_SHADER_SAMPLE | D3D11_FORMAT_SUPPORT_MIP;
		return SUCCEEDED(R->Device->CheckFormatSupport(F, &S)) && (S & Need) == Need;
	};
	GBC7 = Supported(DXGI_FORMAT_BC7_UNORM);
	GBC5 = Supported(DXGI_FORMAT_BC5_UNORM);
	GBC4 = Supported(DXGI_FORMAT_BC4_UNORM);
	if (!GLockInit)
	{
		InitializeCriticalSection(&GLock);
		GLockInit = true;
	}
	GAsync = Async;
	GBudgetMs = Max(BudgetMs, 0.5);
	GStop = 0;
	if (GAsync)
	{
		GWake = CreateEventW(nullptr, FALSE, FALSE, nullptr);
		GThread = CreateThread(nullptr, 0, Worker, nullptr, 0, nullptr);
		if (!GThread)
			GAsync = false;
	}
	debugf(TEXT("WOTD3D11: texture jobs async=%d budget=%.1fms device formats BC7=%d BC5=%d BC4=%d"),
		(INT)GAsync, GBudgetMs, (INT)GBC7, (INT)GBC5, (INT)GBC4);
}

void WoTJobsShutdown()
{
	if (GThread)
	{
		InterlockedExchange(&GStop, 1);
		SetEvent(GWake);
		if (WaitForSingleObject(GThread, 5000) != WAIT_OBJECT_0)
			debugf(TEXT("WOTD3D11: texture worker did not stop in 5 s"));
		CloseHandle(GThread);
		GThread = nullptr;
	}
	if (GWake)
	{
		CloseHandle(GWake);
		GWake = nullptr;
	}
	if (GLockInit)
	{
		EnterCriticalSection(&GLock);
		for (Job* L : { GQueue, GDone })
			while (L)
			{
				Job* N = L->Next;
				FreeJob(L);
				L = N;
			}
		GQueue = GDone = nullptr;
		LeaveCriticalSection(&GLock);
	}
	GOutstanding = 0;
}

static void Enqueue(Job* J)
{
	GWoTJobsQueued++;
	GOutstanding++;
	EnterCriticalSection(&GLock);
	Job** Tail = &GQueue;
	while (*Tail)
		Tail = &(*Tail)->Next;
	*Tail = J;
	LeaveCriticalSection(&GLock);
	SetEvent(GWake);
}

static bool CreateGpu(UD3D11RenderDevice* R, Job* J, ComPtr<ID3D11Texture2D>& Tex, ComPtr<ID3D11ShaderResourceView>& View, double& CreateMs)
{
	double T0 = NowMs();
	D3D11_TEXTURE2D_DESC Desc = {};
	Desc.Usage = D3D11_USAGE_DEFAULT;
	Desc.BindFlags = D3D11_BIND_SHADER_RESOURCE;
	Desc.Width = J->W;
	Desc.Height = J->H;
	Desc.MipLevels = J->Mips;
	Desc.ArraySize = 1;
	Desc.Format = J->Format;	// linear UNORM formats only: the original shading has no sRGB decode
	Desc.SampleDesc.Count = 1;
	D3D11_SUBRESOURCE_DATA Init[16] = {};
	for (int i = 0; i < J->Mips; i++)
	{
		Init[i].pSysMem = J->Data + J->Offset[i];
		Init[i].SysMemPitch = J->Pitch[i];
	}
	bool Ok = SUCCEEDED(R->Device->CreateTexture2D(&Desc, Init, Tex.TypedInitPtr()))
		&& SUCCEEDED(R->Device->CreateShaderResourceView(Tex, nullptr, View.TypedInitPtr()));
	CreateMs = NowMs() - T0;
	GWoTJobsCreateMsMax = Max(GWoTJobsCreateMsMax, CreateMs);
	GWoTStats.FrameLoads++;
	GWoTStats.FrameLoadMs += CreateMs;
	if (Ok)
	{
		GWoTStats.OnTextureCreate(J->W, J->H, J->Mips);
		R->Stats.Uploads++;
	}
	return Ok;
}

static const wchar_t* FormatName(DXGI_FORMAT F)
{
	switch (F)
	{
	case DXGI_FORMAT_BC7_UNORM: return L"BC7";
	case DXGI_FORMAT_BC5_UNORM: return L"BC5";
	case DXGI_FORMAT_BC4_UNORM: return L"BC4";
	case DXGI_FORMAT_R8G8B8A8_UNORM: return L"RGBA8";
	default: return L"?";
	}
}

static void LogDone(Job* J, double CreateMs, const wchar_t* Result)
{
	static const wchar_t* Kinds[] = { L"albedo", L"normal", L"roughness" };
	debugf(TEXT("WOTD3D11: HD load %s kind=%s %s source=%s format=%s size=%dx%d mips=%d bytes=%d wait=%.3fms read=%.3fms decode=%.3fms mips=%.3fms create=%.3fms async=%d %s"),
		J->Name, Kinds[J->Kind], Result, J->FromCache ? L"dds" : L"png", FormatName(J->Format), J->W, J->H, J->Mips, (INT)J->Size,
		J->StartMs - J->QueuedMs, J->ReadMs, J->DecodeMs, J->MipsMs, CreateMs, (INT)GAsync, J->Error);
}

// Completes a finished job on the render thread. Returns the GPU creation time.
static double Apply(UD3D11RenderDevice* R, Job* J)
{
	double CreateMs = 0.0;
	if (!J->Ok)
	{
		GWoTJobsFailed++;
		LogDone(J, 0.0, L"FAILED");
	}
	if (J->Kind == KIND_ALBEDO)
	{
		CachedTexture* Tex = J->SyncTarget ? J->SyncTarget : R->Textures->FindCached(J->Masked, J->CacheID);
		if (!J->Ok)
		{
			if (!J->SyncTarget) GWoTHDFailed++;
		}
		else if (!Tex || Tex->IsOverride)
		{
			GWoTJobsDiscarded++;
			LogDone(J, 0.0, L"discarded (texture no longer cached)");
		}
		else
		{
			ComPtr<ID3D11Texture2D> T;
			ComPtr<ID3D11ShaderResourceView> V;
			if (CreateGpu(R, J, T, V, CreateMs))
			{
				Tex->Texture = T;
				Tex->View = V;
				Tex->IsOverride = true;
				Tex->DummyMipmapCount = 0;
				GWoTHDLoaded++;
				GWoTJobsDone++;
				GWoTJobsFromCache += J->FromCache;
				LogDone(J, CreateMs, L"ok");
			}
			else
			{
				GWoTJobsFailed++;
				LogDone(J, CreateMs, L"CreateTexture2D failed");
			}
		}
	}
	else if (WoTMaterial* M = J->Material)
	{
		if (J->Ok)
		{
			auto* C = new CachedTexture();
			if (CreateGpu(R, J, C->Texture, C->View, CreateMs))
			{
				C->IsOverride = true;
				if (J->Kind == KIND_NORMAL)
				{
					delete M->Normal;
					M->Normal = C;
					M->NormalTwoChannel = J->Format == DXGI_FORMAT_BC5_UNORM;
				}
				else
				{
					delete M->Roughness;
					M->Roughness = C;
				}
				GWoTJobsDone++;
				GWoTJobsFromCache += J->FromCache;
				LogDone(J, CreateMs, L"ok");
			}
			else
			{
				delete C;
				GWoTJobsFailed++;
				LogDone(J, CreateMs, L"CreateTexture2D failed");
			}
		}
		if (--M->PendingJobs <= 0)
		{
			M->PendingJobs = 0;
			M->Loaded = true;
			M->LoadFailed = !M->Normal;
			M->LoadMs = NowMs() - M->RequestedAtMs;
			debugf(TEXT("WOTD3D11: material %s loaded normal=%d (%s) roughness=%d after %.3fms (request to GPU, async=%d)"),
				M->Key.c_str(), M->Normal != nullptr, M->NormalTwoChannel ? L"BC5 xy" : L"xyz", M->Roughness != nullptr, M->LoadMs, (INT)GAsync);
		}
	}
	return CreateMs;
}

bool WoTJobsRequestAlbedo(UD3D11RenderDevice* R, CachedTexture* Tex, const FTextureInfo& Info, const std::wstring& File, int Masked)
{
	Job* J = NewJob(KIND_ALBEDO, File, Info.Texture->GetPathName());
	if (!J)
		return false;
	J->Masked = Masked;
	J->CacheID = Info.CacheID;
	wchar_t Probe[512] = {};
	J->Probe = GetEnvironmentVariableW(L"WOT_HD_MIP_PROBE", Probe, 512) > 0 && _wcsicmp(Probe, Info.Texture->GetPathName()) == 0;
	if (J->Probe)
		debugf(TEXT("WOTD3D11: DIAGNOSTIC mip colours enabled for %s (mip0 red)"), Info.Texture->GetPathName());
	if (GAsync)
	{
		Enqueue(J);
		return false;
	}
	J->SyncTarget = Tex;
	ProcessSync(J);
	bool Done = false;
	if (J->Ok)
	{
		Apply(R, J);
		Done = Tex->IsOverride;
	}
	else
	{
		GWoTHDFailed++;
		LogDone(J, 0.0, L"FAILED");
	}
	FreeJob(J);
	return Done;
}

void WoTJobsRequestMaterial(UD3D11RenderDevice* R, WoTMaterial& M)
{
	struct { int Kind; const std::wstring* File; } Maps[] = { { KIND_NORMAL, &M.NormalFile }, { KIND_ROUGHNESS, &M.RoughnessFile } };
	M.PendingJobs = 0;
	for (auto& Mp : Maps)
		if (!Mp.File->empty())
			M.PendingJobs++;
	for (auto& Mp : Maps)
	{
		if (Mp.File->empty())
			continue;
		Job* J = NewJob(Mp.Kind, *Mp.File, M.Key.c_str());
		if (!J)
		{
			M.PendingJobs--;
			continue;
		}
		J->Material = &M;
		if (GAsync)
			Enqueue(J);
		else
		{
			ProcessSync(J);
			Apply(R, J);
			FreeJob(J);
		}
	}
	if (M.PendingJobs <= 0 && !M.Loaded)
	{
		M.Loaded = true;
		M.LoadFailed = !M.Normal;
	}
}

void WoTJobsPump(UD3D11RenderDevice* R)
{
	if (!GAsync || !GOutstanding)
		return;
	double T0 = NowMs();
	for (;;)
	{
		EnterCriticalSection(&GLock);
		Job* J = GDone;
		if (J)
			GDone = J->Next;
		LeaveCriticalSection(&GLock);
		if (!J)
			break;
		J->Next = nullptr;
		Apply(R, J);
		FreeJob(J);
		GOutstanding--;
		if (NowMs() - T0 >= GBudgetMs)
			break;	// the rest next frame
	}
}

bool WoTJobsBusy() { return GOutstanding > 0; }

#endif
