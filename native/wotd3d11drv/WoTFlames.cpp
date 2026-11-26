// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// M4.7.1: procedural flames (docs/research/FIRE_STREAM_M471.md). The owner rejected the Fire Stream of M4.6/M4.7 ("a
// glowing coil, not fire"): flat flame puffs and a helix of threads. CoopFlame actors (client-local, read through the
// engine's reflection like the strands) now describe fire volumes and this pass ray-marches them:
//   kind 1 tube   a cone from the origin along an axis (the stream, a fireball's trail, a burning body): radius R0 at the
//                 origin to R1 at the end, rising with buoyancy (bend), the flow advected outward at Speed
//   kind 2 ball   a churning sphere of radius R0 (the fireball, an explosion: Shell > 0 hollows it into a rolling shell)
// The density is a domain-warped value-noise field advected with the flow and lifted by heat; its temperature drives
// a blackbody-like ramp (deep red - orange - yellow, a restrained warm-white heart, never a white blob); cooler edges
// absorb as smoke. Each volume draws the back faces of its bounding box (so the camera may be inside it - a first-person
// stream starts at the hands); every pixel marches from the camera (or the box) to the box's far side or the scene
// depth, whichever is nearer, so walls cut the fire where they stand. Premultiplied alpha over the HDR scene colour,
// before the strands and the glow. Steps: FlameQuality 2 = 14, 1 = 8; WOTFLAMES 0|1|2.
#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "WoTMaterials.h"
#include "WoTHDTextures.h"
#include "WoTCompat.h"
#include "UTF16.h"

#ifdef WOT

namespace
{
	struct FlameCB
	{
		vec4 O;		// origin (world), w kind
		vec4 A;		// axis (unit), w length (tube) / unused
		vec4 Sh;	// R0, R1, shell, seed
		vec4 Lk;	// heat, smoke, density, flow speed
		vec4 Ex;	// age (s), bend (fraction of the length), steps, near fade (view depth)
	};

	struct FlameFields
	{
		UClass* Class = nullptr;
		INT Location = -1, XLevel = -1, DeleteMe = -1, Kind = -1, Dir = -1, Length = -1, R0 = -1, R1 = -1, Heat = -1, Smoke = -1,
			Density = -1, Speed = -1, Seed = -1, Shell = -1, Age = -1, Bend = -1;
		DWORD DeleteMask = 0;
		bool Ok = false;
		double NextLookup = 0.0;
	};

	const int MAX_FLAMES = 32;
}

static FlameFields& FFields()
{
	static FlameFields F;
	if (WoTNowMs() >= F.NextLookup)
	{
		F.NextLookup = WoTNowMs() + 1000.0;	// looked up again once a second: a map change reloads the co-op package
		UClass* C = FindObject<UClass>(ANY_PACKAGE, TEXT("CoopFlame"));
		if (C != F.Class)
			F.Ok = false;
		F.Class = C;
		if (F.Class && !F.Ok)
		{
			F.Location = WoTFieldOffset(F.Class, TEXT("Location"));
			F.XLevel = WoTFieldOffset(F.Class, TEXT("XLevel"));
			F.DeleteMe = WoTFieldOffset(F.Class, TEXT("bDeleteMe"), &F.DeleteMask);
			F.Kind = WoTFieldOffset(F.Class, TEXT("FlameKind"));
			F.Dir = WoTFieldOffset(F.Class, TEXT("FlameDir"));
			F.Length = WoTFieldOffset(F.Class, TEXT("FlameLength"));
			F.R0 = WoTFieldOffset(F.Class, TEXT("FlameR0"));
			F.R1 = WoTFieldOffset(F.Class, TEXT("FlameR1"));
			F.Heat = WoTFieldOffset(F.Class, TEXT("FlameHeat"));
			F.Smoke = WoTFieldOffset(F.Class, TEXT("FlameSmoke"));
			F.Density = WoTFieldOffset(F.Class, TEXT("FlameDensity"));
			F.Speed = WoTFieldOffset(F.Class, TEXT("FlameSpeed"));
			F.Seed = WoTFieldOffset(F.Class, TEXT("FlameSeed"));
			F.Shell = WoTFieldOffset(F.Class, TEXT("FlameShell"));
			F.Age = WoTFieldOffset(F.Class, TEXT("FlameAge"));
			F.Bend = WoTFieldOffset(F.Class, TEXT("FlameBend"));
			F.Ok = F.Location >= 0 && F.XLevel >= 0 && F.Kind >= 0 && F.Dir >= 0 && F.Length >= 0 && F.R0 >= 0 && F.R1 >= 0 && F.Heat >= 0
				&& F.Smoke >= 0 && F.Density >= 0 && F.Speed >= 0 && F.Seed >= 0 && F.Shell >= 0 && F.Age >= 0 && F.Bend >= 0;
			debugf(TEXT("WOTD3D11: flame reflection ok=%d"), (INT)F.Ok);
		}
	}
	return F;
}

void UD3D11RenderDevice::WoTFlamesCreate()
{
	FlamePass.Ok = false;
	try
	{
		std::vector<uint8_t> Vs = CompileHlsl("shaders/Flame.vert", "vs", {});
		ThrowIfFailed(Device->CreateVertexShader(Vs.data(), Vs.size(), nullptr, FlamePass.VS.TypedInitPtr()), "flame VS");
		CreatePixelShader(FlamePass.PS, "FlamePass.PS", "shaders/Flame.frag");
		D3D11_BUFFER_DESC B = {};
		B.Usage = D3D11_USAGE_DEFAULT;
		B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		B.ByteWidth = sizeof(FlameCB);
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, FlamePass.Inst.TypedInitPtr()), "flame constants");
		D3D11_BLEND_DESC Bd = {};
		Bd.RenderTarget[0].BlendEnable = TRUE;		// premultiplied: emission + scene x transmittance
		Bd.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
		Bd.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ZERO;
		Bd.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_RED | D3D11_COLOR_WRITE_ENABLE_GREEN | D3D11_COLOR_WRITE_ENABLE_BLUE;
		ThrowIfFailed(Device->CreateBlendState(&Bd, FlamePass.Blend.TypedInitPtr()), "flame blend");
		Bd.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;		// half resolution: the coverage accumulates too
		Bd.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
		Bd.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
		ThrowIfFailed(Device->CreateBlendState(&Bd, FlamePass.Accumulate.TypedInitPtr()), "flame accumulate");
		CreatePixelShader(FlamePass.Composite, "FlamePass.Composite", "shaders/FlameComposite.frag");
		D3D11_DEPTH_STENCIL_DESC Dd = {};
		Dd.DepthEnable = FALSE;		// the march clips against the scene depth itself
		Dd.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ZERO;
		Dd.DepthFunc = D3D11_COMPARISON_ALWAYS;
		ThrowIfFailed(Device->CreateDepthStencilState(&Dd, FlamePass.NoDepth.TypedInitPtr()), "flame depth");
		D3D11_RASTERIZER_DESC Rd = {};
		Rd.FillMode = D3D11_FILL_SOLID;
		Rd.CullMode = D3D11_CULL_NONE;	// both faces: the shader keeps the far one (drawn even with the camera inside the volume)
		Rd.FrontCounterClockwise = FALSE;
		Rd.DepthClipEnable = FALSE;
		ThrowIfFailed(Device->CreateRasterizerState(&Rd, FlamePass.Back.TypedInitPtr()), "flame raster");
		FlamePass.Ok = true;
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: procedural flames unavailable: %s"), to_utf16(E.what()).c_str());
	}
}

void UD3D11RenderDevice::WoTFlamesRelease()
{
	if (FlamePass.FramesWith > 0)
		debugf(TEXT("WOTD3D11: exit flames frames-with=%d max=%d cpu=%.4fms per such frame quality=%d"), (INT)FlamePass.FramesWith, (INT)FlamePass.Max,
			FlamePass.CpuMs / FlamePass.FramesWith, (INT)FlameQuality);
	FlamePass.VS.reset();
	FlamePass.PS.reset();
	FlamePass.Inst.reset();
	FlamePass.Blend.reset();
	FlamePass.NoDepth.reset();
	FlamePass.Back.reset();
	FlamePass.Accumulate.reset();
	FlamePass.Composite.reset();
	FlamePass.Ok = false;
}

int UD3D11RenderDevice::WoTFlamesDraw()
{
	if (!FlamePass.Ok || FlameQuality <= 0 || GWoTLookOriginal)
		return 0;
	FlameFields& F = FFields();
	if (!F.Ok)
		return 0;
	UObject* Found[MAX_FLAMES];
	int N = WoTGatherFromLevel((ULevel*)StrandPass.Level, F.Class, Found, MAX_FLAMES);
	if (N < 0)
	{
		N = 0;
		for (FObjectIterator It(F.Class); It && N < MAX_FLAMES; ++It)
			Found[N++] = *It;
	}
	FlameCB Insts[MAX_FLAMES];
	int NI = 0;
	const FCoords& Cam = StrandPass.Coords;
	float Steps = FlameQuality >= 2 ? 14.0f : 8.0f;
	auto& L0 = SceneBuffers.BlurLevels[0];
	// M4.7.1 (1440p measurement: the effects pass to 11 ms p99 with a stream filling the view): high and low quality march at
	// the glow pass's half-resolution target, then one upsampled composite; quality 3 marches every pixel
	bool Half = FlameQuality <= 2 && L0.VTextureRTV && L0.VTextureSRV && L0.Width > 0 && GlowPass.Sampler && FlamePass.Composite
		&& WoTSoftDepthReady();		// the half-resolution march clips by the scene depth itself
	for (int i = 0; i < N; i++)
	{
		BYTE* A = (BYTE*)Found[i];
		if (*(void**)(A + F.XLevel) != StrandPass.Level)
			continue;
		if (F.DeleteMe >= 0 && (*(DWORD*)(A + F.DeleteMe) & F.DeleteMask))
			continue;
		INT Kind = *(INT*)(A + F.Kind);
		float Dens = *(float*)(A + F.Density), R0 = *(float*)(A + F.R0), R1 = *(float*)(A + F.R1), Len = *(float*)(A + F.Length);
		if ((Kind < 1 || Kind > 3) || !(Dens > 0.005f) || !(std::max(R0, R1) > 0.5f))	// M4.7.3: kind 3 = a beam (Balefire)
			continue;
		FVector L = *(FVector*)(A + F.Location), D = *(FVector*)(A + F.Dir);
		float Dl = D.Size();
		D = Dl > 1e-3f ? D / Dl : FVector(0, 0, 1);
		float Reach = (Kind != 2 ? Len : 0.0f) + std::max(R0, R1) * 2.0f;
		if (((L - Cam.Origin) | Cam.ZAxis) < -Reach)
			continue;
		FlameCB& C = Insts[NI++];
		C.O = vec4(L.X, L.Y, L.Z, (float)Kind);
		C.A = vec4(D.X, D.Y, D.Z, std::max(Len, 1.0f));
		C.Sh = vec4(std::max(R0, 0.5f), std::max(R1, 0.5f), std::min(std::max(*(float*)(A + F.Shell), 0.0f), 0.95f), *(float*)(A + F.Seed));
		C.Lk = vec4(std::min(std::max(*(float*)(A + F.Heat), 0.0f), 1.5f), std::min(std::max(*(float*)(A + F.Smoke), 0.0f), 1.0f),
			std::min(Dens, 4.0f), *(float*)(A + F.Speed));
		C.Ex = vec4(*(float*)(A + F.Age), std::min(std::max(*(float*)(A + F.Bend), -0.5f), 0.8f), Steps, Half ? 1.0f : 0.0f);
	}
	if (NI == 0)
		return 0;
	double T0 = WoTNowMs();
	WoTStrandsBegin();
	bool Soft = WoTSoftDepthReady();
	Context->IASetInputLayout(nullptr);
	Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	ID3D11Buffer* Cbs[2] = { StrandPass.Frame.get(), FlamePass.Inst.get() };
	Context->VSSetShader(FlamePass.VS, nullptr, 0);
	Context->VSSetConstantBuffers(0, 2, Cbs);
	Context->PSSetShader(FlamePass.PS, nullptr, 0);
	Context->PSSetConstantBuffers(0, 2, Cbs);
	ID3D11ShaderResourceView* Srv[2] = { nullptr, Soft ? AOPass.BaseSRV.get() : nullptr };
	Context->PSSetShaderResources(0, 2, Srv);
	if (Half)
	{
		float Zero[4] = { 0, 0, 0, 0 };
		Context->ClearRenderTargetView(L0.VTextureRTV, Zero);
		ID3D11RenderTargetView* Rt[1] = { L0.VTextureRTV.get() };
		Context->OMSetRenderTargets(1, Rt, nullptr);
		D3D11_VIEWPORT Vp = {};
		Vp.Width = (float)L0.Width;
		Vp.Height = (float)L0.Height;
		Vp.MaxDepth = 1.0f;
		Context->RSSetViewports(1, &Vp);
		Context->OMSetBlendState(FlamePass.Accumulate, nullptr, 0xffffffff);
	}
	else
	{
		Context->OMSetBlendState(FlamePass.Blend, nullptr, 0xffffffff);
		Context->RSSetViewports(1, &StrandPass.Viewport);
	}
	// without the scene depth (MSAA) the hardware depth test stands in: front faces against the depth buffer
	Context->OMSetDepthStencilState(Soft ? FlamePass.NoDepth.get() : StrandPass.Depth.get(), 0);
	Context->RSSetState(Soft ? FlamePass.Back.get() : StrandPass.Raster.get());
	for (int i = 0; i < NI; i++)
	{
		Context->UpdateSubresource(FlamePass.Inst, 0, nullptr, &Insts[i], 0, 0);
		Context->Draw(36, 0);
		GWoTStats.FrameDrawCalls++;
	}
	ID3D11ShaderResourceView* NoSrv[2] = { nullptr, nullptr };
	Context->PSSetShaderResources(0, 2, NoSrv);
	if (Half)
	{
		// the half-resolution fire over the scene colour (premultiplied), then the strand pass's own bindings again
		ID3D11Buffer* Vb[1] = { PresentPass.PPStepVertexBuffer.get() };
		UINT Stride = sizeof(vec2), Offset = 0;
		Context->IASetVertexBuffers(0, 1, Vb, &Stride, &Offset);
		Context->IASetInputLayout(PresentPass.PPStepLayout);
		Context->VSSetShader(PresentPass.PPStep, nullptr, 0);
		Context->PSSetShader(FlamePass.Composite, nullptr, 0);
		ID3D11SamplerState* Smp[1] = { GlowPass.Sampler.get() };
		Context->PSSetSamplers(0, 1, Smp);
		ID3D11RenderTargetView* Rtc[1] = { SceneBuffers.ColorBufferView.get() };
		Context->OMSetRenderTargets(1, Rtc, nullptr);
		Context->RSSetViewports(1, &StrandPass.Viewport);
		Context->RSSetState(PresentPass.RasterizerState);
		Context->OMSetDepthStencilState(PresentPass.DepthStencilState, 0);
		Context->OMSetBlendState(FlamePass.Blend, nullptr, 0xffffffff);
		ID3D11ShaderResourceView* Src[1] = { L0.VTextureSRV.get() };
		Context->PSSetShaderResources(0, 1, Src);
		Context->Draw(6, 0);
		Context->PSSetShaderResources(0, 1, NoSrv);
		GWoTStats.FrameDrawCalls++;
		ID3D11RenderTargetView* Rt[1] = { SceneBuffers.ColorBufferView.get() };
		Context->OMSetRenderTargets(1, Rt, SceneBuffers.DepthBufferView);
		Context->IASetInputLayout(nullptr);
		ID3D11Buffer* NoVb[1] = { nullptr };
		UINT Zero = 0;
		Context->IASetVertexBuffers(0, 1, NoVb, &Zero, &Zero);
		Context->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
	}
	Context->RSSetViewports(1, &StrandPass.Viewport);
	Context->OMSetDepthStencilState(StrandPass.Depth, 0);
	Context->RSSetState(StrandPass.Raster);
	FlamePass.FramesWith++;
	FlamePass.Max = std::max<long>(FlamePass.Max, NI);
	FlamePass.CpuMs += WoTNowMs() - T0;
	if (FlamePass.Logged < 2)
	{
		FlamePass.Logged++;
		debugf(TEXT("WOTD3D11: flames drawn: %d volume(s), first kind=%d r0=%.0f r1=%.0f len=%.0f soft=%d steps=%.0f half=%d"), NI, (INT)Insts[0].O.w,
			Insts[0].Sh.x, Insts[0].Sh.y, Insts[0].A.w, (INT)Soft, Steps, (INT)Half);
	}
	return NI;
}

#endif
