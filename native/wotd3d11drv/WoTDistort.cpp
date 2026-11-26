// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// M4.7: screen-space distortion for the One Power (docs/research/DISTORTION.md) - Air's pressure, the heat over a Fire
// Stream, the pressure wave of an Earth Shockwave. CoopDistort actors (client-local, reflection like the strands) give a
// centre, a radius, a strength, a kind and a phase. In the strand slot (after the 3D view, before the canvas: the HUD is
// never distorted) the scene colour is copied once (resolved under MSAA) and each actor draws a camera-facing quad that
// samples the copy with an offset: kind 1 pressure (a radial push, strongest in a soft shell), kind 2 heat (an upward
// drifting shimmer), kind 3 ring (a thin expanding ring). The quad sits at the actor's depth with the depth test on, so
// walls in front are not distorted; the offset fades to zero at the quad's edge (no seam) and is limited in pixels.
#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "WoTMaterials.h"
#include "WoTCompat.h"
#include "UTF16.h"

#ifdef WOT

namespace
{
	struct DistortCB
	{
		vec4 C;		// centre (world), w radius
		vec4 Par;	// x strength (pixels at 1080p), y kind, z phase (s), w aspect correction unused
	};

	struct DistortFields
	{
		UClass* Class = nullptr;
		INT Location = -1, XLevel = -1, DeleteMe = -1, Radius = -1, Strength = -1, Kind = -1, Phase = -1;
		DWORD DeleteMask = 0;
		bool Ok = false;
		double NextLookup = 0.0;
	};

	const int MAX_DISTORT = 48;
}

static DistortFields& DFields()
{
	static DistortFields F;
	if (WoTNowMs() >= F.NextLookup)
	{
		F.NextLookup = WoTNowMs() + 1000.0;
		// M4.6.1: looked up again once a second - a network client finds the class in the front end, and the map change
		// reloads the co-op package: the old class pointer then matches nothing (nothing was drawn on clients)
		UClass* C = FindObject<UClass>(ANY_PACKAGE, TEXT("CoopDistort"));
		if (C != F.Class)
			F.Ok = false;
		F.Class = C;
		if (F.Class && !F.Ok)
		{
			F.Location = WoTFieldOffset(F.Class, TEXT("Location"));
			F.XLevel = WoTFieldOffset(F.Class, TEXT("XLevel"));
			F.DeleteMe = WoTFieldOffset(F.Class, TEXT("bDeleteMe"), &F.DeleteMask);
			F.Radius = WoTFieldOffset(F.Class, TEXT("DistortRadius"));
			F.Strength = WoTFieldOffset(F.Class, TEXT("DistortStrength"));
			F.Kind = WoTFieldOffset(F.Class, TEXT("DistortKind"));
			F.Phase = WoTFieldOffset(F.Class, TEXT("DistortPhase"));
			F.Ok = F.Location >= 0 && F.XLevel >= 0 && F.Radius >= 0 && F.Strength >= 0 && F.Kind >= 0 && F.Phase >= 0;
			debugf(TEXT("WOTD3D11: distortion reflection ok=%d"), (INT)F.Ok);
		}
	}
	return F;
}

void UD3D11RenderDevice::WoTDistortCreate()
{
	DistortPass.Ok = false;
	try
	{
		std::vector<uint8_t> Vs = CompileHlsl("shaders/Distort.vert", "vs", {});
		ThrowIfFailed(Device->CreateVertexShader(Vs.data(), Vs.size(), nullptr, DistortPass.VS.TypedInitPtr()), "distort VS");
		CreatePixelShader(DistortPass.PS, "DistortPass.PS", "shaders/Distort.frag");
		D3D11_BUFFER_DESC B = {};
		B.Usage = D3D11_USAGE_DEFAULT;
		B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		B.ByteWidth = sizeof(DistortCB);
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, DistortPass.Inst.TypedInitPtr()), "distort constants");
		D3D11_BLEND_DESC Bd = {};
		Bd.RenderTarget[0].BlendEnable = TRUE;
		Bd.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlend = D3D11_BLEND_SRC_ALPHA;
		Bd.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
		Bd.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ZERO;
		Bd.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_RED | D3D11_COLOR_WRITE_ENABLE_GREEN | D3D11_COLOR_WRITE_ENABLE_BLUE;
		ThrowIfFailed(Device->CreateBlendState(&Bd, DistortPass.Blend.TypedInitPtr()), "distort blend");
		D3D11_SAMPLER_DESC S = {};
		S.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
		S.AddressU = S.AddressV = S.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
		S.MaxLOD = D3D11_FLOAT32_MAX;
		ThrowIfFailed(Device->CreateSamplerState(&S, DistortPass.Sampler.TypedInitPtr()), "distort sampler");
		DistortPass.Ok = true;
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: distortion unavailable: %s"), to_utf16(E.what()).c_str());
	}
}

void UD3D11RenderDevice::WoTDistortRelease()
{
	if (DistortPass.FramesWith > 0)
		debugf(TEXT("WOTD3D11: exit distortion frames-with=%d max=%d cpu=%.4fms per such frame"), (INT)DistortPass.FramesWith, (INT)DistortPass.Max,
			DistortPass.CpuMs / DistortPass.FramesWith);
	DistortPass.VS.reset();
	DistortPass.PS.reset();
	DistortPass.Inst.reset();
	DistortPass.Blend.reset();
	DistortPass.Sampler.reset();
	DistortPass.Ok = false;
}

int UD3D11RenderDevice::WoTDistortDraw()
{
	if (!DistortPass.Ok || !Distortion || DistortStrength <= 0.0f)
		return 0;
	DistortFields& F = DFields();
	if (!F.Ok)
		return 0;
	UObject* Found[MAX_DISTORT];
	int N = WoTGatherFromLevel((ULevel*)StrandPass.Level, F.Class, Found, MAX_DISTORT);
	if (N < 0)
	{
		N = 0;
		for (FObjectIterator It(F.Class); It && N < MAX_DISTORT; ++It)
			Found[N++] = *It;
	}
	DistortCB Insts[MAX_DISTORT];
	int NI = 0;
	const FCoords& Cam = StrandPass.Coords;
	for (int i = 0; i < N; i++)
	{
		BYTE* A = (BYTE*)Found[i];
		if (*(void**)(A + F.XLevel) != StrandPass.Level)
			continue;
		if (F.DeleteMe >= 0 && (*(DWORD*)(A + F.DeleteMe) & F.DeleteMask))
			continue;
		float R = *(float*)(A + F.Radius), S = *(float*)(A + F.Strength);
		if (!(R > 1.0f) || !(S > 0.01f))
			continue;
		FVector L = *(FVector*)(A + F.Location);
		if (((L - Cam.Origin) | Cam.ZAxis) < -R)
			continue;
		DistortCB& D = Insts[NI++];
		D.C = vec4(L.X, L.Y, L.Z, R);
		D.Par = vec4(std::min(S, 24.0f) * DistortStrength, (float)*(INT*)(A + F.Kind), *(float*)(A + F.Phase), 0.0f);
	}
	if (NI == 0)
		return 0;
	double T0 = WoTNowMs();
	WoTStrandsBegin();
	// the scene so far, once: the quads read it and write the scene colour
	if (SceneBuffers.Multisample > 1)
		Context->ResolveSubresource(SceneBuffers.PPImage[1], 0, SceneBuffers.ColorBuffer, 0, DXGI_FORMAT_R16G16B16A16_FLOAT);
	else
		Context->CopyResource(SceneBuffers.PPImage[1], SceneBuffers.ColorBuffer);
	ID3D11RenderTargetView* Rt[1] = { SceneBuffers.ColorBufferView.get() };
	Context->OMSetRenderTargets(1, Rt, SceneBuffers.DepthBufferView);
	Context->IASetInputLayout(nullptr);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	ID3D11Buffer* Cbs[2] = { StrandPass.Frame.get(), DistortPass.Inst.get() };
	Context->VSSetShader(DistortPass.VS, nullptr, 0);
	Context->VSSetConstantBuffers(0, 2, Cbs);
	Context->PSSetShader(DistortPass.PS, nullptr, 0);
	Context->PSSetConstantBuffers(0, 2, Cbs);
	ID3D11ShaderResourceView* Srv[1] = { SceneBuffers.PPImageShaderView[1].get() };
	Context->PSSetShaderResources(0, 1, Srv);
	ID3D11SamplerState* Smp[1] = { DistortPass.Sampler.get() };
	Context->PSSetSamplers(0, 1, Smp);
	Context->OMSetBlendState(DistortPass.Blend, nullptr, 0xffffffff);
	Context->OMSetDepthStencilState(StrandPass.Depth, 0);
	Context->RSSetState(StrandPass.Raster);
	Context->RSSetViewports(1, &StrandPass.Viewport);
	for (int i = 0; i < NI; i++)
	{
		Context->UpdateSubresource(DistortPass.Inst, 0, nullptr, &Insts[i], 0, 0);
		Context->Draw(6, 0);
		GWoTStats.FrameDrawCalls++;
	}
	ID3D11ShaderResourceView* NoSrv[1] = { nullptr };
	Context->PSSetShaderResources(0, 1, NoSrv);
	DistortPass.FramesWith++;
	DistortPass.Max = std::max<long>(DistortPass.Max, NI);
	DistortPass.CpuMs += WoTNowMs() - T0;
	if (DistortPass.Logged < 2)
	{
		DistortPass.Logged++;
		debugf(TEXT("WOTD3D11: distortion drawn: %d area(s), first kind=%d r=%.0f strength=%.2f"), NI, (INT)Insts[0].Par.y, Insts[0].C.w, Insts[0].Par.x);
	}
	return NI;
}

#endif
