// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// M3.3 B1/B2: static moon shadow map. When a level is first drawn with MoonLight and
// MoonLightShadows on, the level model's polygons (WoTMoonCollectTriangles) are rendered once,
// depth only, with an orthographic projection along the moon direction. The scene shader
// (Scene.frag) samples it per pixel with a 3x3 comparison filter for BSP surfaces and lit meshes.
// Nothing about the original lighting changes; with the moon off nothing is created or bound.
#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "WoTMaterials.h"
#include "WoTCompat.h"
#include "FileResource.h"
#include "UTF16.h"

#ifdef WOT

#include <cmath>

void UD3D11RenderDevice::WoTMoonShadowRequest(FSceneNode* Frame)
{
	const WoTMoonSettings& M = WoTMoon();
	if (!M.On || !M.Shadows || !Frame || !Frame->Level)
		return;
	if (MoonShadow.Level != Frame->Level)
		MoonShadow.PendingLevel = Frame->Level;	// rendered at the start of the next frame
}

// One orthographic depth map along world direction L from the collected triangles.
static void Mapping(const float* Tris, int N, FVector L, WoTMoonShadowInfo& Info, int Res)
{
	FVector Up = Abs(L.Z) < 0.95f ? FVector(0, 0, 1) : FVector(1, 0, 0);
	FVector U = (Up ^ L).SafeNormal();
	FVector V = (L ^ U).SafeNormal();
	float MinU = 1e30f, MaxU = -1e30f, MinV = 1e30f, MaxV = -1e30f, MinL = 1e30f, MaxL = -1e30f;
	for (int i = 0; i < N * 3; i++)
	{
		FVector P(Tris[i * 3], Tris[i * 3 + 1], Tris[i * 3 + 2]);
		float a = P | U, b = P | V, c = P | L;
		MinU = Min(MinU, a); MaxU = Max(MaxU, a);
		MinV = Min(MinV, b); MaxV = Max(MaxV, b);
		MinL = Min(MinL, c); MaxL = Max(MaxL, c);
	}
	float Pad = 64.0f;
	MinU -= Pad; MaxU += Pad; MinV -= Pad; MaxV += Pad; MinL -= Pad; MaxL += Pad;
	float Extent = Max(MaxU - MinU, MaxV - MinV);
	float CU = 0.5f * (MinU + MaxU), CV = 0.5f * (MinV + MaxV);
	MinU = CU - 0.5f * Extent;
	MinV = CV - 0.5f * Extent;
	Info.U = vec4(U.X / Extent, U.Y / Extent, U.Z / Extent, -MinU / Extent);
	Info.V = vec4(V.X / Extent, V.Y / Extent, V.Z / Extent, -MinV / Extent);
	float Range = MaxL - MinL;
	Info.D = vec4(-L.X / Range, -L.Y / Range, -L.Z / Range, MaxL / Range);
	Info.Res = Res;
	Info.TexelWorld = Res ? Extent / Res : 0.0f;
	Info.Extent = Extent;
}

void UD3D11RenderDevice::WoTMoonShadowRender()
{
	if (!MoonShadow.PendingLevel)
		return;
	ULevel* Level = (ULevel*)MoonShadow.PendingLevel;
	MoonShadow.PendingLevel = nullptr;
	MoonShadow.Level = Level;
	for (int m = 0; m < 2; m++)
		WoTMoonShadow(m).Ready = false;
	double T0 = WoTNowMs();

	// The level's model, at the Unreal 226 header offset - used only if that exact pointer is a
	// live UModel of the level's own package (checked without dereferencing it first).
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
	{
		debugf(TEXT("WOTD3D11: moon shadow: level model not found, shadows off"));
		return;
	}
	const int MaxTris = 400000;
	float* Tris = (float*)VirtualAlloc(nullptr, sizeof(float) * 9 * MaxTris, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
	if (!Tris)
		return;
	int Casting = 0, Skipped = 0;
	int N = WoTMoonCollectTriangles(Model, Tris, MaxTris, &Casting, &Skipped);
	if (N <= 0)
	{
		debugf(TEXT("WOTD3D11: moon shadow: model %s not usable (%d), shadows off"), Model->GetPathName(), N);
		VirtualFree(Tris, 0, MEM_RELEASE);
		return;
	}
	// Map 0: along the moon. Map 1: straight down from the zenith (open-sky test for the diffuse
	// sky term). Resolution: about 3 world units per texel, 2048..8192 (INI override).
	FVector Dirs[2] = { WoTMoon().Dir, FVector(0, 0, 1) };
	try
	{
		if (!MoonShadow.VS)
		{
			std::vector<D3D11_INPUT_ELEMENT_DESC> Elements = { { "AttrPos", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 } };
			CreateVertexShader(MoonShadow.VS, "MoonShadow.VS", MoonShadow.Layout, "MoonShadow.Layout", Elements, "shaders/MoonShadow.vert");
			D3D11_BUFFER_DESC B = {};
			B.ByteWidth = sizeof(vec4) * 4;
			B.Usage = D3D11_USAGE_DEFAULT;
			B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
			ThrowIfFailed(Device->CreateBuffer(&B, nullptr, MoonShadow.Constants.TypedInitPtr()), "moon shadow constants");
			D3D11_RASTERIZER_DESC R = {};
			R.FillMode = D3D11_FILL_SOLID;
			R.CullMode = D3D11_CULL_NONE;
			R.DepthClipEnable = TRUE;
			ThrowIfFailed(Device->CreateRasterizerState(&R, MoonShadow.Raster.TypedInitPtr()), "moon shadow raster");
			D3D11_DEPTH_STENCIL_DESC Ds = {};
			Ds.DepthEnable = TRUE;
			Ds.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
			Ds.DepthFunc = D3D11_COMPARISON_LESS;
			ThrowIfFailed(Device->CreateDepthStencilState(&Ds, MoonShadow.Depth.TypedInitPtr()), "moon shadow depth");
			D3D11_SAMPLER_DESC S = {};
			S.Filter = D3D11_FILTER_COMPARISON_MIN_MAG_LINEAR_MIP_POINT;
			S.AddressU = S.AddressV = S.AddressW = D3D11_TEXTURE_ADDRESS_BORDER;
			S.BorderColor[0] = S.BorderColor[1] = S.BorderColor[2] = S.BorderColor[3] = 1.0f;
			S.ComparisonFunc = D3D11_COMPARISON_LESS_EQUAL;
			S.MaxLOD = D3D11_FLOAT32_MAX;
			ThrowIfFailed(Device->CreateSamplerState(&S, MoonShadow.Sampler.TypedInitPtr()), "moon shadow sampler");
		}
		ComPtr<ID3D11Buffer> VB;
		D3D11_BUFFER_DESC B = {};
		B.ByteWidth = sizeof(float) * 9 * N;
		B.Usage = D3D11_USAGE_IMMUTABLE;
		B.BindFlags = D3D11_BIND_VERTEX_BUFFER;
		D3D11_SUBRESOURCE_DATA Init = {};
		Init.pSysMem = Tris;
		ThrowIfFailed(Device->CreateBuffer(&B, &Init, VB.TypedInitPtr()), "moon shadow vertices");
		ID3D11ShaderResourceView* NoSrv[2] = { nullptr, nullptr };
		Context->PSSetShaderResources(6, 2, NoSrv);
		for (int m = 0; m < 2; m++)
		{
			WoTMoonShadowInfo& Info = WoTMoonShadow(m);
			Mapping(Tris, N, Dirs[m], Info, 0);
			int Res = MoonLightShadowResolution;
			if (Res <= 0)
			{
				Res = 2048;
				while (Res < 8192 && Info.Extent / Res > 3.0f)
					Res *= 2;
			}
			Res = Clamp(Res, 512, 8192);
			Mapping(Tris, N, Dirs[m], Info, Res);
			auto& T = MoonShadow.Maps[m];
			if (T.Res != Res || !T.Texture)
			{
				T.SRV.reset();
				T.DSV.reset();
				T.Texture.reset();
				D3D11_TEXTURE2D_DESC D = {};
				D.Width = D.Height = Res;
				D.MipLevels = D.ArraySize = 1;
				D.Format = DXGI_FORMAT_R16_TYPELESS;
				D.SampleDesc.Count = 1;
				D.Usage = D3D11_USAGE_DEFAULT;
				D.BindFlags = D3D11_BIND_DEPTH_STENCIL | D3D11_BIND_SHADER_RESOURCE;
				ThrowIfFailed(Device->CreateTexture2D(&D, nullptr, T.Texture.TypedInitPtr()), "moon shadow texture");
				D3D11_DEPTH_STENCIL_VIEW_DESC Dv = {};
				Dv.Format = DXGI_FORMAT_D16_UNORM;
				Dv.ViewDimension = D3D11_DSV_DIMENSION_TEXTURE2D;
				ThrowIfFailed(Device->CreateDepthStencilView(T.Texture, &Dv, T.DSV.TypedInitPtr()), "moon shadow DSV");
				D3D11_SHADER_RESOURCE_VIEW_DESC Sv = {};
				Sv.Format = DXGI_FORMAT_R16_UNORM;
				Sv.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2D;
				Sv.Texture2D.MipLevels = 1;
				ThrowIfFailed(Device->CreateShaderResourceView(T.Texture, &Sv, T.SRV.TypedInitPtr()), "moon shadow SRV");
				T.Res = Res;
				GWoTStats.OnTextureCreate(Res, Res, 1);
			}
			vec4 Cb[4] = { Info.U, Info.V, Info.D, vec4(0.0f) };
			Context->UpdateSubresource(MoonShadow.Constants, 0, nullptr, Cb, 0, 0);
			Context->OMSetRenderTargets(0, nullptr, T.DSV);
			Context->ClearDepthStencilView(T.DSV, D3D11_CLEAR_DEPTH, 1.0f, 0);
			D3D11_VIEWPORT Vp = {};
			Vp.Width = Vp.Height = (float)Res;
			Vp.MaxDepth = 1.0f;
			Context->RSSetViewports(1, &Vp);
			Context->RSSetState(MoonShadow.Raster);
			Context->OMSetDepthStencilState(MoonShadow.Depth, 0);
			UINT Stride = sizeof(float) * 3, Offset = 0;
			ID3D11Buffer* Vbs[1] = { VB.get() };
			Context->IASetVertexBuffers(0, 1, Vbs, &Stride, &Offset);
			Context->IASetInputLayout(MoonShadow.Layout);
			Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
			Context->VSSetShader(MoonShadow.VS, nullptr, 0);
			ID3D11Buffer* Cbs[1] = { MoonShadow.Constants.get() };
			Context->VSSetConstantBuffers(0, 1, Cbs);
			Context->PSSetShader(nullptr, nullptr, 0);
			Context->Draw(N * 3, 0);
			Context->OMSetRenderTargets(0, nullptr, nullptr);
			Info.Ready = true;
		}
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: moon shadow failed: %s"), to_utf16(E.what()).c_str());
	}
	VirtualFree(Tris, 0, MEM_RELEASE);
	debugf(TEXT("WOTD3D11: moon shadow maps moon=%dx%d (%.2f units/texel) sky=%dx%d (%.2f) triangles=%d casting-polys=%d skipped-polys=%d (sky/invisible/portal/translucent) in %.3fms"),
		WoTMoonShadow(0).Res, WoTMoonShadow(0).Res, WoTMoonShadow(0).TexelWorld, WoTMoonShadow(1).Res, WoTMoonShadow(1).Res,
		WoTMoonShadow(1).TexelWorld, N, Casting, Skipped, WoTNowMs() - T0);
}

void UD3D11RenderDevice::WoTMoonShadowBind()
{
	if (!WoTMoonShadow(0).Ready || !MoonShadow.Maps[0].SRV)
		return;
	ID3D11ShaderResourceView* Srv[2] = { MoonShadow.Maps[0].SRV.get(), MoonShadow.Maps[1].SRV.get() };
	ID3D11SamplerState* Smp[1] = { MoonShadow.Sampler.get() };
	Context->PSSetShaderResources(6, 2, Srv);
	Context->PSSetSamplers(6, 1, Smp);
}

void UD3D11RenderDevice::WoTMoonShadowRelease()
{
	for (auto& T : MoonShadow.Maps)
	{
		T.SRV.reset();
		T.DSV.reset();
		T.Texture.reset();
		T.Res = 0;
	}
	MoonShadow.VS.reset();
	MoonShadow.Layout.reset();
	MoonShadow.Constants.reset();
	MoonShadow.Raster.reset();
	MoonShadow.Depth.reset();
	MoonShadow.Sampler.reset();
	MoonShadow.Level = MoonShadow.PendingLevel = nullptr;
	for (int m = 0; m < 2; m++)
		WoTMoonShadow(m).Ready = false;
}

#endif
