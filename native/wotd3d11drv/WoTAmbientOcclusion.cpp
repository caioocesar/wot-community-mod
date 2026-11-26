// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// M4.3: screen-space ambient occlusion for WoTD3D11Drv (docs/research/AMBIENT_OCCLUSION.md).
//
// Inputs: the scene pass writes a third render target (SV_Target2, RGBA16F) on opaque pipelines only:
// rgb = the surface's BAKED lighting result (albedo x lightmap, or texel x vertex light for meshes),
// before the moonlight and the spell lights are added and after the mist; a = linear view depth.
// Unlit surfaces (sky, HUD, unlit sprites) write rgb = 0 and are neither occluders nor receivers;
// blended surfaces (translucent, modulated) do not write it at all, so particles never occlude.
//
// Passes (fullscreen, at Unlock, before bloom/present; single-sample scene buffers only):
//   1. AO.frag - horizon-based integration after Jimenez et al. 2016 ("Practical Real-Time Strategies
//      for Accurate Indirect Occlusion", GTAO): per pixel S slice directions, K steps each way, the
//      maximum horizon angle per side with a distance falloff, cosine-weighted visibility integrated
//      analytically against the projected normal (normal reconstructed from the depth). Interleaved
//      gradient noise rotates the slices; no temporal accumulation (screen-fixed noise, no flicker
//      with a still camera).
//   2. AOBlur.frag twice (horizontal, vertical) - depth-aware 9-tap filter.
//   3. AOApply.frag - colour -= (1 - ao) * intensity * base (reverse-subtract blend). Only the baked
//      lighting part is darkened: moonlight, spell lights, additive effects and the HUD are kept, and
//      already-dark places lose little in absolute terms (no black halos in the night).
#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "WoTMaterials.h"
#include "WoTHDTextures.h"
#include "WoTCompat.h"
#include "FileResource.h"
#include "UTF16.h"

#ifdef WOT

struct WoTAOConstants
{
	vec4 Proj;      // x RProjZ, y Aspect * RProjZ, z focal length in pixels, w radius (world units)
	vec4 Viewport;  // x, y offset, z, w size in pixels
	vec4 Params;    // x intensity, y slices, z steps, w maximum distance
	vec4 Params2;   // x blur direction x, y blur direction y, z falloff fraction, w debug view
};

bool UD3D11RenderDevice::WoTAOActive()
{
	return AOPass.Mode > 0 && !GWoTLookOriginal && SceneBuffers.Multisample <= 1 && AOPass.Base && AOPass.Ok;
}

void UD3D11RenderDevice::WoTAOCreate()
{
	AOPass.Ok = false;
	try
	{
		CreatePixelShader(AOPass.Compute, "AOPass.Compute", "shaders/AO.frag");
		CreatePixelShader(AOPass.Blur, "AOPass.Blur", "shaders/AOBlur.frag");
		CreatePixelShader(AOPass.Apply, "AOPass.Apply", "shaders/AOApply.frag");
		CreatePixelShader(AOPass.View, "AOPass.View", "shaders/AOApply.frag", { "AO_VIEW" });
		D3D11_BUFFER_DESC B = {};
		B.ByteWidth = sizeof(WoTAOConstants);
		B.Usage = D3D11_USAGE_DEFAULT;
		B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, AOPass.Constants.TypedInitPtr()), "AO constants");
		D3D11_BLEND_DESC Bd = {};
		Bd.RenderTarget[0].BlendEnable = TRUE;
		Bd.RenderTarget[0].BlendOp = D3D11_BLEND_OP_REV_SUBTRACT;	// dest - src
		Bd.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].DestBlend = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ZERO;
		Bd.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_RED | D3D11_COLOR_WRITE_ENABLE_GREEN | D3D11_COLOR_WRITE_ENABLE_BLUE;
		ThrowIfFailed(Device->CreateBlendState(&Bd, AOPass.SubtractBlend.TypedInitPtr()), "AO blend");
		AOPass.Ok = true;
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: ambient occlusion unavailable: %s"), to_utf16(E.what()).c_str());
	}
}

void UD3D11RenderDevice::WoTAOReleaseBuffers()
{
	AOPass.BaseRTV.reset();
	AOPass.BaseSRV.reset();
	AOPass.Base.reset();
	for (int i = 0; i < 2; i++)
	{
		AOPass.OccRTV[i].reset();
		AOPass.OccSRV[i].reset();
		AOPass.Occ[i].reset();
	}
	AOPass.Width = AOPass.Height = 0;
}

void UD3D11RenderDevice::WoTAORelease()
{
	WoTAOReleaseBuffers();
	AOPass.Compute.reset();
	AOPass.Blur.reset();
	AOPass.Apply.reset();
	AOPass.View.reset();
	AOPass.Constants.reset();
	AOPass.SubtractBlend.reset();
	AOPass.Ok = false;
}

// Buffers follow the scene buffers (single-sample only: the MSAA path keeps the original look).
void UD3D11RenderDevice::WoTAOResize(int Width, int Height, int Multisample)
{
	WoTAOReleaseBuffers();
	AOPass.BaseMS = false;
	if (Multisample > 1 && Width > 0 && Height > 0)
	{
		// M4.7: no AO with MSAA (unchanged), but a multisampled scene-depth target so soft particles keep working
		debugf(TEXT("WOTD3D11: ambient occlusion off with MSAA (%dx); soft particles read a multisampled depth target"), Multisample);
		try
		{
			D3D11_TEXTURE2D_DESC D = {};
			D.Width = Width;
			D.Height = Height;
			D.MipLevels = D.ArraySize = 1;
			D.Format = DXGI_FORMAT_R32G32B32A32_FLOAT;
			D.SampleDesc.Count = Multisample;
			D.SampleDesc.Quality = D3D11_STANDARD_MULTISAMPLE_PATTERN;
			D.Usage = D3D11_USAGE_DEFAULT;
			D.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
			ThrowIfFailed(Device->CreateTexture2D(&D, nullptr, AOPass.Base.TypedInitPtr()), "MSAA depth target");
			ThrowIfFailed(Device->CreateRenderTargetView(AOPass.Base, nullptr, AOPass.BaseRTV.TypedInitPtr()), "MSAA depth RTV");
			ThrowIfFailed(Device->CreateShaderResourceView(AOPass.Base, nullptr, AOPass.BaseSRV.TypedInitPtr()), "MSAA depth SRV");
			AOPass.Width = Width;
			AOPass.Height = Height;
			AOPass.BaseMS = true;
			GWoTStats.OnTextureCreate(Width, Height * Multisample, 4);
		}
		catch (const std::exception& E)
		{
			debugf(TEXT("WOTD3D11: MSAA depth target failed (soft particles off): %s"), to_utf16(E.what()).c_str());
			WoTAOReleaseBuffers();
		}
		return;
	}
	if (Width <= 0 || Height <= 0)
		return;
	try
	{
		D3D11_TEXTURE2D_DESC D = {};
		D.Width = Width;
		D.Height = Height;
		D.MipLevels = D.ArraySize = 1;
		// M4.5 A3: 32-bit - half-float view depth is quantised to 1-2 units at 1000-4000 units; a surface
		// whose depth varies across the screen (any wall once the camera pitches) then reads as stair
		// steps and gains false occlusion, so the AO of fixed surfaces changed with camera pitch.
		D.Format = DXGI_FORMAT_R32G32B32A32_FLOAT;
		D.SampleDesc.Count = 1;
		D.Usage = D3D11_USAGE_DEFAULT;
		D.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
		ThrowIfFailed(Device->CreateTexture2D(&D, nullptr, AOPass.Base.TypedInitPtr()), "AO base");
		ThrowIfFailed(Device->CreateRenderTargetView(AOPass.Base, nullptr, AOPass.BaseRTV.TypedInitPtr()), "AO base RTV");
		ThrowIfFailed(Device->CreateShaderResourceView(AOPass.Base, nullptr, AOPass.BaseSRV.TypedInitPtr()), "AO base SRV");
		D.Format = DXGI_FORMAT_R8_UNORM;
		for (int i = 0; i < 2; i++)
		{
			ThrowIfFailed(Device->CreateTexture2D(&D, nullptr, AOPass.Occ[i].TypedInitPtr()), "AO occlusion");
			ThrowIfFailed(Device->CreateRenderTargetView(AOPass.Occ[i], nullptr, AOPass.OccRTV[i].TypedInitPtr()), "AO occlusion RTV");
			ThrowIfFailed(Device->CreateShaderResourceView(AOPass.Occ[i], nullptr, AOPass.OccSRV[i].TypedInitPtr()), "AO occlusion SRV");
		}
		AOPass.Width = Width;
		AOPass.Height = Height;
		GWoTStats.OnTextureCreate(Width, Height, 3);
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: ambient occlusion buffers failed: %s"), to_utf16(E.what()).c_str());
		WoTAOReleaseBuffers();
	}
}

// Lock: the base/depth target starts empty (no receiver, infinitely far).
void UD3D11RenderDevice::WoTAOClear()
{
	if (!AOPass.BaseRTV)
		return;
	FLOAT Far[4] = { 0.0f, 0.0f, 0.0f, 1.0e6f };
	Context->ClearRenderTargetView(AOPass.BaseRTV, Far);
}

ID3D11RenderTargetView* UD3D11RenderDevice::WoTAOTarget()
{
	return WoTAOActive() ? AOPass.BaseRTV.get() : nullptr;
}

// Unlock: occlusion, blur, apply into the colour buffer.
void UD3D11RenderDevice::WoTAORun()
{
	if (!WoTAOActive() || !CurrentFrame || !AOPass.Compute)
		return;
	int Q = Clamp(AOPass.Mode, 1, 2);
	WoTAOConstants C = {};
	float Rad = AOPass.Radius > 0.0f ? AOPass.Radius : 56.0f;
	float VpW = (float)AOPass.LastViewW, VpH = (float)AOPass.LastViewH;
	if (VpW <= 0 || VpH <= 0)
		return;
	C.Proj = vec4(AOPass.LastProjX, AOPass.LastProjY, VpW * 0.5f / AOPass.LastProjX, Rad);
	C.Viewport = vec4((float)AOPass.LastViewX, (float)AOPass.LastViewY, VpW, VpH);
	C.Params = vec4(Clamp(AOPass.Intensity, 0.0f, 1.0f), Q == 1 ? 2.0f : 4.0f, Q == 1 ? 4.0f : 8.0f, 9000.0f);
	C.Params2 = vec4(0.0f, 0.0f, 0.6f, (float)AOPass.DebugView);

	D3D11_VIEWPORT Vp = {};
	Vp.Width = (float)AOPass.Width;
	Vp.Height = (float)AOPass.Height;
	Vp.MaxDepth = 1.0f;
	UINT Stride = sizeof(vec2), Offset = 0;
	ID3D11Buffer* Vbs[1] = { PresentPass.PPStepVertexBuffer.get() };
	ID3D11Buffer* Cbs[1] = { AOPass.Constants.get() };
	ID3D11ShaderResourceView* NoSrv[2] = { nullptr, nullptr };
	Context->IASetVertexBuffers(0, 1, Vbs, &Stride, &Offset);
	Context->IASetInputLayout(PresentPass.PPStepLayout);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	Context->VSSetShader(PresentPass.PPStep, nullptr, 0);
	Context->RSSetState(PresentPass.RasterizerState);
	Context->RSSetViewports(1, &Vp);
	Context->OMSetDepthStencilState(PresentPass.DepthStencilState, 0);
	Context->PSSetConstantBuffers(0, 1, Cbs);

	// 1. occlusion -> Occ[0]
	Context->UpdateSubresource(AOPass.Constants, 0, nullptr, &C, 0, 0);
	ID3D11RenderTargetView* Rt0[1] = { AOPass.OccRTV[0].get() };
	Context->OMSetRenderTargets(1, Rt0, nullptr);
	Context->OMSetBlendState(PresentPass.BlendState, nullptr, 0xffffffff);
	ID3D11ShaderResourceView* Srv0[1] = { AOPass.BaseSRV.get() };
	Context->PSSetShaderResources(0, 1, Srv0);
	Context->PSSetShader(AOPass.Compute, nullptr, 0);
	Context->Draw(6, 0);

	// 2. depth-aware blur: Occ[0] -> Occ[1] (horizontal) -> Occ[0] (vertical)
	for (int Pass = 0; Pass < 2; Pass++)
	{
		C.Params2.x = Pass == 0 ? 1.0f : 0.0f;
		C.Params2.y = Pass == 0 ? 0.0f : 1.0f;
		Context->UpdateSubresource(AOPass.Constants, 0, nullptr, &C, 0, 0);
		Context->PSSetShaderResources(0, 2, NoSrv);
		ID3D11RenderTargetView* Rt[1] = { AOPass.OccRTV[Pass == 0 ? 1 : 0].get() };
		Context->OMSetRenderTargets(1, Rt, nullptr);
		ID3D11ShaderResourceView* Srv[2] = { AOPass.BaseSRV.get(), AOPass.OccSRV[Pass == 0 ? 0 : 1].get() };
		Context->PSSetShaderResources(0, 2, Srv);
		Context->PSSetShader(AOPass.Blur, nullptr, 0);
		Context->Draw(6, 0);
	}

	// 3. apply to the scene colour (or show the occlusion / depth for the comparison views)
	Context->PSSetShaderResources(0, 2, NoSrv);
	ID3D11RenderTargetView* RtC[1] = { SceneBuffers.ColorBufferView.get() };
	Context->OMSetRenderTargets(1, RtC, nullptr);
	ID3D11ShaderResourceView* SrvA[2] = { AOPass.BaseSRV.get(), AOPass.OccSRV[0].get() };
	Context->PSSetShaderResources(0, 2, SrvA);
	if (AOPass.DebugView > 0)
	{
		Context->OMSetBlendState(PresentPass.BlendState, nullptr, 0xffffffff);
		Context->PSSetShader(AOPass.View, nullptr, 0);
	}
	else
	{
		Context->OMSetBlendState(AOPass.SubtractBlend, nullptr, 0xffffffff);
		Context->PSSetShader(AOPass.Apply, nullptr, 0);
	}
	Context->Draw(6, 0);
	Context->PSSetShaderResources(0, 2, NoSrv);
	Context->OMSetRenderTargets(0, nullptr, nullptr);
	if (AOPass.Logged++ < 2)
		debugf(TEXT("WOTD3D11: ambient occlusion pass %dx%d quality=%d radius=%.0f intensity=%.2f view=%d"), AOPass.Width, AOPass.Height, Q, Rad,
			AOPass.Intensity, AOPass.DebugView);
}

// SetSceneNode: the projection of the main 3D view (the largest scene node of the frame).
void UD3D11RenderDevice::WoTAONoteView(FSceneNode* Frame, float ProjX, float ProjY)
{
	if (!Frame || Frame->X < 64 || Frame->Y < 64)
		return;
	AOPass.LastProjX = ProjX;
	AOPass.LastProjY = ProjY;
	AOPass.LastViewX = Frame->XB;
	AOPass.LastViewY = SceneBuffers.Height - Frame->YB - Frame->Y;
	AOPass.LastViewW = Frame->X;
	AOPass.LastViewH = Frame->Y;
}

#endif
