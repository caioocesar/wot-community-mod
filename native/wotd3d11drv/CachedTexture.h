// ALTERED SOURCE VERSION (zlib licence, clause 2): modified for The Wheel of Time by the Wheel of Time
// Community Mod (WOT configuration, see native/wotd3d11drv/README.md). Original: dpJudas/UT99VulkanDrv a29e9ac.
#pragma once

class CachedTexture
{
public:
	ComPtr<ID3D11Texture2D> Texture;
	ComPtr<ID3D11ShaderResourceView> View;
	int RealtimeChangeCount = 0;
	int DummyMipmapCount = 0;
#ifdef WOT
	bool IsOverride = false; // WOT: RGBA8 HD override (WoTHDTextures), never re-uploaded from P8 data
#endif

	float UScale = 0.0f;
	float VScale = 0.0f;
	float PanX = 0.0f;
	float PanY = 0.0f;
	float UMult = 0.0f;
	float VMult = 0.0f;
};
