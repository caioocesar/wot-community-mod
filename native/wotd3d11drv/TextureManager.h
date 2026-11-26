// ALTERED SOURCE VERSION (zlib licence, clause 2): modified for The Wheel of Time by the Wheel of Time
// Community Mod (WOT configuration, see native/wotd3d11drv/README.md). Original: dpJudas/UT99VulkanDrv a29e9ac.
#pragma once

#include <unordered_map>

struct FTextureInfo;
class UD3D11RenderDevice;
class CachedTexture;

class TextureManager
{
public:
	TextureManager(UD3D11RenderDevice* renderer);
	~TextureManager();

	void UpdateTextureRect(FTextureInfo* info, int x, int y, int w, int h);
	CachedTexture* GetTexture(FTextureInfo* info, bool masked);

	void ClearCache();
	int GetTexturesInCache() { return TextureCache[0].size() + TextureCache[1].size(); }
#ifdef WOT
	// WOT (M3.3): lookup without creating, for background HD loads that finish later.
	CachedTexture* FindCached(int masked, QWORD cacheID)
	{
		auto it = TextureCache[masked ? 1 : 0].find(cacheID);
		return it != TextureCache[masked ? 1 : 0].end() ? it->second.get() : nullptr;
	}
#endif

	CachedTexture* GetNullTexture()
	{
		if (NullTexture)
			return NullTexture.get();
		return CreateNullTexture();
	}

private:
	void UploadTexture(FTextureInfo* info, bool masked, CachedTexture* tex);
	CachedTexture* CreateNullTexture();

	CachedTexture* GetFromCache(int masked, QWORD cacheID);

	UD3D11RenderDevice* renderer = nullptr;
	std::unordered_map<QWORD, std::unique_ptr<CachedTexture>> TextureCache[2];
	std::unique_ptr<CachedTexture> NullTexture;

	std::pair<QWORD, CachedTexture*> LastTextureResult[2];
};
