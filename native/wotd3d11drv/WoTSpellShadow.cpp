// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// M4.2/M4.3: shadows of spell lights (CoopLight actors with bLitShadows, e.g. the Light Orb and the
// Fire Stream). Up to two shadowed lights per frame get an omnidirectional shadow map: six 90-degree
// depth views stored as slices of one Texture2DArray (slot * 6 + face). Casters are the level model
// (WoTMoonCollectTriangles, kept on the GPU per level) and the mesh polygons (characters, props) the
// engine drew in the previous frame near a shadowed light (collected in world space by
// DrawGouraudPolygon). The scene shader picks the face by the major axis of (P - light) and does a
// 4-tap comparison filter. Rendered at the start of each frame (Lock) at the light positions of the
// last gather; the shader looks up from that same position, so map and lookup always agree.
#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "WoTMaterials.h"
#include "WoTCompat.h"
#include "FileResource.h"
#include "UTF16.h"

#ifdef WOT

#include <cmath>

// Face bases (right, up, forward). Must match SpellFaceR/U/F in Scene.frag.
static const FVector GFaceR[6] = { FVector(0, 1, 0), FVector(0, -1, 0), FVector(-1, 0, 0), FVector(1, 0, 0), FVector(1, 0, 0), FVector(1, 0, 0) };
static const FVector GFaceU[6] = { FVector(0, 0, 1), FVector(0, 0, 1), FVector(0, 0, 1), FVector(0, 0, 1), FVector(0, 1, 0), FVector(0, -1, 0) };
static const FVector GFaceF[6] = { FVector(1, 0, 0), FVector(-1, 0, 0), FVector(0, 1, 0), FVector(0, -1, 0), FVector(0, 0, 1), FVector(0, 0, -1) };
static const float GNear = 4.0f;
static const float GFovScale = 1.0f / 1.03f;	// a little wider than 90 degrees: no seams between faces

struct SpellShadowState
{
	int Slots = 0;                      // lights with a map this frame
	FVector Pos[WOT_MAX_SPELL_SHADOWS];  // world position each map was rendered from
	float Far[WOT_MAX_SPELL_SHADOWS] = {};
	UObject* ActorOfSlot[WOT_MAX_SPELL_SHADOWS] = {};
	std::vector<float>* MeshTris = nullptr;       // world-space casters collected during the frame
	std::vector<float>* PrevMeshTris = nullptr;
	int Res = 0;
	long Frames = 0, MeshTrisLast = 0, CharFrames = 0;
	bool CollectAll = false;          // character moon shadows: every lit mesh near the camera
	FVector Camera = FVector(0, 0, 0);
	WoTMoonShadowInfo Char;           // camera-centred moon map of the dynamic casters
	float CharBias = 0.0f;
	double GpuMsLast = 0.0;
};

static SpellShadowState& St()
{
	static SpellShadowState* S = nullptr;
	if (!S)
	{
		S = new SpellShadowState();	// never freed: engine allocator
		S->MeshTris = new std::vector<float>();
		S->PrevMeshTris = new std::vector<float>();
	}
	return *S;
}

// The light list is gathered again after the maps were rendered (SetSceneNode), so slots are
// matched by actor, not by list index.
int WoTSpellShadowSlot(int LightIndex)
{
	const std::vector<WoTSpellLight>& Ls = WoTSpellLights();
	if (LightIndex < 0 || LightIndex >= (int)Ls.size())
		return 0;
	SpellShadowState& S = St();
	for (int s = 0; s < S.Slots; s++)
		if (S.ActorOfSlot[s] == Ls[LightIndex].Actor)
			return s + 1;
	return 0;
}

void WoTSpellShadowFill(WoTMaterialConstants& C, FSceneNode* Frame)
{
	SpellShadowState& S = St();
	for (int s = 0; s < S.Slots; s++)
		C.SpellShadow[s] = vec4(S.Pos[s].X, S.Pos[s].Y, S.Pos[s].Z, S.Far[s]);
	C.SpellShadowParams = vec4(S.Res > 0 ? 1.0f / S.Res : 0.0f, GNear, GFovScale, (float)S.Slots);
}

void WoTDynamicCasterSetup(bool CharacterShadows, const FVector& CameraWorld)
{
	St().CollectAll = CharacterShadows;
	St().Camera = CameraWorld;
}

void WoTCharShadowFill(WoTMaterialConstants& C)
{
	SpellShadowState& S = St();
	if (!S.Char.Ready)
		return;
	C.CharU = S.Char.U;
	C.CharV = S.Char.V;
	C.CharD = S.Char.D;
	float InvRange = appSqrt(S.Char.D.x * S.Char.D.x + S.Char.D.y * S.Char.D.y + S.Char.D.z * S.Char.D.z);
	C.CharParams = vec4(1.0f, 1.0f / S.Char.Res, 2.0f * S.Char.TexelWorld * InvRange, 2.0f * S.Char.TexelWorld);
}

static bool NearShadowLight(const FVector& W, float Pad)
{
	const std::vector<WoTSpellLight>& Ls = WoTSpellLights();
	for (const WoTSpellLight& L : Ls)
		if (L.Shadow && (W - L.World).SizeSquared() < Square(L.Radius + Pad))
			return true;
	return false;
}

void UD3D11RenderDevice::WoTSpellShadowCollectMesh(FSceneNode* Frame, FTransTexture** Pts, int NumPts, DWORD PolyFlags)
{
	if (NumPts < 3 || (PolyFlags & (PF_Translucent | PF_Modulated | PF_Invisible)))
		return;
	std::vector<float>& Out = *St().MeshTris;
	if (Out.size() >= 9 * 60000)
		return;
	FVector W[16];
	int N = Min(NumPts, 16);
	FVector Centre(0, 0, 0);
	for (int i = 0; i < N; i++)
	{
		W[i] = Pts[i]->Point.TransformPointBy(Frame->Uncoords);
		Centre += W[i];
	}
	Centre /= (FLOAT)N;
	bool Near = St().CollectAll && (Centre - St().Camera).SizeSquared() < Square(2600.0f);
	if (!Near && !NearShadowLight(Centre, 80.0f))
		return;
	for (int k = 2; k < N; k++)
	{
		const FVector* T[3] = { &W[0], &W[k - 1], &W[k] };
		for (int v = 0; v < 3; v++)
		{
			Out.push_back(T[v]->X);
			Out.push_back(T[v]->Y);
			Out.push_back(T[v]->Z);
		}
	}
}

bool UD3D11RenderDevice::WoTSpellShadowEnsure()
{
	if (SpellShadow.VS)
		return true;
	try
	{
		std::vector<D3D11_INPUT_ELEMENT_DESC> Elements = { { "AttrPos", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 } };
		CreateVertexShader(SpellShadow.VS, "SpellShadow.VS", SpellShadow.Layout, "SpellShadow.Layout", Elements, "shaders/SpellShadow.vert");
		D3D11_BUFFER_DESC B = {};
		B.ByteWidth = sizeof(vec4) * 4;
		B.Usage = D3D11_USAGE_DEFAULT;
		B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, SpellShadow.Constants.TypedInitPtr()), "spell shadow constants");
		D3D11_RASTERIZER_DESC R = {};
		R.FillMode = D3D11_FILL_SOLID;
		R.CullMode = D3D11_CULL_NONE;
		R.DepthClipEnable = TRUE;
		R.SlopeScaledDepthBias = 1.5f;
		R.DepthBias = 4;
		ThrowIfFailed(Device->CreateRasterizerState(&R, SpellShadow.Raster.TypedInitPtr()), "spell shadow raster");
		D3D11_DEPTH_STENCIL_DESC Ds = {};
		Ds.DepthEnable = TRUE;
		Ds.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
		Ds.DepthFunc = D3D11_COMPARISON_LESS;
		ThrowIfFailed(Device->CreateDepthStencilState(&Ds, SpellShadow.Depth.TypedInitPtr()), "spell shadow depth");
		D3D11_SAMPLER_DESC S = {};
		S.Filter = D3D11_FILTER_COMPARISON_MIN_MAG_LINEAR_MIP_POINT;
		S.AddressU = S.AddressV = S.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
		S.ComparisonFunc = D3D11_COMPARISON_LESS_EQUAL;
		S.MaxLOD = D3D11_FLOAT32_MAX;
		ThrowIfFailed(Device->CreateSamplerState(&S, SpellShadow.Sampler.TypedInitPtr()), "spell shadow sampler");
		B = {};
		B.ByteWidth = sizeof(float) * 9 * 60000;
		B.Usage = D3D11_USAGE_DYNAMIC;
		B.BindFlags = D3D11_BIND_VERTEX_BUFFER;
		B.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, SpellShadow.MeshVB.TypedInitPtr()), "spell shadow mesh vertices");
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: spell shadows unavailable: %s"), to_utf16(E.what()).c_str());
		SpellShadow.Enabled = false;
		return false;
	}
	return true;
}

bool UD3D11RenderDevice::WoTSpellShadowEnsureMaps(int Res)
{
	if (SpellShadow.Texture && SpellShadow.Res == Res)
		return true;
	SpellShadow.SRV.reset();
	for (auto& D : SpellShadow.DSV)
		D.reset();
	SpellShadow.Texture.reset();
	try
	{
		D3D11_TEXTURE2D_DESC D = {};
		D.Width = D.Height = Res;
		D.MipLevels = 1;
		D.ArraySize = 6 * WOT_MAX_SPELL_SHADOWS;
		D.Format = DXGI_FORMAT_R16_TYPELESS;
		D.SampleDesc.Count = 1;
		D.Usage = D3D11_USAGE_DEFAULT;
		D.BindFlags = D3D11_BIND_DEPTH_STENCIL | D3D11_BIND_SHADER_RESOURCE;
		ThrowIfFailed(Device->CreateTexture2D(&D, nullptr, SpellShadow.Texture.TypedInitPtr()), "spell shadow texture");
		for (int i = 0; i < 6 * WOT_MAX_SPELL_SHADOWS; i++)
		{
			D3D11_DEPTH_STENCIL_VIEW_DESC Dv = {};
			Dv.Format = DXGI_FORMAT_D16_UNORM;
			Dv.ViewDimension = D3D11_DSV_DIMENSION_TEXTURE2DARRAY;
			Dv.Texture2DArray.FirstArraySlice = i;
			Dv.Texture2DArray.ArraySize = 1;
			ThrowIfFailed(Device->CreateDepthStencilView(SpellShadow.Texture, &Dv, SpellShadow.DSV[i].TypedInitPtr()), "spell shadow DSV");
		}
		D3D11_SHADER_RESOURCE_VIEW_DESC Sv = {};
		Sv.Format = DXGI_FORMAT_R16_UNORM;
		Sv.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2DARRAY;
		Sv.Texture2DArray.MipLevels = 1;
		Sv.Texture2DArray.ArraySize = 6 * WOT_MAX_SPELL_SHADOWS;
		ThrowIfFailed(Device->CreateShaderResourceView(SpellShadow.Texture, &Sv, SpellShadow.SRV.TypedInitPtr()), "spell shadow SRV");
		SpellShadow.Res = Res;
		GWoTStats.OnTextureCreate(Res, Res, 6 * WOT_MAX_SPELL_SHADOWS);
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: spell shadow maps failed: %s"), to_utf16(E.what()).c_str());
		SpellShadow.Enabled = false;
		return false;
	}
	return true;
}

// The level's casters, uploaded once per level (same polygons as the moon shadow).
void UD3D11RenderDevice::WoTSpellShadowLevel(ULevel* Level)
{
	if (SpellShadow.Level == Level)
		return;
	SpellShadow.Level = Level;
	SpellShadow.LevelVB.reset();
	SpellShadow.LevelTris = 0;
	UModel* Model = nullptr;
	UModel* Candidate = Level->Model;
	for (TObjectIterator<UModel> It; It; ++It)
		if (*It == Candidate)
		{
			if (Candidate->GetOuter() == Level->GetOuter())
				Model = Candidate;
			break;
		}
	if (!Model)
		return;
	const int MaxTris = 400000;
	float* Tris = (float*)VirtualAlloc(nullptr, sizeof(float) * 9 * MaxTris, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
	if (!Tris)
		return;
	int Casting = 0, Skipped = 0;
	int N = WoTMoonCollectTriangles(Model, Tris, MaxTris, &Casting, &Skipped);
	if (N > 0)
	{
		D3D11_BUFFER_DESC B = {};
		B.ByteWidth = sizeof(float) * 9 * N;
		B.Usage = D3D11_USAGE_IMMUTABLE;
		B.BindFlags = D3D11_BIND_VERTEX_BUFFER;
		D3D11_SUBRESOURCE_DATA Init = {};
		Init.pSysMem = Tris;
		if (SUCCEEDED(Device->CreateBuffer(&B, &Init, SpellShadow.LevelVB.TypedInitPtr())))
			SpellShadow.LevelTris = N;
	}
	VirtualFree(Tris, 0, MEM_RELEASE);
	debugf(TEXT("WOTD3D11: spell shadow casters: %d level triangles"), SpellShadow.LevelTris);
}

void UD3D11RenderDevice::WoTSpellShadowRender(ULevel* Level)
{
	SpellShadowState& S = St();
	// last frame's mesh casters become this frame's
	std::swap(S.MeshTris, S.PrevMeshTris);
	S.MeshTris->clear();
	S.Slots = 0;
	WoTCharShadowRender();
	if (!SpellShadow.Enabled || !Level)
		return;
	const std::vector<WoTSpellLight>& Ls = WoTSpellLights();
	int Want[WOT_MAX_SPELL_SHADOWS];
	int NumWant = 0;
	for (int i = 0; i < (int)Ls.size() && NumWant < SpellShadow.MaxLights; i++)
		if (Ls[i].Shadow)
			Want[NumWant++] = i;
	if (!NumWant || !WoTSpellShadowEnsure() || !WoTSpellShadowEnsureMaps(SpellShadow.WantRes))
		return;
	WoTSpellShadowLevel(Level);
	int MeshTris = (int)(S.PrevMeshTris->size() / 9);
	if (MeshTris > 0)
	{
		D3D11_MAPPED_SUBRESOURCE M;
		if (SUCCEEDED(Context->Map(SpellShadow.MeshVB, 0, D3D11_MAP_WRITE_DISCARD, 0, &M)))
		{
			memcpy(M.pData, S.PrevMeshTris->data(), sizeof(float) * 9 * MeshTris);
			Context->Unmap(SpellShadow.MeshVB, 0);
		}
		else
			MeshTris = 0;
	}
	S.MeshTrisLast = MeshTris;
	ID3D11ShaderResourceView* NoSrv[1] = { nullptr };
	Context->PSSetShaderResources(8, 1, NoSrv);
	D3D11_VIEWPORT Vp = {};
	Vp.Width = Vp.Height = (float)SpellShadow.Res;
	Vp.MaxDepth = 1.0f;
	Context->RSSetViewports(1, &Vp);
	Context->RSSetState(SpellShadow.Raster);
	Context->OMSetDepthStencilState(SpellShadow.Depth, 0);
	Context->IASetInputLayout(SpellShadow.Layout);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	Context->VSSetShader(SpellShadow.VS, nullptr, 0);
	ID3D11Buffer* Cbs[1] = { SpellShadow.Constants.get() };
	Context->VSSetConstantBuffers(0, 1, Cbs);
	Context->PSSetShader(nullptr, nullptr, 0);
	UINT Stride = sizeof(float) * 3, Offset = 0;
	for (int s = 0; s < NumWant; s++)
	{
		const WoTSpellLight& L = Ls[Want[s]];
		S.Pos[s] = L.World;
		S.Far[s] = L.Radius + 16.0f;
		S.ActorOfSlot[s] = L.Actor;
		float A = S.Far[s] / (S.Far[s] - GNear), B = -GNear * S.Far[s] / (S.Far[s] - GNear);
		for (int f = 0; f < 6; f++)
		{
			vec4 Cb[4] = { vec4(L.World.X, L.World.Y, L.World.Z, GFovScale), vec4(GFaceR[f].X, GFaceR[f].Y, GFaceR[f].Z, A),
				vec4(GFaceU[f].X, GFaceU[f].Y, GFaceU[f].Z, B), vec4(GFaceF[f].X, GFaceF[f].Y, GFaceF[f].Z, 0.0f) };
			Context->UpdateSubresource(SpellShadow.Constants, 0, nullptr, Cb, 0, 0);
			ID3D11DepthStencilView* Dsv = SpellShadow.DSV[s * 6 + f];
			Context->OMSetRenderTargets(0, nullptr, Dsv);
			Context->ClearDepthStencilView(Dsv, D3D11_CLEAR_DEPTH, 1.0f, 0);
			if (SpellShadow.LevelTris > 0)
			{
				ID3D11Buffer* Vbs[1] = { SpellShadow.LevelVB.get() };
				Context->IASetVertexBuffers(0, 1, Vbs, &Stride, &Offset);
				Context->Draw(SpellShadow.LevelTris * 3, 0);
			}
			if (MeshTris > 0)
			{
				ID3D11Buffer* Vbs[1] = { SpellShadow.MeshVB.get() };
				Context->IASetVertexBuffers(0, 1, Vbs, &Stride, &Offset);
				Context->Draw(MeshTris * 3, 0);
			}
		}
	}
	Context->OMSetRenderTargets(0, nullptr, nullptr);
	S.Slots = NumWant;
	S.Res = SpellShadow.Res;
	if (S.Frames++ < 3)
		debugf(TEXT("WOTD3D11: spell shadow maps %d x 6 faces %dx%d, %d level + %d mesh triangles"), NumWant, SpellShadow.Res, SpellShadow.Res,
			SpellShadow.LevelTris, MeshTris);
}

// M4.3: characters and props cast moon shadows. An orthographic map along the moon direction centred on
// the camera (3000 units across, 2048 texels: ~1.5 units per texel) holds last frame's mesh polygons
// only; the scene shader multiplies its visibility into the static level map's (moon direction only).
void UD3D11RenderDevice::WoTCharShadowRender()
{
	SpellShadowState& S = St();
	S.Char.Ready = false;
	int Tris = (int)(S.PrevMeshTris->size() / 9);
	const WoTMoonSettings& M = WoTMoon();
	if (!S.CollectAll || !M.On || !M.Shadows || !WoTMoonShadow(0).Ready || Tris <= 0 || !MoonShadow.VS || !WoTSpellShadowEnsure())
		return;
	const int Res = 2048;
	if (!CharShadow.Texture)
	{
		try
		{
			D3D11_TEXTURE2D_DESC D = {};
			D.Width = D.Height = Res;
			D.MipLevels = D.ArraySize = 1;
			D.Format = DXGI_FORMAT_R16_TYPELESS;
			D.SampleDesc.Count = 1;
			D.Usage = D3D11_USAGE_DEFAULT;
			D.BindFlags = D3D11_BIND_DEPTH_STENCIL | D3D11_BIND_SHADER_RESOURCE;
			ThrowIfFailed(Device->CreateTexture2D(&D, nullptr, CharShadow.Texture.TypedInitPtr()), "character shadow texture");
			D3D11_DEPTH_STENCIL_VIEW_DESC Dv = {};
			Dv.Format = DXGI_FORMAT_D16_UNORM;
			Dv.ViewDimension = D3D11_DSV_DIMENSION_TEXTURE2D;
			ThrowIfFailed(Device->CreateDepthStencilView(CharShadow.Texture, &Dv, CharShadow.DSV.TypedInitPtr()), "character shadow DSV");
			D3D11_SHADER_RESOURCE_VIEW_DESC Sv = {};
			Sv.Format = DXGI_FORMAT_R16_UNORM;
			Sv.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2D;
			Sv.Texture2D.MipLevels = 1;
			ThrowIfFailed(Device->CreateShaderResourceView(CharShadow.Texture, &Sv, CharShadow.SRV.TypedInitPtr()), "character shadow SRV");
			GWoTStats.OnTextureCreate(Res, Res, 1);
		}
		catch (const std::exception& E)
		{
			debugf(TEXT("WOTD3D11: character shadows unavailable: %s"), to_utf16(E.what()).c_str());
			CharShadow.Texture.reset();
			CharShadow.DSV.reset();
			CharShadow.SRV.reset();
			return;
		}
	}
	// light-space basis (same construction as the static moon map)
	FVector L = M.Dir.SafeNormal();
	FVector Up = Abs(L.Z) < 0.95f ? FVector(0, 0, 1) : FVector(1, 0, 0);
	FVector U = (Up ^ L).SafeNormal();
	FVector V = (L ^ U).SafeNormal();
	const float Extent = 3000.0f, Depth = 6000.0f;
	float CU = S.Camera | U, CV = S.Camera | V, CL = S.Camera | L;
	float MinU = CU - Extent * 0.5f, MinV = CV - Extent * 0.5f, MaxL = CL + Depth * 0.5f;
	WoTMoonShadowInfo& I = S.Char;
	I.U = vec4(U.X / Extent, U.Y / Extent, U.Z / Extent, -MinU / Extent);
	I.V = vec4(V.X / Extent, V.Y / Extent, V.Z / Extent, -MinV / Extent);
	I.D = vec4(-L.X / Depth, -L.Y / Depth, -L.Z / Depth, MaxL / Depth);
	I.Res = Res;
	I.TexelWorld = Extent / Res;
	I.Extent = Extent;
	// casters were uploaded to MeshVB by the spell-shadow path when it ran; upload here otherwise
	if (S.MeshTrisLast != Tris)
	{
		D3D11_MAPPED_SUBRESOURCE Mp;
		if (FAILED(Context->Map(SpellShadow.MeshVB, 0, D3D11_MAP_WRITE_DISCARD, 0, &Mp)))
			return;
		memcpy(Mp.pData, S.PrevMeshTris->data(), sizeof(float) * 9 * Tris);
		Context->Unmap(SpellShadow.MeshVB, 0);
		S.MeshTrisLast = Tris;
	}
	ID3D11ShaderResourceView* NoSrv[1] = { nullptr };
	Context->PSSetShaderResources(9, 1, NoSrv);
	vec4 Cb[4] = { I.U, I.V, I.D, vec4(0.0f) };
	Context->UpdateSubresource(MoonShadow.Constants, 0, nullptr, Cb, 0, 0);
	Context->OMSetRenderTargets(0, nullptr, CharShadow.DSV);
	Context->ClearDepthStencilView(CharShadow.DSV, D3D11_CLEAR_DEPTH, 1.0f, 0);
	D3D11_VIEWPORT Vp = {};
	Vp.Width = Vp.Height = (float)Res;
	Vp.MaxDepth = 1.0f;
	Context->RSSetViewports(1, &Vp);
	Context->RSSetState(SpellShadow.Raster);
	Context->OMSetDepthStencilState(MoonShadow.Depth, 0);
	UINT Stride = sizeof(float) * 3, Offset = 0;
	ID3D11Buffer* Vbs[1] = { SpellShadow.MeshVB.get() };
	Context->IASetVertexBuffers(0, 1, Vbs, &Stride, &Offset);
	Context->IASetInputLayout(MoonShadow.Layout);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	Context->VSSetShader(MoonShadow.VS, nullptr, 0);
	ID3D11Buffer* Cbs[1] = { MoonShadow.Constants.get() };
	Context->VSSetConstantBuffers(0, 1, Cbs);
	Context->PSSetShader(nullptr, nullptr, 0);
	Context->Draw(Tris * 3, 0);
	Context->OMSetRenderTargets(0, nullptr, nullptr);
	I.Ready = true;
	if (S.CharFrames++ < 3)
		debugf(TEXT("WOTD3D11: character moon shadows: %d mesh triangles, %dx%d over %.0f units"), Tris, Res, Res, Extent);
}

void UD3D11RenderDevice::WoTSpellShadowBind()
{
	if (CharShadow.SRV && St().Char.Ready)
	{
		ID3D11ShaderResourceView* Srv[1] = { CharShadow.SRV.get() };
		Context->PSSetShaderResources(9, 1, Srv);
	}
	if (!SpellShadow.SRV || St().Slots == 0)
		return;
	ID3D11ShaderResourceView* Srv[1] = { SpellShadow.SRV.get() };
	ID3D11SamplerState* Smp[1] = { SpellShadow.Sampler.get() };
	Context->PSSetShaderResources(8, 1, Srv);
	Context->PSSetSamplers(7, 1, Smp);
}

void UD3D11RenderDevice::WoTSpellShadowRelease()
{
	SpellShadow.SRV.reset();
	for (auto& D : SpellShadow.DSV)
		D.reset();
	SpellShadow.Texture.reset();
	SpellShadow.VS.reset();
	SpellShadow.Layout.reset();
	SpellShadow.Constants.reset();
	SpellShadow.Raster.reset();
	SpellShadow.Depth.reset();
	SpellShadow.Sampler.reset();
	SpellShadow.LevelVB.reset();
	SpellShadow.MeshVB.reset();
	SpellShadow.LevelTris = 0;
	SpellShadow.Res = 0;
	SpellShadow.Level = nullptr;
	St().Slots = 0;
	CharShadow.SRV.reset();
	CharShadow.DSV.reset();
	CharShadow.Texture.reset();
	St().Char.Ready = false;
}

#endif
