// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
#include "Precomp.h"
#include "WoTCompat.h"
#include "WoTHDTextures.h"
#include <mmsystem.h>
#include <psapi.h>
#pragma comment(lib, "winmm.lib")
#pragma comment(lib, "psapi.lib")

#ifdef WOT

static UProperty* FindProp(UClass* Class, const TCHAR* Name)
{
	for (UClass* C = Class; C; C = C->GetSuperClass())
	{
		if (UProperty* P = FindObject<UProperty>(C, Name))
			return P;
	}
	return nullptr;
}

float WoTFovTan(const FSceneNode* Frame)
{
	if (Frame->Proj.Z > 0.0f && Frame->FX > 0.0f)
		return Frame->FX * 0.5f / Frame->Proj.Z;
	return 1.0f; // 90 degrees
}

float WoTClientBrightness(UViewport* Viewport)
{
	static INT Offset = -2; // -2 = not looked up yet, -1 = unknown
	UClient* Client = Viewport ? Viewport->GetOuterUClient() : nullptr;
	if (!Client)
		return 0.5f;
	if (Offset == -2)
	{
		UProperty* P = FindProp(Client->GetClass(), TEXT("Brightness"));
		Offset = (P && P->Offset > 0 && P->Offset + 4 <= (INT)Client->GetClass()->GetPropertiesSize()) ? P->Offset : -1;
		debugf(TEXT("WoTD3D11Drv: UClient.Brightness offset %d (Unreal 226 header %d)"), Offset, (INT)STRUCT_OFFSET(UClient, Brightness));
	}
	if (Offset < 0)
		return 0.5f;
	float Value = *(const FLOAT*)((const BYTE*)Client + Offset);
	return (Value >= 0.0f && Value <= 1.0f) ? Value : 0.5f;
}

bool WoTSetDeviceBool(URenderDevice* Device, const TCHAR* Name, bool Value)
{
	UBoolProperty* P = Cast<UBoolProperty>(FindProp(Device->GetClass(), Name));
	if (!P)
		return false;
	DWORD* Field = (DWORD*)((BYTE*)Device + P->Offset);
	*Field = Value ? (*Field | P->BitMask) : (*Field & ~P->BitMask);
	return true;
}

void WoTLogLayout(URenderDevice* Device)
{
	struct { const TCHAR* Name; INT HeaderOffset; } Fields[] =
	{
#define F(x) { TEXT(#x), (INT)STRUCT_OFFSET(URenderDevice, x) }
		F(SpanBased), F(FullscreenOnly), F(SupportsFogMaps), F(SupportsDistanceFog),
		F(VolumetricLighting), F(ShinySurfaces), F(Coronas), F(HighDetailActors), F(SupportsTC),
		F(PrecacheOnFlip), F(SupportsLazyTextures), F(PrefersDeferredLoad),
#undef F
		{ TEXT("DetailTextures"), -1 }, { TEXT("Translucency"), -1 }
	};
	debugf(TEXT("WoTD3D11Drv: sizeof(URenderDevice)=%d sizeof(UViewport)=%d sizeof(UClient)=%d class PropertiesSize=%d"),
		(INT)sizeof(URenderDevice), (INT)sizeof(UViewport), (INT)sizeof(UClient), (INT)Device->GetClass()->GetPropertiesSize());
	for (auto& F : Fields)
	{
		UProperty* P = FindProp(Device->GetClass(), F.Name);
		UBoolProperty* B = Cast<UBoolProperty>(P);
		debugf(TEXT("WoTD3D11Drv: URenderDevice.%s engine offset %d mask 0x%x, header offset %d"), F.Name,
			P ? P->Offset : -1, B ? (DWORD)B->BitMask : 0u, F.HeaderOffset);
	}
}

WoTStats GWoTStats;

namespace {
	ID3D11Query* GpuDisjoint = nullptr;
	ID3D11Query* GpuStart = nullptr;
	ID3D11Query* GpuEnd = nullptr;
	ID3D11Query* GpuFxStart = nullptr;	// M4.7.1: the One Power effects pass (strands, globes, glow, distortion, flames)
	ID3D11Query* GpuFxEnd = nullptr;
	bool GpuFxMarked = false, GpuFxPending = false;
	bool GpuPending = false, GpuActive = false;
	long GpuFrames = 0, GpuSamples = 0;
	double GpuSum = 0, GpuMax = 0;
}

void WoTGpuBegin(ID3D11Device* Device, ID3D11DeviceContext* Context)
{
	wchar_t Enabled[8] = {};
	if (!GetEnvironmentVariableW(L"WOT_GPU_TIMING", Enabled, 8) || Enabled[0] != L'1')
		return;
	if (!GpuDisjoint)
	{
		D3D11_QUERY_DESC Desc = { D3D11_QUERY_TIMESTAMP_DISJOINT, 0 };
		if (FAILED(Device->CreateQuery(&Desc, &GpuDisjoint))) return;
		Desc.Query = D3D11_QUERY_TIMESTAMP;
		if (FAILED(Device->CreateQuery(&Desc, &GpuStart)) || FAILED(Device->CreateQuery(&Desc, &GpuEnd))
			|| FAILED(Device->CreateQuery(&Desc, &GpuFxStart)) || FAILED(Device->CreateQuery(&Desc, &GpuFxEnd)))
		{
			WoTGpuRelease();
			return;
		}
	}
	if (GpuPending)
	{
		D3D11_QUERY_DATA_TIMESTAMP_DISJOINT D = {};
		UINT64 A = 0, B = 0;
		if (Context->GetData(GpuDisjoint, &D, sizeof(D), D3D11_ASYNC_GETDATA_DONOTFLUSH) == S_OK &&
			Context->GetData(GpuStart, &A, sizeof(A), D3D11_ASYNC_GETDATA_DONOTFLUSH) == S_OK &&
			Context->GetData(GpuEnd, &B, sizeof(B), D3D11_ASYNC_GETDATA_DONOTFLUSH) == S_OK)
		{
			GpuPending = false;
			UINT64 FA = 0, FB = 0;
			bool Fx = GpuFxPending && Context->GetData(GpuFxStart, &FA, sizeof(FA), D3D11_ASYNC_GETDATA_DONOTFLUSH) == S_OK && Context->GetData(GpuFxEnd, &FB, sizeof(FB), D3D11_ASYNC_GETDATA_DONOTFLUSH) == S_OK;
			if (!D.Disjoint && D.Frequency && Fx && FB >= FA)
				GWoTStats.OnGpuFxSample((FB - FA) * 1000.0 / D.Frequency);
			else if (!D.Disjoint && D.Frequency && !GpuFxPending)
				GWoTStats.OnGpuFxSample(0.0);
			GpuFxPending = false;
			if (!D.Disjoint && D.Frequency && B >= A)
			{
				double Ms = (B-A) * 1000.0 / D.Frequency;
				GpuSum += Ms;
				GpuMax = Max(GpuMax, Ms);
				GpuSamples++;
				GWoTStats.OnGpuSample(Ms);
			}
		}
	}
	wchar_t Every[8] = {};
	int Period = GetEnvironmentVariableW(L"WOT_GPU_TIMING_EVERY", Every, 8) ? Max(_wtoi(Every), 1) : 30;
	if (!GpuPending && (++GpuFrames % Period) == 0)
	{
		Context->Begin(GpuDisjoint);
		Context->End(GpuStart);
		GpuActive = true;
	}
}

// M4.7.1: brackets the effects pass of a sampled frame (no-op on frames that are not sampled)
void WoTGpuFxMark(ID3D11DeviceContext* Context, bool Begin)
{
	if (!GpuActive || !GpuFxStart)
		return;
	if (Begin && !GpuFxMarked)
	{
		Context->End(GpuFxStart);
		GpuFxMarked = true;
	}
	else if (!Begin && GpuFxMarked)
	{
		Context->End(GpuFxEnd);
		GpuFxMarked = false;
		GpuFxPending = true;
	}
}

void WoTGpuEnd(ID3D11DeviceContext* Context)
{
	if (!GpuActive) return;
	if (GpuFxMarked)
		WoTGpuFxMark(Context, false);
	Context->End(GpuEnd);
	Context->End(GpuDisjoint);
	GpuActive = false;
	GpuPending = true;
}

void WoTGpuRelease()
{
	if (GpuDisjoint) GpuDisjoint->Release();
	if (GpuStart) GpuStart->Release();
	if (GpuEnd) GpuEnd->Release();
	if (GpuFxStart) GpuFxStart->Release();
	if (GpuFxEnd) GpuFxEnd->Release();
	GpuDisjoint = GpuStart = GpuEnd = GpuFxStart = GpuFxEnd = nullptr;
	GpuFxMarked = GpuFxPending = false;
	GpuActive = GpuPending = false;
}

void WoTStats::OnPresent()
{
	LARGE_INTEGER Now;
	QueryPerformanceCounter(&Now);
	if (!Freq)
	{
		LARGE_INTEGER F;
		QueryPerformanceFrequency(&F);
		Freq = F.QuadPart;
		Start = Last = Now.QuadPart;
		return;
	}
	double Ms = (Now.QuadPart - Last) * 1000.0 / Freq;
	Last = Now.QuadPart;
	Frames++;
	SumMs += Ms;
	if (Ms > MaxMs)
		MaxMs = Ms;
	FrameHist[Min(999, (int)(Ms * 10.0))]++;
	double Busy = Max(Ms - WaitMs, 0.0);
	BusyHist[Min(999, (int)(Busy * 10.0))]++;
	DrawCalls += FrameDrawCalls;
	DrawCallsMax = Max(DrawCallsMax, FrameDrawCalls);
	if (Ms > SpikeMs && Frames > 1)
	{
		Spikes++;
		if (Spikes <= 40)
			debugf(TEXT("WOTD3D11: spike frame=%d interval=%.1fms busy=%.1fms waits=%.1fms draws=%d gpu-creations=%d (%.1fms) uploads=%d"),
				(INT)Frames, Ms, Busy, WaitMs, (INT)FrameDrawCalls, (INT)FrameLoads, FrameLoadMs, (INT)Uploads);
	}
	WaitMs = 0.0;
	FrameDrawCalls = 0;
	FrameLoads = 0;
	FrameLoadMs = 0.0;
}

double WoTStats::HistPercentile(const long* Hist, int Buckets, double Scale, long Count, double P)
{
	long Want = (long)(Count * P), Seen = 0;
	for (int i = 0; i < Buckets; i++)
	{
		Seen += Hist[i];
		if (Seen > Want)
			return (i + 0.5) / Scale;
	}
	return Buckets / Scale;
}

double WoTNowMs()
{
	LARGE_INTEGER C, F;
	QueryPerformanceCounter(&C);
	QueryPerformanceFrequency(&F);
	return C.QuadPart * 1000.0 / F.QuadPart;
}

double WoTStats::Percentile(double P) const
{
	long Want = (long)(Frames * P), Seen = 0;
	for (int i = 0; i < 1000; i++)
	{
		Seen += FrameHist[i];
		if (Seen > Want)
			return (i + 0.5) / 10.0;
	}
	return 100.0;
}

void WoTStats::OnTextureCreate(int USize, int VSize, int NumMips)
{
	Uploads++;
	int Lg = 0;
	while ((1 << (Lg + 1)) <= USize && Lg < 15)
		Lg++;
	UploadsByLog2[Lg]++;
	if ((long long)USize * VSize > (long long)MaxU * MaxV)
	{
		MaxU = USize;
		MaxV = VSize;
	}
}

void WoTStats::OnSurface(const FTextureInfo* Lightmap, const FTextureInfo* Macro, const FTextureInfo* Detail, const FTextureInfo* Fog, DWORD PolyFlags)
{
	Surfaces++;
	if (Lightmap)
	{
		WithLightmap++;
		LightmapFormat = Lightmap->Format;
		LightmapMaxU = Max(LightmapMaxU, (int)Lightmap->USize);
	}
	if (Macro) WithMacro++;
	if (Detail) WithDetail++;
	if (Fog) WithFog++;
	if (PolyFlags & PF_Unlit) Unlit++;
}

void WoTStats::Report(const TCHAR* Why, ID3D11Device* Device)
{
	if (GpuSamples)
		debugf(TEXT("WOTD3D11: %s gpu-timestamp samples=%d mean=%.3fms max=%.3fms (render span, excludes Present/cap)"),
			Why, (INT)GpuSamples, GpuSum/GpuSamples, GpuMax);
	TCHAR Sizes[256] = TEXT("");
	for (int i = 0; i < 16; i++)
		if (UploadsByLog2[i])
			appSprintf(Sizes + appStrlen(Sizes), TEXT(" %d:%d"), 1 << i, (INT)UploadsByLog2[i]);
	double Avg = Frames ? SumMs / Frames : 0.0;
	debugf(TEXT("WOTD3D11: %s frames=%d avg=%.2fms (%.1f fps) p50=%.1fms p95=%.1fms p99=%.1fms max=%.1fms"),
		Why, (INT)Frames, Avg, Avg > 0 ? 1000.0 / Avg : 0.0, Percentile(0.5), Percentile(0.95), Percentile(0.99), MaxMs);
	debugf(TEXT("WOTD3D11: %s cpu-busy p50=%.1fms p95=%.1fms p99=%.1fms (interval minus Present/limiter waits) spikes>%.0fms=%d draws/frame avg=%.1f max=%d"),
		Why, HistPercentile(BusyHist, 1000, 10.0, Frames, 0.5), HistPercentile(BusyHist, 1000, 10.0, Frames, 0.95),
		HistPercentile(BusyHist, 1000, 10.0, Frames, 0.99), SpikeMs, (INT)Spikes, Frames ? DrawCalls / (double)Frames : 0.0, (INT)DrawCallsMax);
	if (GpuCount)
		debugf(TEXT("WOTD3D11: %s gpu-span p50=%.2fms p95=%.2fms p99=%.2fms samples=%d"), Why,
			HistPercentile(GpuHist, 2000, 100.0, GpuCount, 0.5), HistPercentile(GpuHist, 2000, 100.0, GpuCount, 0.95),
			HistPercentile(GpuHist, 2000, 100.0, GpuCount, 0.99), (INT)GpuCount);
	if (GpuFxCount)
		debugf(TEXT("WOTD3D11: %s gpu-fx p50=%.3fms p95=%.3fms p99=%.3fms max=%.3fms samples=%d (strands, globes, glow, distortion, flames)"), Why,
			HistPercentile(GpuFxHist, 2000, 100.0, GpuFxCount, 0.5), HistPercentile(GpuFxHist, 2000, 100.0, GpuFxCount, 0.95),
			HistPercentile(GpuFxHist, 2000, 100.0, GpuFxCount, 0.99), GpuFxMax, (INT)GpuFxCount);
	{
		PROCESS_MEMORY_COUNTERS_EX Pm = {};
		if (GetProcessMemoryInfo(GetCurrentProcess(), (PROCESS_MEMORY_COUNTERS*)&Pm, sizeof(Pm)))
			debugf(TEXT("WOTD3D11: %s cpu-memory private=%.1fMB working-set=%.1fMB peak-working-set=%.1fMB"), Why,
				Pm.PrivateUsage / 1048576.0, Pm.WorkingSetSize / 1048576.0, Pm.PeakWorkingSetSize / 1048576.0);
	}
	debugf(TEXT("WOTD3D11: %s surfaces=%d lightmap=%d (format %d, max %d) macro=%d detail=%d fog=%d unlit=%d"), Why, (INT)Surfaces,
		(INT)WithLightmap, LightmapFormat, LightmapMaxU, (INT)WithMacro, (INT)WithDetail, (INT)WithFog, (INT)Unlit);
	for (int k = 0; k < 3; k++)
	{
		TCHAR Bits[512] = TEXT("");
		for (int b = 0; b < 32; b++)
			if (FlagBits[k][b])
				appSprintf(Bits + appStrlen(Bits), TEXT(" %d:%d"), b, (INT)FlagBits[k][b]);
		debugf(TEXT("WOTD3D11: %s polyflag-bits %s:%s"), Why, k == 0 ? TEXT("surface") : k == 1 ? TEXT("gouraud") : TEXT("tile"), Bits);
	}
	debugf(TEXT("WOTD3D11: %s textureinfo-bits b0=%d b1=%d b2=%d b3=%d b4=%d b5=%d"), Why, (INT)InfoBits[0], (INT)InfoBits[1], (INT)InfoBits[2], (INT)InfoBits[3], (INT)InfoBits[4], (INT)InfoBits[5]);
	debugf(TEXT("WOTD3D11: %s flash scale=(%.3f %.3f %.3f) fog=(%.3f %.3f %.3f)"), Why, LastFlashScale.X, LastFlashScale.Y, LastFlashScale.Z,
		LastFlashFog.X, LastFlashFog.Y, LastFlashFog.Z);
	debugf(TEXT("WOTD3D11: %s hd-overrides loaded=%d failed=%d"), Why, (INT)GWoTHDLoaded, (INT)GWoTHDFailed);
	debugf(TEXT("WOTD3D11: %s textures created=%d updated=%d largest=%dx%d by-width:%s"), Why, (INT)Uploads, (INT)Updates, MaxU, MaxV, Sizes);
	if (Device)
	{
		IDXGIDevice* DxgiDevice = nullptr;
		if (SUCCEEDED(Device->QueryInterface(__uuidof(IDXGIDevice), (void**)&DxgiDevice)))
		{
			IDXGIAdapter* Adapter = nullptr;
			if (SUCCEEDED(DxgiDevice->GetAdapter(&Adapter)))
			{
				IDXGIAdapter3* Adapter3 = nullptr;
				if (SUCCEEDED(Adapter->QueryInterface(__uuidof(IDXGIAdapter3), (void**)&Adapter3)))
				{
					DXGI_QUERY_VIDEO_MEMORY_INFO Info = {};
					if (SUCCEEDED(Adapter3->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &Info)))
						debugf(TEXT("WOTD3D11: %s gpu-memory process-usage=%.1fMB budget=%.0fMB"), Why,
							Info.CurrentUsage / 1048576.0, Info.Budget / 1048576.0);
					Adapter3->Release();
				}
				Adapter->Release();
			}
			DxgiDevice->Release();
		}
	}
}

double WoTFrameLimit(int FPSLimit)
{
	static LONGLONG Freq = 0, Next = 0;
	if (FPSLimit <= 0)
		return 0.0;
	if (!Freq)
	{
		LARGE_INTEGER F;
		QueryPerformanceFrequency(&F);
		Freq = F.QuadPart;
		timeBeginPeriod(1);
	}
	LONGLONG Period = Freq / FPSLimit;
	LARGE_INTEGER Now, Begin;
	QueryPerformanceCounter(&Now);
	Begin = Now;
	if (Next == 0 || Now.QuadPart - Next > Period * 4) // first frame or long stall: resync
		Next = Now.QuadPart;
	while (Now.QuadPart < Next)
	{
		LONGLONG RemainMs = (Next - Now.QuadPart) * 1000 / Freq;
		if (RemainMs > 1)
			Sleep((DWORD)(RemainMs - 1));
		else
			YieldProcessor();
		QueryPerformanceCounter(&Now);
	}
	Next += Period;
	return (Now.QuadPart - Begin.QuadPart) * 1000.0 / Freq;
}

// ---------------------------------------------------------------------------------------------
// Bring-up diagnostics (from WoTProbeDrv): first-chance exceptions with module+offset, the
// engine's thrown text and GErrorHist, written to WoTD3D11Drv.log next to the DLL (flushed per
// line, survives crashes).

static wchar_t DiagPath[MAX_PATH];
static long DiagCount;

void WoTDiag(const wchar_t* Fmt, ...)
{
	if (!DiagPath[0])
		return;
	wchar_t Buf[1024];
	va_list Ap;
	va_start(Ap, Fmt);
	_vsnwprintf_s(Buf, _countof(Buf), _TRUNCATE, Fmt, Ap);
	va_end(Ap);
	FILE* F = nullptr;
	if (_wfopen_s(&F, DiagPath, L"a") == 0 && F)
	{
		fwprintf(F, L"%ls\n", Buf);
		fclose(F);
	}
}

static const wchar_t* ModuleOf(void* Addr, DWORD* Offset)
{
	static wchar_t Name[MAX_PATH];
	HMODULE Mod = 0;
	wcscpy_s(Name, L"?");
	*Offset = 0;
	if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)Addr, &Mod) && Mod)
	{
		GetModuleFileNameW(Mod, Name, MAX_PATH);
		*Offset = (DWORD)((BYTE*)Addr - (BYTE*)Mod);
	}
	const wchar_t* Slash = wcsrchr(Name, L'\\');
	return Slash ? Slash + 1 : Name;
}

static LONG CALLBACK OnException(EXCEPTION_POINTERS* E)
{
	DWORD Code = E->ExceptionRecord->ExceptionCode;
	if (DiagCount >= 20 || Code == 0x406D1388 /* thread name */ || Code == 0x40010006 /* OutputDebugString */)
		return EXCEPTION_CONTINUE_SEARCH;
	// Ignore C++ exceptions raised and handled inside Windows components (first non-kernel/CRT
	// caller frame in the Windows directory, e.g. CoreMessaging): they are not ours.
	if (Code == 0xE06D7363)
	{
		static wchar_t WinDir[MAX_PATH];
		if (!WinDir[0])
			GetWindowsDirectoryW(WinDir, MAX_PATH);
		DWORD* Sp = (DWORD*)E->ContextRecord->Esp;
		for (int i = 0; i < 300; i++)
		{
			if (IsBadReadPtr(Sp + i, 4))
				break;
			HMODULE M = 0;
			wchar_t Path[MAX_PATH];
			if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)(size_t)Sp[i], &M) && M
				&& GetModuleFileNameW(M, Path, MAX_PATH))
			{
				const wchar_t* B = wcsrchr(Path, L'\\') ? wcsrchr(Path, L'\\') + 1 : Path;
				if (!_wcsicmp(B, L"kernelbase.dll") || !_wcsicmp(B, L"ntdll.dll") || !_wcsicmp(B, L"kernel32.dll")
					|| !_wcsicmp(B, L"msvcrt.dll") || !_wcsicmp(B, L"ucrtbase.dll") || !_wcsnicmp(B, L"vcruntime", 9))
					continue;
				if (!_wcsnicmp(Path, WinDir, wcslen(WinDir)))
					return EXCEPTION_CONTINUE_SEARCH;
				break;
			}
		}
	}
	DiagCount++;
	DWORD Off;
	const wchar_t* Mod = ModuleOf(E->ExceptionRecord->ExceptionAddress, &Off);
	WoTDiag(L"exception 0x%08lX at %ls+0x%lX", Code, Mod, Off);
	if (Code == 0xE06D7363 && E->ExceptionRecord->NumberParameters >= 2)
	{
		const wchar_t* const* Obj = (const wchar_t* const*)E->ExceptionRecord->ExceptionInformation[1];
		if (Obj && !IsBadReadPtr(Obj, 4) && *Obj && !IsBadStringPtrW(*Obj, 512))
			WoTDiag(L"  thrown text: %.400ls", *Obj);
	}
	DWORD* Sp = (DWORD*)E->ContextRecord->Esp;
	int Shown = 0;
	for (int i = 0; i < 300 && Shown < 12; i++)
	{
		if (IsBadReadPtr(Sp + i, 4))
			break;
		HMODULE M = 0;
		if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)(size_t)Sp[i], &M) && M)
		{
			const wchar_t* N = ModuleOf((void*)(size_t)Sp[i], &Off);
			if (_wcsicmp(N, L"kernelbase.dll") && _wcsicmp(N, L"ntdll.dll") && _wcsicmp(N, L"kernel32.dll"))
			{
				WoTDiag(L"  stack[%d] %ls+0x%lX", i, N, Off);
				Shown++;
			}
		}
	}
	return EXCEPTION_CONTINUE_SEARCH;
}

void WoTInstallDiagnostics(HMODULE Self)
{
	if (DiagPath[0] || !Self)
		return;
	GetModuleFileNameW(Self, DiagPath, MAX_PATH);
	wcscpy_s(wcsrchr(DiagPath, L'\\') + 1, 32, L"WoTD3D11Drv.log");
	WoTDiag(L"WoTD3D11Drv loaded");
	AddVectoredExceptionHandler(1, OnException);
}

// Installed when the DLL is loaded (IMPLEMENT_PACKAGE owns DllMain).
static struct WoTDiagInit
{
	WoTDiagInit()
	{
		HMODULE Self = 0;
		GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)&DiagPath, &Self);
		WoTInstallDiagnostics(Self);
	}
} GWoTDiagInit;

void WoTLogCallers(const wchar_t* What)
{
	void* Frames[24];
	USHORT N = CaptureStackBackTrace(1, 24, Frames, nullptr);
	wchar_t Line[1024] = L"";
	for (USHORT i = 0; i < N; i++)
	{
		DWORD Off;
		const wchar_t* M = ModuleOf(Frames[i], &Off);
		wchar_t One[96];
		swprintf_s(One, L" %ls+0x%lX", M, Off);
		wcscat_s(Line, One);
	}
	WoTDiag(L"%ls callers:%ls", What, Line);
}

INT WoTPropertyOffset(UObject* Obj, const TCHAR* Name)
{
	UProperty* P = FindProp(Obj->GetClass(), Name);
	return P ? P->Offset : -1;
}

#endif
