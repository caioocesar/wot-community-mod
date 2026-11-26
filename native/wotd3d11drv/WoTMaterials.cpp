// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
#include "Precomp.h"
#include "WoTMaterials.h"
#include "WoTHDTextures.h"
#include "WoTTextureJobs.h"
#include "UD3D11RenderDevice.h"
#include "WoTCompat.h"

#ifdef WOT

#include <algorithm>
#include <cmath>
#include <cstdio>

long GWoTNMFacets, GWoTNMVertices, GWoTNMMeshPolys;
double GWoTNMCpuMs, GWoTLightSelectMs, GWoTMeshLightMs;

// Heap-allocated, never freed: global new/delete use the engine allocator (see README).
static std::vector<WoTMaterial*>& Materials()
{
	static auto* V = new std::vector<WoTMaterial*>();
	return *V;
}

static std::map<UTexture*, WoTMaterial*>& ByTexture()
{
	static auto* M = new std::map<UTexture*, WoTMaterial*>();
	return *M;
}

static std::vector<WoTLight>& Lights()
{
	static auto* V = new std::vector<WoTLight>();
	return *V;
}

const std::vector<WoTLight>& WoTLights() { return Lights(); }
int WoTMaterialCount() { return (int)Materials().size(); }

static std::wstring Lower(std::wstring S)
{
	for (auto& C : S)
		C = (wchar_t)towlower(C);
	return S;
}

static std::wstring Trim(const std::wstring& S)
{
	size_t A = S.find_first_not_of(L" \t\r\n"), B = S.find_last_not_of(L" \t\r\n");
	return A == std::wstring::npos ? L"" : S.substr(A, B - A + 1);
}

static std::wstring HDDir()
{
	wchar_t Dir[MAX_PATH];
	HMODULE Self = 0;
	GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)&WoTMaterialScan, &Self);
	GetModuleFileNameW(Self, Dir, MAX_PATH);
	*wcsrchr(Dir, L'\\') = 0;	// ...\System
	return std::wstring(Dir) + L"\\..\\HDTextures\\";
}

static float ParseFloat(const std::wstring& V, float Default)
{
	float F;
	return swscanf_s(V.c_str(), L"%f", &F) == 1 ? F : Default;
}

static bool ParseVec(const std::wstring& V, FVector& Out)
{
	float X, Y, Z;
	if (swscanf_s(V.c_str(), L"%f %f %f", &X, &Y, &Z) != 3)
		return false;
	Out = FVector(X, Y, Z);
	return true;
}

static bool ParseDescriptor(const std::wstring& File, const std::wstring& Base, WoTMaterial& M)
{
	FILE* F = nullptr;
	if (_wfopen_s(&F, File.c_str(), L"rb") || !F)
		return false;
	std::string Bytes;
	char Buf[4096];
	size_t N;
	while ((N = fread(Buf, 1, sizeof(Buf), F)) > 0)
		Bytes.append(Buf, N);
	fclose(F);
	std::wstring Text(Bytes.begin(), Bytes.end());	// ASCII descriptor
	size_t Pos = 0;
	while (Pos < Text.size())
	{
		size_t End = Text.find(L'\n', Pos);
		if (End == std::wstring::npos) End = Text.size();
		std::wstring Line = Text.substr(Pos, End - Pos);
		Pos = End + 1;
		size_t C = Line.find(L';');
		if (C != std::wstring::npos) Line = Line.substr(0, C);
		size_t Eq = Line.find(L'=');
		if (Eq == std::wstring::npos) continue;
		std::wstring K = Lower(Trim(Line.substr(0, Eq))), V = Trim(Line.substr(Eq + 1)), LV = Lower(V);
		if (K == L"albedo") M.AlbedoFile = Base + V;
		else if (K == L"normal") M.NormalFile = Base + V;
		else if (K == L"roughness") M.RoughnessFile = Base + V;
		else if (K == L"height") M.HeightFile = Base + V;	// recorded only; not used by the renderer
		else if (K == L"normalconvention") M.NormalGL = LV != L"directx" && LV != L"dx";
		else if (K == L"normalstrength") M.NormalStrength = ParseFloat(V, 1.0f);
		else if (K == L"relief") M.Relief = ParseFloat(V, 1.0f);
		else if (K == L"reliefambient") M.ReliefAmbient = Clamp(ParseFloat(V, 0.45f), 0.05f, 1.0f);
		else if (K == L"relieflight") M.ReliefAuto = LV != L"fixed";
		else if (K == L"reliefdir") ParseVec(V, M.ReliefDir);
		else if (K == L"relieffallback") M.ReliefFallback = Clamp(ParseFloat(V, 0.5f), 0.0f, 1.0f);
		else if (K == L"specular") M.Specular = Max(ParseFloat(V, 0.0f), 0.0f);
		else if (K == L"projection") M.WorldXY = LV == L"worldxy";
		else if (K == L"projectionscale")
		{
			if (swscanf_s(V.c_str(), L"%f %f", &M.ProjScaleU, &M.ProjScaleV) == 1)
				M.ProjScaleV = M.ProjScaleU;
		}
		else if (K == L"projectionnormalx") swscanf_s(V.c_str(), L"%f %f", &M.ProjNormalXMin, &M.ProjNormalXMax);
		else if (K == L"projectionoffset") swscanf_s(V.c_str(), L"%f %f", &M.ProjOffsetU, &M.ProjOffsetV);
		else if (K == L"projectionminnormalz") M.ProjMinNormalZ = ParseFloat(V, 0.7f);
		else debugf(TEXT("WOTD3D11: material %s: unknown key %s"), File.c_str(), K.c_str());
	}
	M.ReliefDir = M.ReliefDir.SafeNormal();
	return true;
}

int WoTMaterialScan(bool Enabled)
{
	double T0 = WoTNowMs();
	for (WoTMaterial* M : Materials())
		M->Loaded = false;	// GPU objects are released by WoTMaterialRelease
	Materials().clear();
	ByTexture().clear();
	if (!Enabled)
		return 0;
	std::wstring Base = HDDir();
	WIN32_FIND_DATAW Fd;
	HANDLE H = FindFirstFileW((Base + L"*.material.ini").c_str(), &Fd);
	int Logged = 0;
	if (H != INVALID_HANDLE_VALUE)
	{
		do
		{
			std::wstring Name = Fd.cFileName;
			auto* M = new WoTMaterial();
			M->Key = Lower(Name.substr(0, Name.size() - wcslen(L".material.ini")));
			if (!ParseDescriptor(Base + Name, Base, *M) || M->NormalFile.empty() && M->AlbedoFile.empty())
			{
				debugf(TEXT("WOTD3D11: material descriptor %s ignored (unreadable or no Normal/Albedo)"), Name.c_str());
				delete M;
				continue;
			}
			if ((int)Materials().size() >= WOT_MAX_MATERIALS)
			{
				debugf(TEXT("WOTD3D11: material descriptor %s ignored (more than %d)"), Name.c_str(), (INT)WOT_MAX_MATERIALS);
				delete M;
				continue;
			}
			M->Slot = (int)Materials().size();
			Materials().push_back(M);
			if (Logged++ < 16)
				debugf(TEXT("WOTD3D11: material %s slot=%d normal=%s strength=%.2f relief=%.2f ambient=%.2f light=%s fallback=%.2f projection=%s scale=%.4f"),
					M->Key.c_str(), M->Slot, M->NormalFile.empty() ? L"-" : L"yes", M->NormalStrength, M->Relief, M->ReliefAmbient,
					M->ReliefAuto ? L"auto" : L"fixed", M->ReliefFallback, M->WorldXY ? L"worldxy" : L"texture", M->ProjScaleU);
		} while (FindNextFileW(H, &Fd));
		FindClose(H);
	}
	debugf(TEXT("WOTD3D11: material descriptors: %d in %s (scan+parse %.3fms)"), (INT)Materials().size(), Base.c_str(), WoTNowMs() - T0);
	return (int)Materials().size();
}

WoTMaterial* WoTMaterialFor(UTexture* Texture)
{
	if (Materials().empty() || !Texture)
		return nullptr;
	auto It = ByTexture().find(Texture);
	if (It != ByTexture().end())
		return It->second;
	WoTMaterial* Found = nullptr, *All = nullptr;
	std::wstring Key = Lower(Texture->GetPathName());
	for (WoTMaterial* M : Materials())
	{
		if (M->Key == Key)
			Found = M;
		if (M->Key == L"@all")
			All = M;	// diagnostic descriptor "@all.material.ini": every BSP texture without its own
	}
	if (!Found && All)
		Found = All;	// (tangent-frame audit only; must not name an albedo)
	ByTexture()[Texture] = Found;
	return Found;
}

// M3.3 A4 diagnostic (WOT_NM_STRESS=1): every BSP facet gets one of the loaded descriptors
// chosen by its world position, so N synthetic materials are really drawn side by side.
WoTMaterial* WoTMaterialStress(const FVector& WorldPos)
{
	static int Stress = -1;
	if (Stress < 0)
	{
		wchar_t B[8] = {};
		Stress = GetEnvironmentVariableW(L"WOT_NM_STRESS", B, 8) ? 1 : 0;
	}
	if (!Stress || Materials().empty())
		return nullptr;
	unsigned H = (unsigned)(appRound(WorldPos.X / 16) * 73856093) ^ (unsigned)(appRound(WorldPos.Y / 16) * 19349663)
		^ (unsigned)(appRound(WorldPos.Z / 16) * 83492791);
	return Materials()[H % Materials().size()];
}

std::wstring WoTMaterialAlbedoFile(UTexture* Texture)
{
	WoTMaterial* M = WoTMaterialFor(Texture);
	return M && M->Key != L"@all" ? M->AlbedoFile : std::wstring();
}

bool WoTMaterialEnsureLoaded(UD3D11RenderDevice* Device, WoTMaterial& M, CachedTexture* NullTex)
{
	if (M.Loaded)
		return M.Normal != nullptr;
	if (M.LoadFailed)
		return false;
	if (!M.Requested)
	{
		M.Requested = true;
		M.RequestedAtMs = WoTNowMs();
		if (M.NormalFile.empty())
		{
			M.Loaded = M.LoadFailed = true;	// albedo-only descriptor: original shading path
			return false;
		}
		WoTJobsRequestMaterial(Device, M);	// may complete synchronously
	}
	return M.Loaded && M.Normal != nullptr;
}

CachedTexture* WoTMaterialNormal(WoTMaterial* M) { return M && M->Loaded ? M->Normal : nullptr; }
CachedTexture* WoTMaterialRoughness(WoTMaterial* M) { return M && M->Loaded ? M->Roughness : nullptr; }

void WoTMaterialRelease()
{
	for (WoTMaterial* M : Materials())
	{
		delete M->Normal;
		delete M->Roughness;
		M->Normal = M->Roughness = nullptr;
		M->Requested = M->Loaded = M->LoadFailed = false;
		M->PendingJobs = 0;
	}
}

// ---------------------------------------------------------------------------------------------
// Level light actors through the engine's reflection (AActor field offsets differ in WoT, so no
// header offsets are used). Only plain copies are kept, plus the actor pointer and its object
// index: a pointer is dereferenced again only after UObject::GetIndexedObject(Index) confirms
// that the very same object is still alive.

struct LightFields
{
	UClass* ActorClass = nullptr;
	INT Location = -1, LightType = -1, LightBrightness = -1, LightRadius = -1, XLevel = -1, DeleteMe = -1, Static = -1;
	DWORD DeleteMask = 0, StaticMask = 0;
	bool Ok = false, Tried = false;
};

static INT FieldOffset(UClass* Class, const TCHAR* Name, DWORD* Mask = nullptr);
INT WoTFieldOffset(UClass* Class, const TCHAR* Name, DWORD* Mask) { return FieldOffset(Class, Name, Mask); }

static INT FieldOffset(UClass* Class, const TCHAR* Name, DWORD* Mask)
{
	for (UClass* C = Class; C; C = C->GetSuperClass())
		if (UProperty* P = FindObject<UProperty>(C, Name))
		{
			if (Mask)
			{
				UBoolProperty* B = Cast<UBoolProperty>(P);
				*Mask = B ? B->BitMask : 0;
			}
			return P->Offset;
		}
	return -1;
}

static LightFields& Fields()
{
	static LightFields F;
	if (!F.Tried)
	{
		F.Tried = true;
		F.ActorClass = FindObject<UClass>(ANY_PACKAGE, TEXT("Actor"));
		if (F.ActorClass)
		{
			F.Location = FieldOffset(F.ActorClass, TEXT("Location"));
			F.LightType = FieldOffset(F.ActorClass, TEXT("LightType"));
			F.LightBrightness = FieldOffset(F.ActorClass, TEXT("LightBrightness"));
			F.LightRadius = FieldOffset(F.ActorClass, TEXT("LightRadius"));
			F.XLevel = FieldOffset(F.ActorClass, TEXT("XLevel"));
			F.DeleteMe = FieldOffset(F.ActorClass, TEXT("bDeleteMe"), &F.DeleteMask);
			F.Static = FieldOffset(F.ActorClass, TEXT("bStatic"), &F.StaticMask);
		}
		F.Ok = F.ActorClass && F.Location >= 0 && F.LightType >= 0 && F.LightBrightness >= 0 && F.LightRadius >= 0 && F.XLevel >= 0;
		debugf(TEXT("WOTD3D11: light reflection ok=%d Location=%d LightType=%d LightBrightness=%d LightRadius=%d XLevel=%d bDeleteMe=%d/%08x bStatic=%d/%08x"),
			F.Ok, F.Location, F.LightType, F.LightBrightness, F.LightRadius, F.XLevel, F.DeleteMe, F.DeleteMask, F.Static, F.StaticMask);
	}
	return F;
}

void WoTLightCacheFrame(FSceneNode* Frame);

static bool ReadLight(const LightFields& F, BYTE* A, void* Level, WoTLight& L)
{
	if (*(void**)(A + F.XLevel) != Level)
		return false;
	if (F.DeleteMe >= 0 && (*(DWORD*)(A + F.DeleteMe) & F.DeleteMask))
		return false;
	BYTE Type = A[F.LightType], Bright = A[F.LightBrightness], Radius = A[F.LightRadius];
	if (!Type || !Bright || !Radius)
		return false;
	L.World = *(FVector*)(A + F.Location);
	L.Radius = 25.0f * ((float)Radius + 1.0f);	// UE1 WorldLightRadius()
	L.Brightness = Bright / 255.0f;
	return true;
}

void WoTLightsUpdate(FSceneNode* Frame)
{
	if (!Frame || Materials().empty())
		return;
	static double Last = 0.0;
	static void* LastLevel = nullptr;
	static long Logged = 0;
	double Now = WoTNowMs();
	LightFields& F = Fields();
	if (!F.Ok)
		return;
	if (LastLevel != Frame->Level || Now - Last > 250.0)
	{
		// Full gather (FObjectIterator over all objects, ~0.3 ms): static lights and newly spawned ones.
		Last = Now;
		LastLevel = Frame->Level;
		Lights().clear();
		long Dynamic = 0;
		for (FObjectIterator It(F.ActorClass); It; ++It)
		{
			BYTE* A = (BYTE*)*It;
			WoTLight L;
			if (!ReadLight(F, A, Frame->Level, L))
				continue;
			L.Actor = *It;
			L.Index = (INT)It->GetIndex();
			L.Dynamic = F.Static < 0 || !(*(DWORD*)(A + F.Static) & F.StaticMask);
			Dynamic += L.Dynamic;
			Lights().push_back(L);
		}
		if (Logged++ < 3)
			debugf(TEXT("WOTD3D11: relief lights %d (%d on non-static actors) gathered in %.3fms"), (INT)Lights().size(), (INT)Dynamic, WoTNowMs() - Now);
	}
	else
	{
		// Every frame: lights on non-static actors move; re-read them if they still exist.
		for (WoTLight& L : Lights())
		{
			if (!L.Dynamic)
				continue;
			if (UObject::GetIndexedObject(L.Index) != L.Actor || !ReadLight(F, (BYTE*)L.Actor, Frame->Level, L))
			{
				L.Dynamic = false;	// gone: inert until the next gather
				L.Brightness = 0.0f;
				L.Radius = 0.0f;
			}
		}
	}
	for (WoTLight& L : Lights())
		L.Cam = L.World.TransformPointBy(Frame->Coords);
	WoTLightCacheFrame(Frame);
}

int WoTSelectLights(const FVector& Centre, float Reach, int* Out, int MaxOut)
{
	int N = 0;
	const std::vector<WoTLight>& Ls = Lights();
	for (int i = 0; i < (int)Ls.size() && N < MaxOut; i++)
	{
		const WoTLight& L = Ls[i];
		if (L.Radius <= 0.0f || L.Brightness <= 0.0f)
			continue;
		FVector C = L.Cam - Centre;
		if ((C | C) <= Square(L.Radius + Reach))
			Out[N++] = i;
	}
	return N;
}

FVector WoTDominantLight(const FVector& P, const FVector& N, const int* Sel, int Count)
{
	FVector Acc(0, 0, 0);
	float WSum = 0.0f;
	const std::vector<WoTLight>& Ls = Lights();
	for (int k = 0; k < Count; k++)
	{
		const WoTLight& L = Ls[Sel[k]];
		FVector D = L.Cam - P;
		float D2 = D | D;
		if (D2 >= L.Radius * L.Radius || D2 < 1e-6f)
			continue;
		float Dist = appSqrt(D2);
		D /= Dist;
		float Facing = D | N;
		if (Facing <= 0.0f)
			continue;
		float W = L.Brightness * Square(1.0f - Dist / L.Radius) * Facing;
		Acc += D * W;
		WSum += W;
	}
	return WSum > 1e-6f ? Acc / WSum : FVector(0, 0, 0);
}

// M3.3 A2: the static-light part of the dominant direction depends only on the world position
// and normal of a BSP vertex, so it is computed once and cached (world space); lights on
// non-static actors are still evaluated every frame. Cleared when the level or the set of static
// lights changes.
struct StaticLightCell { unsigned long long Key; FVector Acc; float WSum; };
static StaticLightCell* GLightCells = nullptr;
static const int GLightBits = 16;
static long GLightCellCount = 0, GLightCellHits = 0, GLightCellMisses = 0;
static unsigned long long GStaticSignature = 0;
static FCoords GCoords, GUncoordsL;

static void ClearLightCells()
{
	if (!GLightCells)
		GLightCells = (StaticLightCell*)VirtualAlloc(nullptr, sizeof(StaticLightCell) << GLightBits, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
	else
		memset(GLightCells, 0, sizeof(StaticLightCell) << GLightBits);
	GLightCellCount = 0;
}

void WoTLightCacheFrame(FSceneNode* Frame)
{
	GCoords = Frame->Coords;
	GUncoordsL = Frame->Uncoords;
	unsigned long long Sig = 1469598103934665603ull ^ (unsigned long long)(size_t)Frame->Level;
	for (const WoTLight& L : Lights())
		if (!L.Dynamic)
			Sig = (Sig ^ (unsigned long long)(size_t)L.Actor ^ (unsigned long long)(L.Radius * 8.0f) ^ ((unsigned long long)(L.Brightness * 255.0f) << 40)) * 1099511628211ull;
	if (Sig != GStaticSignature || !GLightCells)
	{
		GStaticSignature = Sig;
		ClearLightCells();
	}
}

void WoTLightCacheStats(long& Hits, long& Misses, long& Cells)
{
	Hits = GLightCellHits; Misses = GLightCellMisses; Cells = GLightCellCount;
	GLightCellHits = GLightCellMisses = 0;
}

FVector WoTDominantLightCached(const FVector& P, const FVector& N, const int* Sel, int Count)
{
	static int NoCache = -1;
	if (NoCache < 0)
	{
		wchar_t B[8] = {};
		NoCache = GetEnvironmentVariableW(L"WOT_NM_NOCACHE", B, 8) ? 1 : 0;	// diagnostic A/B
	}
	if (!GLightCells || NoCache)
		return WoTDominantLight(P, N, Sel, Count);
	const std::vector<WoTLight>& Ls = Lights();
	FVector W = P.TransformPointBy(GUncoordsL), WN = N.TransformVectorBy(GUncoordsL);
	unsigned long long Key = ((unsigned long long)(appRound(W.X * 2.0f) & 0x3FFFF)) | ((unsigned long long)(appRound(W.Y * 2.0f) & 0x3FFFF) << 18)
		| ((unsigned long long)(appRound(W.Z * 2.0f) & 0x3FFFF) << 36) | ((unsigned long long)(appRound(WN.X * 3.0f) + 3) << 54)
		| ((unsigned long long)(appRound(WN.Y * 3.0f) + 3) << 57) | ((unsigned long long)(appRound(WN.Z * 3.0f) + 3) << 60) | 1ull << 63;
	unsigned long long H = (Key * 0x9E3779B97F4A7C15ull) >> (64 - GLightBits);
	StaticLightCell* Cell = nullptr;
	for (int Probe = 0; Probe < 32; Probe++)
	{
		StaticLightCell& C = GLightCells[(H + Probe) & ((1u << GLightBits) - 1)];
		if (C.Key == Key || C.Key == 0)
		{
			Cell = &C;
			break;
		}
	}
	FVector AccW(0, 0, 0);
	float WSum = 0.0f;
	if (Cell && Cell->Key == Key)
	{
		AccW = Cell->Acc;
		WSum = Cell->WSum;
		GLightCellHits++;
	}
	else
	{
		// every static light, in world space (independent of the facet's selection, which can
		// differ between frames because the engine regroups visible polygons into facets)
		for (const WoTLight& L : Ls)
		{
			if (L.Dynamic || L.Radius <= 0.0f)
				continue;
			FVector D = L.World - W;
			float D2 = D | D;
			if (D2 >= L.Radius * L.Radius || D2 < 1e-6f)
				continue;
			float Dist = appSqrt(D2);
			D /= Dist;
			float Facing = D | WN;
			if (Facing <= 0.0f)
				continue;
			float Wt = L.Brightness * Square(1.0f - Dist / L.Radius) * Facing;
			AccW += D * Wt;
			WSum += Wt;
		}
		GLightCellMisses++;
		if (Cell && GLightCellCount < (7 << (GLightBits - 3)))
		{
			Cell->Key = Key;
			Cell->Acc = AccW;
			Cell->WSum = WSum;
			GLightCellCount++;
		}
	}
	FVector Acc = AccW.TransformVectorBy(GCoords);
	// dynamic lights, every frame (camera space)
	for (int k = 0; k < Count; k++)
	{
		const WoTLight& L = Ls[Sel[k]];
		if (!L.Dynamic)
			continue;
		FVector D = L.Cam - P;
		float D2 = D | D;
		if (D2 >= L.Radius * L.Radius || D2 < 1e-6f)
			continue;
		float Dist = appSqrt(D2);
		D /= Dist;
		float Facing = D | N;
		if (Facing <= 0.0f)
			continue;
		float Wt = L.Brightness * Square(1.0f - Dist / L.Radius) * Facing;
		Acc += D * Wt;
		WSum += Wt;
	}
	return WSum > 1e-6f ? Acc / WSum : FVector(0, 0, 0);
}

// ---------------------------------------------------------------------------------------------
// Moonlight

static WoTMoonSettings GMoon;
static WoTMoonShadowInfo GShadow[2];

void WoTMoonConfigure(const WoTMoonSettings& S)
{
	GMoon = S;
	GMoon.Dir = GMoon.Dir.SafeNormal();
	if (GMoon.Dir.SizeSquared() < 0.5f)
		GMoon.Dir = FVector(0, 0, 1);
	GShadow[0] = GShadow[1] = WoTMoonShadowInfo();
	debugf(TEXT("WOTD3D11: moonlight on=%d colour=(%.4f %.4f %.4f) dir=(%.3f %.3f %.3f) shadows=%d meshes=%d sky=%.2f"),
		(INT)GMoon.On, GMoon.Color.X, GMoon.Color.Y, GMoon.Color.Z, GMoon.Dir.X, GMoon.Dir.Y, GMoon.Dir.Z,
		(INT)GMoon.Shadows, (INT)GMoon.Meshes, GMoon.Sky);
}

const WoTMoonSettings& WoTMoon() { return GMoon; }

static WoTFogSettings GFog;

void WoTFogConfigure(const WoTFogSettings& S)
{
	GFog = S;
	GFog.On = (S.On && S.Density > 0.0f && S.MaxOpacity > 0.0f) || (S.GroundDensity > 0.0f && S.GroundMax > 0.0f);
}

const WoTFogSettings& WoTFog() { return GFog; }
WoTMoonShadowInfo& WoTMoonShadow(int Map) { return GShadow[Map & 1]; }

// No C++ objects here: the body runs under SEH so a model layout mismatch disables shadows.
int WoTMoonCollectTriangles(UModel* M, float* Out, int MaxTris, int* Casting, int* Skipped)
{
	int Tris = 0;
	*Casting = *Skipped = 0;
	__try
	{
		int NumNodes = M->Nodes.Num(), NumSurfs = M->Surfs.Num(), NumVerts = M->Verts.Num(), NumPoints = M->Points.Num();
		if (NumNodes <= 0 || NumNodes > 1000000 || NumSurfs <= 0 || NumSurfs > 1000000 || NumVerts <= 0 || NumPoints <= 0)
			return -1;
		int Bad = 0;
		const DWORD NoShadow = PF_FakeBackdrop | PF_Invisible | PF_Portal | PF_Translucent | PF_Modulated | PF_NotSolid;
		for (int i = 0; i < NumNodes; i++)
		{
			FBspNode& Nd = M->Nodes(i);
			if (Nd.NumVertices == 0)
				continue;	// node without a polygon of its own (about half of them in WoT maps)
			float L = Nd.Plane.X * Nd.Plane.X + Nd.Plane.Y * Nd.Plane.Y + Nd.Plane.Z * Nd.Plane.Z;
			if (L < 0.98f || L > 1.02f || Nd.iSurf < 0 || Nd.iSurf >= NumSurfs || Nd.NumVertices > FBspNode::MAX_FINAL_VERTICES
				|| Nd.iVertPool < 0 || Nd.iVertPool + Nd.NumVertices > NumVerts)
			{
				if (++Bad > NumNodes / 50 + 4)
					return -2;	// not the layout we expect
				continue;
			}
			if (M->Surfs(Nd.iSurf).PolyFlags & NoShadow)
			{
				(*Skipped)++;
				continue;
			}
			if (Nd.NumVertices < 3)
				continue;
			(*Casting)++;
			int P0 = M->Verts(Nd.iVertPool).pVertex;
			if (P0 < 0 || P0 >= NumPoints)
				continue;
			for (int k = 2; k < Nd.NumVertices && Tris < MaxTris; k++)
			{
				int P1 = M->Verts(Nd.iVertPool + k - 1).pVertex, P2 = M->Verts(Nd.iVertPool + k).pVertex;
				if (P1 < 0 || P1 >= NumPoints || P2 < 0 || P2 >= NumPoints)
					continue;
				const FVector* Pv[3] = { &M->Points(P0), &M->Points(P1), &M->Points(P2) };
				for (int v = 0; v < 3; v++)
				{
					Out[Tris * 9 + v * 3 + 0] = Pv[v]->X;
					Out[Tris * 9 + v * 3 + 1] = Pv[v]->Y;
					Out[Tris * 9 + v * 3 + 2] = Pv[v]->Z;
				}
				Tris++;
			}
		}
	}
	__except (EXCEPTION_EXECUTE_HANDLER)
	{
		return -3;
	}
	return Tris;
}

// ---------------------------------------------------------------------------------------------
// M4.2: spell lights (CoopLight actors of the co-op mod), read through reflection every frame.

static WoTSpellLightSettings GSpell;
float GWoTSoftDistance = 0.0f;	// M4.6: set by the device each frame (soft particles on and the depth target bound)
static std::vector<WoTSpellLight>& SpellLights()
{
	static auto* V = new std::vector<WoTSpellLight>();
	return *V;
}
static std::vector<WoTSpellLight>& SpellCandidates()
{
	static auto* V = new std::vector<WoTSpellLight>();
	return *V;
}

void WoTSpellLightsConfigure(const WoTSpellLightSettings& S)
{
	GSpell = S;
	GSpell.MaxLights = Clamp(S.MaxLights, 0, (int)WOT_MAX_SPELL_LIGHTS);
	debugf(TEXT("WOTD3D11: spell lights on=%d intensity=%.2f max=%d"), (INT)GSpell.On, GSpell.Intensity, GSpell.MaxLights);
}

const WoTSpellLightSettings& WoTSpellLightSettingsGet() { return GSpell; }
const std::vector<WoTSpellLight>& WoTSpellLights() { return SpellLights(); }
bool WoTSpellLightsActive() { return GSpell.On && !GWoTLookOriginal && !SpellLights().empty(); }
int WoTSpellLightsHandledProbe() { return GSpell.On && GSpell.MaxLights > 0 && !GWoTLookOriginal ? 1 : 0; }

struct SpellFields
{
	UClass* Class = nullptr;
	INT Location = -1, XLevel = -1, DeleteMe = -1, R = -1, G = -1, B = -1, Intensity = -1, Radius = -1, Source = -1, Spec = -1, Shadow = -1;
	DWORD DeleteMask = 0, ShadowMask = 0;
	bool Ok = false;
	double NextLookup = 0.0;
};

static SpellFields& SFields()
{
	static SpellFields F;
	if (WoTNowMs() >= F.NextLookup)
	{
		// the co-op package loads after the renderer: look again once a second until found
		F.NextLookup = WoTNowMs() + 1000.0;
		// M4.6.1: looked up again once a second - a network client finds the class in the front end, and the map change
		// reloads the co-op package: the old class pointer then matches nothing (nothing was drawn on clients)
		UClass* C = FindObject<UClass>(ANY_PACKAGE, TEXT("CoopLight"));
		if (C != F.Class)
			F.Ok = false;
		F.Class = C;
		if (F.Class && !F.Ok)
		{
			F.Location = FieldOffset(F.Class, TEXT("Location"));
			F.XLevel = FieldOffset(F.Class, TEXT("XLevel"));
			F.DeleteMe = FieldOffset(F.Class, TEXT("bDeleteMe"), &F.DeleteMask);
			F.R = FieldOffset(F.Class, TEXT("LitR"));
			F.G = FieldOffset(F.Class, TEXT("LitG"));
			F.B = FieldOffset(F.Class, TEXT("LitB"));
			F.Intensity = FieldOffset(F.Class, TEXT("LitIntensity"));
			F.Radius = FieldOffset(F.Class, TEXT("LitRadius"));
			F.Source = FieldOffset(F.Class, TEXT("LitSourceRadius"));
			F.Spec = FieldOffset(F.Class, TEXT("LitSpecular"));
			F.Shadow = FieldOffset(F.Class, TEXT("bLitShadows"), &F.ShadowMask);
			F.Ok = F.Location >= 0 && F.XLevel >= 0 && F.R >= 0 && F.G >= 0 && F.B >= 0 && F.Intensity >= 0 && F.Radius >= 0 && F.Source >= 0 && F.Spec >= 0;
			debugf(TEXT("WOTD3D11: spell light reflection ok=%d (CoopLight Location=%d LitR=%d LitIntensity=%d LitRadius=%d bLitShadows=%d/%08x)"),
				(INT)F.Ok, F.Location, F.R, F.Intensity, F.Radius, F.Shadow, F.ShadowMask);
		}
	}
	return F;
}

static bool ReadSpell(const SpellFields& F, BYTE* A, void* Level, WoTSpellLight& L)
{
	if (*(void**)(A + F.XLevel) != Level)
		return false;
	if (F.DeleteMe >= 0 && (*(DWORD*)(A + F.DeleteMe) & F.DeleteMask))
		return false;
	float I = *(float*)(A + F.Intensity) * GSpell.Intensity;
	float R = *(float*)(A + F.Radius);
	if (!(I > 0.001f) || !(R > 1.0f) || R > 20000.0f)
		return false;
	L.World = *(FVector*)(A + F.Location);
	L.Color = FVector(*(float*)(A + F.R), *(float*)(A + F.G), *(float*)(A + F.B)) * I;
	L.Radius = R;
	L.SourceRadius = Clamp(*(float*)(A + F.Source), 1.0f, R);
	L.Specular = *(float*)(A + F.Spec);
	L.Shadow = F.Shadow >= 0 && (*(DWORD*)(A + F.Shadow) & F.ShadowMask);
	return true;
}

// Level->Actors at the Unreal 226 layout, validated (the first actor must be the LevelInfo);
// SEH-guarded so a layout mismatch only switches to the slower object iteration.
static int GatherFromLevel(ULevel* Level, UClass* Class, UObject** Out, int MaxOut);
int WoTGatherFromLevel(ULevel* Level, UClass* Class, UObject** Out, int MaxOut) { return GatherFromLevel(Level, Class, Out, MaxOut); }

static int GatherFromLevel(ULevel* Level, UClass* Class, UObject** Out, int MaxOut)
{
	static UClass* LevelInfoClass = nullptr;
	if (!LevelInfoClass)
		LevelInfoClass = FindObject<UClass>(ANY_PACKAGE, TEXT("LevelInfo"));
	if (!LevelInfoClass)
		return -1;
	int N = 0;
	__try
	{
		int Num = Level->Actors.Num();
		if (Num <= 0 || Num > 500000 || !Level->Actors(0) || !Level->Actors(0)->IsA(LevelInfoClass))
			return -1;
		for (int i = 0; i < Num && N < MaxOut; i++)
		{
			AActor* A = Level->Actors(i);
			if (A && A->IsA(Class))
				Out[N++] = A;
		}
	}
	__except (EXCEPTION_EXECUTE_HANDLER)
	{
		return -2;
	}
	return N;
}

void WoTSpellLightsUpdate(FSceneNode* Frame)
{
	std::vector<WoTSpellLight>& Sel = SpellLights();
	Sel.clear();
	if (!Frame || !Frame->Level || !GSpell.On || GSpell.MaxLights <= 0 || GWoTLookOriginal)
		return;
	SpellFields& F = SFields();
	if (!F.Ok)
		return;
	std::vector<WoTSpellLight>& Cand = SpellCandidates();
	static int Mode = 0;	// 0 unknown, 1 level actor list, 2 object iteration (every 100 ms)
	static double LastIter = 0.0;
	static long Logged = 0;
	double T0 = WoTNowMs();
	UObject* Found[256];
	int NumFound = Mode == 2 ? -1 : GatherFromLevel(Frame->Level, F.Class, Found, 256);
	if (Mode == 0)
	{
		Mode = NumFound >= 0 ? 1 : 2;
		debugf(TEXT("WOTD3D11: spell lights gathered from %s"), Mode == 1 ? TEXT("the level's actor list") : TEXT("object iteration (actor list layout not recognised)"));
	}
	if (Mode == 1 && NumFound >= 0)
	{
		Cand.clear();
		for (int i = 0; i < NumFound; i++)
		{
			WoTSpellLight L;
			if (!ReadSpell(F, (BYTE*)Found[i], Frame->Level, L))
				continue;
			L.Actor = Found[i];
			L.Index = (INT)Found[i]->GetIndex();
			Cand.push_back(L);
		}
	}
	else
	{
		if (T0 - LastIter > 100.0)
		{
			LastIter = T0;
			Cand.clear();
			for (FObjectIterator It(F.Class); It; ++It)
			{
				WoTSpellLight L;
				if (!ReadSpell(F, (BYTE*)*It, Frame->Level, L))
					continue;
				L.Actor = *It;
				L.Index = (INT)It->GetIndex();
				Cand.push_back(L);
			}
		}
		else
		{
			for (size_t i = 0; i < Cand.size(); )
			{
				WoTSpellLight& L = Cand[i];
				if (UObject::GetIndexedObject(L.Index) != L.Actor || !ReadSpell(F, (BYTE*)L.Actor, Frame->Level, L))
					Cand.erase(Cand.begin() + i);
				else
					i++;
			}
		}
	}
	// nearest lights first (distance from the camera to the light's sphere); behind-the-camera
	// spheres and lights farther than 12000 units are dropped
	std::vector<std::pair<float, int>> Order;
	for (int i = 0; i < (int)Cand.size(); i++)
	{
		WoTSpellLight& L = Cand[i];
		L.Cam = L.World.TransformPointBy(Frame->Coords);
		float D = L.Cam.Size() - L.Radius;
		if (L.Cam.Z < -L.Radius || D > 12000.0f)
			continue;
		Order.push_back(std::make_pair(Max(D, 0.0f) / Max(L.Color.X + L.Color.Y + L.Color.Z, 0.05f), i));
	}
	std::sort(Order.begin(), Order.end());
	for (int k = 0; k < (int)Order.size() && k < GSpell.MaxLights; k++)
		Sel.push_back(Cand[Order[k].second]);
	if (!Cand.empty() && Logged < 6)
	{
		Logged++;
		const WoTSpellLight& L = Cand[0];
		debugf(TEXT("WOTD3D11: spell lights %d candidates, %d drawn (%.3fms); first at (%.0f %.0f %.0f) radius=%.0f colour=(%.2f %.2f %.2f) shadow=%d"),
			(INT)Cand.size(), (INT)Sel.size(), WoTNowMs() - T0, L.World.X, L.World.Y, L.World.Z, L.Radius, L.Color.X, L.Color.Y, L.Color.Z, (INT)L.Shadow);
	}
}

// ---------------------------------------------------------------------------------------------

static bool EnvFloats(const wchar_t* Name, float* Out, int Count)
{
	wchar_t Buf[256] = {};
	if (!GetEnvironmentVariableW(Name, Buf, 256))
		return false;
	int Got = 0;
	wchar_t* Ctx = nullptr;
	for (wchar_t* Tok = wcstok_s(Buf, L" ,;", &Ctx); Tok && Got < Count; Tok = wcstok_s(nullptr, L" ,;", &Ctx))
		Out[Got++] = (float)_wtof(Tok);
	return Got > 0;
}

static vec4 CamDir(FSceneNode* Frame, FVector W)
{
	FVector C = W.SafeNormal().TransformVectorBy(Frame->Coords);
	return vec4(C.X, C.Y, C.Z, 0.0f);
}

void WoTMaterialFillConstants(FSceneNode* Frame, WoTMaterialConstants& C)
{
	C = {};
	// Process-only diagnostics (never INI options):
	//   WOT_NM_NEUTRAL="dx dy dz [ambient] [intensity]"  neutral directional light replaces the
	//       lightmap on every lightmapped BSP surface (world direction towards the light)
	//   WOT_NM_DEBUG=1|2|3  world shading normal / relief factor / light direction
	//   WOT_NM_DEBUG=4  moonlight visibility * N.L (BSP and meshes), 5 geometric normal
	//   WOT_FILL_LIGHT="r g b dx dy dz"  M3.2 experimental fill (overrides the INI moonlight)
	float Neutral[5] = { 0, 0, 1, 0.35f, 1.0f };
	if (EnvFloats(L"WOT_NM_NEUTRAL", Neutral, 5))
	{
		C.Mode.x = 1.0f;
		C.Mode.y = Neutral[3];
		C.Mode.z = Neutral[4];
		C.NeutralDir = CamDir(Frame, FVector(Neutral[0], Neutral[1], Neutral[2]));
	}
	float Debug = 0;
	if (EnvFloats(L"WOT_NM_DEBUG", &Debug, 1))
		C.Mode.w = Debug;
	if (GMoon.On)
	{
		C.Fill = vec4(GMoon.Color.X, GMoon.Color.Y, GMoon.Color.Z, 0.0f);
		C.FillDir = CamDir(Frame, GMoon.Dir);
		C.MoonSky = vec4(GMoon.Shadows ? GMoon.Sky : 0.0f, 0.0f, 0.0f, 0.0f);	// no open-sky test without maps
		for (int m = 0; m < 2; m++)
			if (GMoon.Shadows && GShadow[m].Ready)
			{
				const WoTMoonShadowInfo& Sh = GShadow[m];
				C.MoonU[m] = Sh.U;
				C.MoonV[m] = Sh.V;
				C.MoonD[m] = Sh.D;
				// depth bias ~1.5 texels in depth units, normal offset ~1.5 texels (world units)
				float InvRange = appSqrt(Sh.D.x * Sh.D.x + Sh.D.y * Sh.D.y + Sh.D.z * Sh.D.z);
				C.MoonParams[m] = vec4(1.0f, 1.0f / Sh.Res, 1.5f * Sh.TexelWorld * InvRange, 1.5f * Sh.TexelWorld);
			}
	}
	if (GFog.On && !GWoTLookOriginal)
	{
		// w > 0 switches the shader's fog on; a ground layer alone keeps a tiny distance density
		C.Fog = vec4(GFog.Color.X, GFog.Color.Y, GFog.Color.Z, Max(GFog.Density, 1e-7f));
		C.FogParams = vec4(GFog.Start, GFog.MaxOpacity, 0.0f, 0.0f);
		if (GFog.GroundDensity > 0.0f && GFog.GroundMax > 0.0f)
			C.GroundFog = vec4(GFog.GroundBaseZ, GFog.GroundDensity, Max(GFog.GroundFalloff, 8.0f), GFog.GroundMax);
		C.FogScatter = vec4(GFog.Scatter, 0.0f, 0.0f, 0.0f);
	}
	C.FogScatter.y = GWoTSoftDistance;	// M4.6: soft particles (0 = off)
	FVector Eye = FVector(0, 0, 0).TransformPointBy(Frame->Uncoords);
	C.CamOrigin = vec4(Eye.X, Eye.Y, Eye.Z, 0.0f);
	FVector X = FVector(1, 0, 0).TransformVectorBy(Frame->Uncoords);
	FVector Y = FVector(0, 1, 0).TransformVectorBy(Frame->Uncoords);
	FVector Z = FVector(0, 0, 1).TransformVectorBy(Frame->Uncoords);
	// world = X*c.x + Y*c.y + Z*c.z, stored as rows for dot products in the shader
	C.CamToWorld[0] = vec4(X.X, Y.X, Z.X, 0.0f);
	C.CamToWorld[1] = vec4(X.Y, Y.Y, Z.Y, 0.0f);
	C.CamToWorld[2] = vec4(X.Z, Y.Z, Z.Z, 0.0f);
	if (WoTSpellLightsActive())
	{
		const std::vector<WoTSpellLight>& Ls = SpellLights();
		int N = Min((int)Ls.size(), (int)WOT_MAX_SPELL_LIGHTS);
		for (int i = 0; i < N; i++)
		{
			const WoTSpellLight& L = Ls[i];
			C.SpellPos[i] = vec4(L.Cam.X, L.Cam.Y, L.Cam.Z, L.Radius);
			C.SpellColor[i] = vec4(L.Color.X, L.Color.Y, L.Color.Z, L.SourceRadius);
			C.SpellParams[i] = vec4(L.Specular, (float)WoTSpellShadowSlot(i), 0.0f, 0.0f);
		}
		C.SpellInfo.x = (float)N;
		WoTSpellShadowFill(C, Frame);
	}
	if (GMoon.On && GMoon.Shadows && GShadow[0].Ready)
		WoTCharShadowFill(C);
	if (Debug >= 6.5f && Debug < 7.5f)
		C.SpellInfo.y = 1.0f;	// WOT_NM_DEBUG=7: spell light only
	for (WoTMaterial* M : Materials())
	{
		C.Params0[M->Slot] = vec4(M->NormalStrength, M->Relief, M->ReliefAmbient, M->NormalGL ? -1.0f : 1.0f);
		C.Params1[M->Slot] = vec4(M->Specular, M->Roughness ? 1.0f : 0.0f, M->NormalTwoChannel ? 1.0f : 0.0f, 0.0f);
	}
}

#endif
