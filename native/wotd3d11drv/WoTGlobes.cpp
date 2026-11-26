// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// M4.6.1: luminous globes - the Light Orb as a shaded sphere (docs/research/LIGHT_ORB_SPEC.md).
//
// Owner review of M4.6: the orb was "too transparent". An additive sprite cannot hide what is behind it - the
// darker the wall, the more the wall shows through, and brighter light only washes it out. A globe of light needs
// an opaque body: here every CoopGlobe actor is drawn as a sphere impostor (one camera-facing quad, the pixel
// shader intersects the view ray with the sphere) with premultiplied alpha - the body covers the scene behind it
// (opacity ~0.95, anti-aliased round limb), it is shaded (white-hot heart, the Source's colour towards the rim,
// a slow soft drift of brightness), and outside the limb a restrained halo is added (alpha 0: pure light). It is
// depth-aware: the world in front hides it (hardware depth at the front of the sphere, and per pixel against the
// scene depth of the AO base target when that is available); the halo fades where geometry is close.
//
// Instances: CoopGlobe actors of the co-op mod (client-local cosmetic actors), read through the engine's
// reflection each frame like CoopStrandFx. Drawn in the strand slot (after the 3D view, before the canvas),
// before the ribbons so the threads that form the orb are seen over it.
#include "Precomp.h"
#include "UD3D11RenderDevice.h"
#include "WoTMaterials.h"
#include "WoTCompat.h"
#include "UTF16.h"

#ifdef WOT

namespace
{
	struct GlobeCB
	{
		vec4 C, Body, Halo, Par;
	};

	struct GlobeFields
	{
		UClass* Class = nullptr;
		INT Location = -1, XLevel = -1, DeleteMe = -1, Radius = -1, Color = -1, Opacity = -1, HaloColor = -1, Halo = -1,
			HaloSize = -1, Intensity = -1, Seed = -1, Flags = -1;
		DWORD DeleteMask = 0;
		bool Ok = false;
		double NextLookup = 0.0;
	};

	const int MAX_GLOBES = 32;
}

static GlobeFields& GFields()
{
	static GlobeFields F;
	if (WoTNowMs() >= F.NextLookup)
	{
		F.NextLookup = WoTNowMs() + 1000.0;	// the co-op package loads after the renderer
		// M4.6.1: looked up again once a second - a network client finds the class in the front end, and the map change
		// reloads the co-op package: the old class pointer then matches nothing (nothing was drawn on clients)
		UClass* C = FindObject<UClass>(ANY_PACKAGE, TEXT("CoopGlobe"));
		if (C != F.Class)
			F.Ok = false;
		F.Class = C;
		if (F.Class && !F.Ok)
		{
			F.Location = WoTFieldOffset(F.Class, TEXT("Location"));
			F.XLevel = WoTFieldOffset(F.Class, TEXT("XLevel"));
			F.DeleteMe = WoTFieldOffset(F.Class, TEXT("bDeleteMe"), &F.DeleteMask);
			F.Radius = WoTFieldOffset(F.Class, TEXT("GlobeRadius"));
			F.Color = WoTFieldOffset(F.Class, TEXT("GlobeColor"));
			F.Opacity = WoTFieldOffset(F.Class, TEXT("GlobeOpacity"));
			F.HaloColor = WoTFieldOffset(F.Class, TEXT("GlobeHaloColor"));
			F.Halo = WoTFieldOffset(F.Class, TEXT("GlobeHalo"));
			F.HaloSize = WoTFieldOffset(F.Class, TEXT("GlobeHaloSize"));
			F.Intensity = WoTFieldOffset(F.Class, TEXT("GlobeIntensity"));
			F.Seed = WoTFieldOffset(F.Class, TEXT("GlobeSeed"));
			F.Flags = WoTFieldOffset(F.Class, TEXT("GlobeFlags"));
			F.Ok = F.Location >= 0 && F.XLevel >= 0 && F.Radius >= 0 && F.Color >= 0 && F.Opacity >= 0 && F.HaloColor >= 0 && F.Halo >= 0
				&& F.HaloSize >= 0 && F.Intensity >= 0 && F.Seed >= 0 && F.Flags >= 0;
			debugf(TEXT("WOTD3D11: globe reflection ok=%d (CoopGlobe Radius=%d Color=%d Opacity=%d)"), (INT)F.Ok, F.Radius, F.Color, F.Opacity);
		}
	}
	return F;
}

void UD3D11RenderDevice::WoTGlobesCreate()
{
	GlobePass.Ok = false;
	try
	{
		std::vector<uint8_t> Vs = CompileHlsl("shaders/Globe.vert", "vs", {});
		ThrowIfFailed(Device->CreateVertexShader(Vs.data(), Vs.size(), nullptr, GlobePass.VS.TypedInitPtr()), "globe VS");
		CreatePixelShader(GlobePass.PS, "GlobePass.PS", "shaders/Globe.frag");
		D3D11_BUFFER_DESC B = {};
		B.Usage = D3D11_USAGE_DEFAULT;
		B.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
		B.ByteWidth = sizeof(GlobeCB);
		ThrowIfFailed(Device->CreateBuffer(&B, nullptr, GlobePass.Inst.TypedInitPtr()), "globe instance constants");
		// premultiplied alpha: the body covers what is behind it, the halo (alpha 0) only adds light
		D3D11_BLEND_DESC Bd = {};
		Bd.RenderTarget[0].BlendEnable = TRUE;
		Bd.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
		Bd.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
		Bd.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ZERO;
		Bd.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ONE;
		Bd.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_RED | D3D11_COLOR_WRITE_ENABLE_GREEN | D3D11_COLOR_WRITE_ENABLE_BLUE;
		ThrowIfFailed(Device->CreateBlendState(&Bd, GlobePass.Blend.TypedInitPtr()), "globe blend");
		GlobePass.Ok = true;
	}
	catch (const std::exception& E)
	{
		debugf(TEXT("WOTD3D11: luminous globes unavailable: %s"), to_utf16(E.what()).c_str());
	}
}

void UD3D11RenderDevice::WoTGlobesRelease()
{
	if (GlobePass.FramesWith > 0)
		debugf(TEXT("WOTD3D11: exit globes frames-with=%d max-globes=%d"), (INT)GlobePass.FramesWith, (INT)GlobePass.MaxGlobes);
	GlobePass.VS.reset();
	GlobePass.PS.reset();
	GlobePass.Inst.reset();
	GlobePass.Blend.reset();
	GlobePass.Ok = false;
}

int UD3D11RenderDevice::WoTGlobesDraw()
{
	if (!GlobePass.Ok || !GlobePass.Enabled)
		return 0;
	GlobeFields& F = GFields();
	if (!F.Ok)
		return 0;
	UObject* Found[MAX_GLOBES];
	int N = WoTGatherFromLevel((ULevel*)StrandPass.Level, F.Class, Found, MAX_GLOBES);
	if (N < 0)
	{
		N = 0;
		for (FObjectIterator It(F.Class); It && N < MAX_GLOBES; ++It)
			Found[N++] = *It;
	}
	GlobeCB Insts[MAX_GLOBES];
	float Depth[MAX_GLOBES];
	int NI = 0;
	const FCoords& Cam = StrandPass.Coords;
	for (int i = 0; i < N; i++)
	{
		BYTE* A = (BYTE*)Found[i];
		if (*(void**)(A + F.XLevel) != StrandPass.Level)
			continue;
		if (F.DeleteMe >= 0 && (*(DWORD*)(A + F.DeleteMe) & F.DeleteMask))
			continue;
		float Radius = *(float*)(A + F.Radius), Opacity = *(float*)(A + F.Opacity), Halo = *(float*)(A + F.Halo);
		if (!(Radius > 0.05f) || !(Opacity > 0.002f || Halo > 0.002f))
			continue;
		FVector L = *(FVector*)(A + F.Location), Col = *(FVector*)(A + F.Color), HCol = *(FVector*)(A + F.HaloColor);
		float Z = (L - Cam.Origin) | Cam.ZAxis;
		if (Z < -Radius * 4.0f)
			continue;	// behind the viewer
		GlobeCB& G = Insts[NI];
		G.C = vec4(L.X, L.Y, L.Z, Radius);
		G.Body = vec4(Col.X, Col.Y, Col.Z, std::min(std::max(Opacity, 0.0f), 1.0f));
		G.Halo = vec4(HCol.X, HCol.Y, HCol.Z, std::max(Halo, 0.0f));
		G.Par = vec4(std::max(*(float*)(A + F.Intensity), 0.0f), std::max(*(float*)(A + F.HaloSize), 1.1f), *(float*)(A + F.Seed), (float)*(INT*)(A + F.Flags));
		Depth[NI] = Z;
		NI++;
	}
	if (NI == 0)
		return 0;
	// far to near: premultiplied bodies cover correctly when two orbs overlap
	for (int i = 1; i < NI; i++)
		for (int j = i; j > 0 && Depth[j] > Depth[j - 1]; j--)
		{
			std::swap(Depth[j], Depth[j - 1]);
			std::swap(Insts[j], Insts[j - 1]);
		}

	WoTStrandsBegin();
	bool Soft = WoTSoftDepthReady();
	ID3D11Buffer* Cbs[2] = { StrandPass.Frame.get(), GlobePass.Inst.get() };
	Context->VSSetShader(GlobePass.VS, nullptr, 0);
	Context->VSSetConstantBuffers(0, 2, Cbs);
	Context->PSSetShader(GlobePass.PS, nullptr, 0);
	Context->PSSetConstantBuffers(0, 2, Cbs);
	ID3D11ShaderResourceView* PsSrv[2] = { nullptr, Soft ? AOPass.BaseSRV.get() : nullptr };
	Context->PSSetShaderResources(0, 2, PsSrv);
	Context->OMSetBlendState(GlobePass.Blend, nullptr, 0xffffffff);
	for (int i = 0; i < NI; i++)
	{
		Context->UpdateSubresource(GlobePass.Inst, 0, nullptr, &Insts[i], 0, 0);
		Context->Draw(6, 0);
		GWoTStats.FrameDrawCalls++;
	}
	GlobePass.Last.assign((const uint8_t*)Insts, (const uint8_t*)(Insts + NI));	// M4.7: the glow pass draws them again
	GlobePass.Drawn = NI;
	GlobePass.FramesWith++;
	GlobePass.MaxGlobes = std::max<long>(GlobePass.MaxGlobes, NI);
	if (GlobePass.Logged < 3)
	{
		GlobePass.Logged++;
		debugf(TEXT("WOTD3D11: globes drawn: %d, soft=%d, first r=%.1f opacity=%.2f"), NI, (INT)Soft, Insts[0].C.w, Insts[0].Body.w);
	}
	return NI;
}

#endif
