// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
#include "Precomp.h"
#include "WoTHDTextures.h"
#include "WoTMaterials.h"

#ifdef WOT

#include <wincodec.h>
#include <cmath>
#pragma comment(lib, "windowscodecs.lib")
#pragma comment(lib, "ole32.lib")

long GWoTHDLoaded, GWoTHDFailed;
long GWoTVfxFrames, GWoTVfxSets;
bool GWoTLookOriginal;	// M4: WOTLOOK ORIGINAL - no overrides (comparison)
double GWoTHDDecodeMs, GWoTHDMipsMs;

static double NowMs()
{
	LARGE_INTEGER C, F;
	QueryPerformanceCounter(&C);
	QueryPerformanceFrequency(&F);
	return C.QuadPart * 1000.0 / F.QuadPart;
}

// lower-case "package.group.name" -> full file path. Heap-allocated and never freed: global
// new/delete use the engine allocator, which is gone when the DLL unloads (see README).
static std::map<std::wstring, std::wstring>& Index()
{
	static auto* Map = new std::map<std::wstring, std::wstring>();
	return *Map;
}

static std::wstring Lower(std::wstring S)
{
	for (auto& C : S)
		C = (wchar_t)towlower(C);
	return S;
}

static void ScanVfx(const std::wstring& Base);	// M4.5 D4, below

int WoTHDScan(bool Enabled)
{
	Index().clear();
	if (!Enabled)
		return 0;
	wchar_t Dir[MAX_PATH];
	HMODULE Self = 0;
	GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)&WoTHDScan, &Self);
	GetModuleFileNameW(Self, Dir, MAX_PATH);
	*wcsrchr(Dir, L'\\') = 0;	// ...\System
	std::wstring Base = std::wstring(Dir) + L"\\..\\HDTextures\\";
	WIN32_FIND_DATAW Fd;
	HANDLE H = FindFirstFileW((Base + L"*.png").c_str(), &Fd);
	if (H != INVALID_HANDLE_VALUE)
	{
		do
		{
			std::wstring Name = Fd.cFileName;
			Index()[Lower(Name.substr(0, Name.size() - 4))] = Base + Name;
		} while (FindNextFileW(H, &Fd));
		FindClose(H);
	}
	debugf(TEXT("WOTD3D11: HD texture overrides: %d file(s) in %s"), (INT)Index().size(), Base.c_str());
	ScanVfx(Base);
	return (int)Index().size();
}

// ---------------------------------------------------------------------------------------------
// M4.5 D4: AssetPipeline flipbook sets (see WoTHDTextures.h)

struct VfxSet
{
	std::wstring Atlas, Prefix;
	int Cols = 1, FrameW = 0, FrameH = 0, Frames = 0;
	float Tint[3] = { 1.0f, 1.0f, 1.0f };
	bool Desaturate = false;	// the art's own hue is dropped before the tint (saidin/saidar whites)
	bool Tried = false, Ok = false;
	int AW = 0, AH = 0;
	std::vector<uint32_t> Px;		// the decoded atlas (kept: every frame of the set crops from it)
};

static std::vector<VfxSet*>& VfxSets()
{
	static auto* V = new std::vector<VfxSet*>();
	return *V;
}

static CRITICAL_SECTION* VfxLock()
{
	static CRITICAL_SECTION* L = nullptr;
	if (!L)
	{
		L = (CRITICAL_SECTION*)HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof(CRITICAL_SECTION));
		InitializeCriticalSection(L);
	}
	return L;
}

static std::wstring IniString(const std::wstring& File, const wchar_t* Sec, const wchar_t* Key)
{
	wchar_t Buf[1024] = {};
	GetPrivateProfileStringW(Sec, Key, L"", Buf, 1024, File.c_str());
	return Buf;
}

static void ScanVfx(const std::wstring& Base)
{
	VfxLock();	// created on the render thread, before any texture job runs
	EnterCriticalSection(VfxLock());
	VfxSets().clear();
	WIN32_FIND_DATAW Fd;
	HANDLE H = FindFirstFileW((Base + L"*.vfx.ini").c_str(), &Fd);
	int Frames = 0;
	if (H != INVALID_HANDLE_VALUE)
	{
		do
		{
			std::wstring File = Base + Fd.cFileName;
			int N = GetPrivateProfileIntW(L"Vfx", L"Sets", 0, File.c_str());
			for (int s = 0; s < N && s < 256; s++)
			{
				wchar_t Sec[32];
				swprintf_s(Sec, L"Set%d", s);
				auto* V = new VfxSet();
				V->Atlas = IniString(File, Sec, L"Atlas");
				V->Prefix = Lower(IniString(File, Sec, L"Prefix"));
				V->Cols = Max(1, (int)GetPrivateProfileIntW(Sec, L"Cols", 1, File.c_str()));
				V->FrameW = GetPrivateProfileIntW(Sec, L"FrameW", 0, File.c_str());
				V->FrameH = GetPrivateProfileIntW(Sec, L"FrameH", 0, File.c_str());
				V->Frames = GetPrivateProfileIntW(Sec, L"Frames", 0, File.c_str());
				swscanf_s(IniString(File, Sec, L"Tint").c_str(), L"%f %f %f", &V->Tint[0], &V->Tint[1], &V->Tint[2]);
				V->Desaturate = GetPrivateProfileIntW(Sec, L"Desaturate", 0, File.c_str()) != 0;
				if (V->Atlas.empty() || V->Prefix.empty() || V->FrameW <= 0 || V->FrameH <= 0 || V->Frames <= 0 || V->Frames > 100)
				{
					debugf(TEXT("WOTD3D11: vfx set %s/%s ignored (incomplete)"), Fd.cFileName, Sec);
					delete V;
					continue;
				}
				int Id = (int)VfxSets().size();
				VfxSets().push_back(V);
				for (int f = 0; f < V->Frames; f++)
				{
					wchar_t Key[16], Path[32];
					swprintf_s(Key, L"%02d", f);
					swprintf_s(Path, L"vfx:%d:%d", Id, f);
					Index()[V->Prefix + Key] = Path;
					Frames++;
				}
			}
		} while (FindNextFileW(H, &Fd));
		FindClose(H);
	}
	GWoTVfxSets = (long)VfxSets().size();
	GWoTVfxFrames = Frames;
	LeaveCriticalSection(VfxLock());
	if (GWoTVfxSets)
		debugf(TEXT("WOTD3D11: vfx flipbooks: %d set(s), %d frame textures (atlases read in place)"), (INT)GWoTVfxSets, Frames);
}

bool WoTVfxCell(const wchar_t* VirtualPath, int& W, int& H, std::vector<uint32_t>& Pixels)
{
	int Id = -1, Frame = -1;
	if (swscanf_s(VirtualPath, L"vfx:%d:%d", &Id, &Frame) != 2)
		return false;
	EnterCriticalSection(VfxLock());
	bool Ok = false;
	if (Id >= 0 && Id < (int)VfxSets().size())
	{
		VfxSet& V = *VfxSets()[Id];
		if (!V.Tried)
		{
			V.Tried = true;
			HRESULT Co = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
			IWICImagingFactory* Factory = nullptr;
			IWICBitmapDecoder* Decoder = nullptr;
			IWICBitmapFrameDecode* Fr = nullptr;
			IWICFormatConverter* Conv = nullptr;
			UINT Uw = 0, Uh = 0;
			if (SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&Factory)))
				&& SUCCEEDED(Factory->CreateDecoderFromFilename(V.Atlas.c_str(), nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand, &Decoder))
				&& SUCCEEDED(Decoder->GetFrame(0, &Fr)) && SUCCEEDED(Factory->CreateFormatConverter(&Conv))
				&& SUCCEEDED(Conv->Initialize(Fr, GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone, nullptr, 0.0, WICBitmapPaletteTypeCustom))
				&& SUCCEEDED(Conv->GetSize(&Uw, &Uh)))
			{
				V.AW = (int)Uw;
				V.AH = (int)Uh;
				V.Px.resize((size_t)Uw * Uh);
				V.Ok = SUCCEEDED(Conv->CopyPixels(nullptr, Uw * 4, Uw * Uh * 4, (BYTE*)V.Px.data()));
			}
			if (Conv) Conv->Release();
			if (Fr) Fr->Release();
			if (Decoder) Decoder->Release();
			if (Factory) Factory->Release();
			if (SUCCEEDED(Co))
				CoUninitialize();
			if (!V.Ok)
				debugf(TEXT("WOTD3D11: vfx atlas %s could not be read"), V.Atlas.c_str());
		}
		int X0 = (Frame % V.Cols) * V.FrameW, Y0 = (Frame / V.Cols) * V.FrameH;
		if (V.Ok && Frame < V.Frames && X0 + V.FrameW <= V.AW && Y0 + V.FrameH <= V.AH)
		{
			W = V.FrameW;
			H = V.FrameH;
			Pixels.resize((size_t)W * H);
			int Tint[3];
			for (int c = 0; c < 3; c++)
				Tint[c] = Clamp((int)(V.Tint[c] * 256.0f + 0.5f), 0, 1024);
			for (int y = 0; y < H; y++)
			{
				const uint32_t* Src = &V.Px[(size_t)(Y0 + y) * V.AW + X0];
				uint32_t* Dst = &Pixels[(size_t)y * W];
				for (int x = 0; x < W; x++)
				{
					uint32_t P = Src[x], Out = 0;
					int Ch[3] = { (int)(P & 255), (int)((P >> 8) & 255), (int)((P >> 16) & 255) };
					if (V.Desaturate)
					{
						// brightness-preserving grey: mostly the brightest channel (the glow), some luma
						int L = (Max(Ch[0], Max(Ch[1], Ch[2])) * 7 + (Ch[0] * 77 + Ch[1] * 150 + Ch[2] * 29) / 256 * 3) / 10;
						Ch[0] = Ch[1] = Ch[2] = L;
					}
					for (int c = 0; c < 3; c++)
						Out |= (uint32_t)Min(255, (Ch[c] * Tint[c]) >> 8) << (8 * c);
					// additive art on black: opaque alpha (the engine's translucent style blends by colour)
					Dst[x] = Out | 0xff000000u;
				}
			}
			Ok = true;
		}
	}
	LeaveCriticalSection(VfxLock());
	return Ok;
}

static bool Decode(const std::wstring& File, int& W, int& H, std::vector<uint32_t>& Pixels)
{
	if (File.compare(0, 4, L"vfx:") == 0)
		return WoTVfxCell(File.c_str(), W, H, Pixels);
	HRESULT Co = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
	bool Ok = false;
	IWICImagingFactory* Factory = nullptr;
	IWICBitmapDecoder* Decoder = nullptr;
	IWICBitmapFrameDecode* Frame = nullptr;
	IWICFormatConverter* Conv = nullptr;
	if (SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&Factory)))
		&& SUCCEEDED(Factory->CreateDecoderFromFilename(File.c_str(), nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand, &Decoder))
		&& SUCCEEDED(Decoder->GetFrame(0, &Frame))
		&& SUCCEEDED(Factory->CreateFormatConverter(&Conv))
		&& SUCCEEDED(Conv->Initialize(Frame, GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone, nullptr, 0.0, WICBitmapPaletteTypeCustom)))
	{
		UINT Uw = 0, Uh = 0;
		Conv->GetSize(&Uw, &Uh);
		W = (int)Uw;
		H = (int)Uh;
		Pixels.resize((size_t)W * H);
		Ok = SUCCEEDED(Conv->CopyPixels(nullptr, W * 4, (UINT)(Pixels.size() * 4), (BYTE*)Pixels.data()));
	}
	if (Conv) Conv->Release();
	if (Frame) Frame->Release();
	if (Decoder) Decoder->Release();
	if (Factory) Factory->Release();
	if (SUCCEEDED(Co))
		CoUninitialize();
	return Ok;
}

// Gamma-correct 2x2 box filter (sRGB approximated by gamma 2.2; alpha averaged linearly).
// Reference implementation (M2): three powf per output pixel. Kept for WOT_HD_MIP_VERIFY.
static std::vector<uint32_t> DownsampleReference(const std::vector<uint32_t>& Src, int W, int H)
{
	static float ToLin[256];
	static bool Init = false;
	if (!Init)
	{
		for (int i = 0; i < 256; i++)
			ToLin[i] = powf(i / 255.0f, 2.2f);
		Init = true;
	}
	int W2 = Max(W / 2, 1), H2 = Max(H / 2, 1);
	std::vector<uint32_t> Dst((size_t)W2 * H2);
	for (int y = 0; y < H2; y++)
		for (int x = 0; x < W2; x++)
		{
			float Acc[4] = {};
			for (int dy = 0; dy < 2; dy++)
				for (int dx = 0; dx < 2; dx++)
				{
					uint32_t P = Src[(size_t)Min(2 * y + dy, H - 1) * W + Min(2 * x + dx, W - 1)];
					for (int c = 0; c < 3; c++)
						Acc[c] += ToLin[(P >> (8 * c)) & 255];
					Acc[3] += (float)(P >> 24);
				}
			uint32_t Out = 0;
			for (int c = 0; c < 3; c++)
				Out |= (uint32_t)Clamp((int)(powf(Acc[c] / 4.0f, 1.0f / 2.2f) * 255.0f + 0.5f), 0, 255) << (8 * c);
			Out |= (uint32_t)Clamp((int)(Acc[3] / 4.0f + 0.5f), 0, 255) << 24;
			Dst[(size_t)y * W2 + x] = Out;
		}
	return Dst;
}

// M3.1: same result without powf. The reference computes (int)(powf(A, 1/2.2) * 255 + 0.5),
// i.e. the code k with A in [((k-0.5)/255)^2.2, ((k+0.5)/255)^2.2): find k by binary search
// over those 255 thresholds (8 comparisons). WOT_HD_MIP_VERIFY=1 counts any differing byte.
static int GammaCode(float A, const float* Thr)
{
	int Lo = 0, Hi = 255;	// invariant: Thr[Lo] <= A (Thr[0] = -inf), A < Thr[Hi + 1]
	while (Lo < Hi)
	{
		int Mid = (Lo + Hi + 1) >> 1;
		if (A >= Thr[Mid]) Lo = Mid; else Hi = Mid - 1;
	}
	return Lo;
}

static std::vector<uint32_t> Downsample(const std::vector<uint32_t>& Src, int W, int H)
{
	static float ToLin[256], Thr[256];
	static bool Init = false;
	if (!Init)
	{
		for (int i = 0; i < 256; i++)
			ToLin[i] = powf(i / 255.0f, 2.2f);
		Thr[0] = -1.0f;
		for (int k = 1; k < 256; k++)
			Thr[k] = powf((k - 0.5f) / 255.0f, 2.2f);
		Init = true;
	}
	int W2 = Max(W / 2, 1), H2 = Max(H / 2, 1);
	std::vector<uint32_t> Dst((size_t)W2 * H2);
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
				float Acc = ToLin[(P[0] >> (8 * c)) & 255] + ToLin[(P[1] >> (8 * c)) & 255]
					+ ToLin[(P[2] >> (8 * c)) & 255] + ToLin[(P[3] >> (8 * c)) & 255];
				Out |= (uint32_t)GammaCode(Acc / 4.0f, Thr) << (8 * c);
			}
			float Alpha = (float)(P[0] >> 24) + (float)(P[1] >> 24) + (float)(P[2] >> 24) + (float)(P[3] >> 24);
			Out |= (uint32_t)Clamp((int)(Alpha / 4.0f + 0.5f), 0, 255) << 24;
			Dst[(size_t)y * W2 + x] = Out;
		}
	}
	return Dst;
}

bool WoTHDDecodeFile(const std::wstring& File, int& W, int& H, std::vector<uint32_t>& Pixels)
{
	return Decode(File, W, H, Pixels);
}

std::wstring WoTHDFileFor(const FTextureInfo& Info)
{
	if (!Info.Texture || GWoTLookOriginal)
		return std::wstring();
	std::wstring File = WoTMaterialAlbedoFile(Info.Texture);
	if (!File.empty() || Index().empty())
		return File;
	auto It = Index().find(Lower(Info.Texture->GetPathName()));
	return It == Index().end() ? std::wstring() : It->second;
}

bool WoTHDLoad(const FTextureInfo& Info, WoTHDImage& Out)
{
	if (!Info.Texture)
		return false;
	// M3.2: a material descriptor may name the albedo file explicitly (same rules as below).
	std::wstring File = WoTMaterialAlbedoFile(Info.Texture);
	if (File.empty())
	{
		if (Index().empty())
			return false;
		auto It = Index().find(Lower(Info.Texture->GetPathName()));
		if (It == Index().end())
			return false;
		File = It->second;
	}
	std::vector<uint32_t> Px;
	int W = 0, H = 0;
	double T0 = NowMs();
	bool Decoded = Decode(File, W, H, Px);
	GWoTHDDecodeMs = NowMs() - T0;
	if (!Decoded || W < 1 || H < 1 || W > 4096 || H > 4096 || (W & (W - 1)) || (H & (H - 1)))
	{
		GWoTHDFailed++;
		debugf(TEXT("WOTD3D11: HD override %s rejected (decode failed or not a power-of-two size <= 4096)"), File.c_str());
		return false;
	}
	Out.Width = W;
	Out.Height = H;
	Out.Mips.clear();
	Out.Mips.push_back(std::move(Px));
	T0 = NowMs();
	while (W > 1 || H > 1)
	{
		Out.Mips.push_back(Downsample(Out.Mips.back(), W, H));
		W = Max(W / 2, 1);
		H = Max(H / 2, 1);
	}
	GWoTHDMipsMs = NowMs() - T0;
	wchar_t Verify[8] = {};
	if (GetEnvironmentVariableW(L"WOT_HD_MIP_VERIFY", Verify, 8) > 0)
	{
		// Diagnostic: rebuild the chain with the reference filter and count differing bytes.
		double V0 = NowMs();
		long long Diff = 0, Total = 0;
		std::vector<uint32_t> Ref = Out.Mips[0];
		int Rw = Out.Width, Rh = Out.Height;
		for (size_t Level = 1; Level < Out.Mips.size(); Level++)
		{
			Ref = DownsampleReference(Ref, Rw, Rh);
			Rw = Max(Rw / 2, 1);
			Rh = Max(Rh / 2, 1);
			for (size_t i = 0; i < Ref.size(); i++)
				for (int c = 0; c < 4; c++)
				{
					Total++;
					Diff += ((Ref[i] >> (8 * c)) & 255) != ((Out.Mips[Level][i] >> (8 * c)) & 255);
				}
			Ref = Out.Mips[Level];	// compare level by level from identical inputs
		}
		debugf(TEXT("WOTD3D11: HD mip verify %s differing-bytes=%lld of %lld reference-mipgen=%.3fms"),
			Info.Texture->GetPathName(), Diff, Total, NowMs() - V0);
	}
	GWoTHDLoaded++;
	// Opt-in local diagnostic: false-colour mip levels for this exact override only.
	// No package is changed; unset the environment variable for all artistic captures.
	wchar_t Probe[512] = {};
	if (GetEnvironmentVariableW(L"WOT_HD_MIP_PROBE", Probe, 512) > 0 &&
		Lower(Probe) == Lower(Info.Texture->GetPathName()))
	{
		const uint32_t Colours[] = { 0xff0000ff, 0xff00ff00, 0xffff0000,
			0xff00ffff, 0xffff00ff, 0xffffff00, 0xffffffff, 0xff808080 };
		for (size_t Level = 0; Level < Out.Mips.size(); Level++)
			std::fill(Out.Mips[Level].begin(), Out.Mips[Level].end(), Colours[Min((int)Level, 7)]);
		debugf(TEXT("WOTD3D11: DIAGNOSTIC mip colours enabled for %s (mip0 red)"), Info.Texture->GetPathName());
	}
	debugf(TEXT("WOTD3D11: HD override %s %dx%d (%d mips) replaces %dx%d P8"), Info.Texture->GetPathName(), Out.Width, Out.Height,
		(INT)Out.Mips.size(), Info.USize, Info.VSize);
	return true;
}

#endif
