// ALTERED SOURCE VERSION (zlib licence, clause 2): modified for The Wheel of Time by the Wheel of Time
// Community Mod (WOT configuration, see native/wotd3d11drv/README.md). Original: dpJudas/UT99VulkanDrv a29e9ac.

#include "Precomp.h"

IMPLEMENT_PACKAGE(WoTD3D11Drv);

#ifdef _MSC_VER
#pragma comment(lib, "Core.lib")
#pragma comment(lib, "Engine.lib")
#if defined(OLDUNREAL469SDK)
#pragma comment(lib, "Render.lib")
#endif
#pragma comment(lib, "d3d11.lib")
#pragma comment(lib, "d3dcompiler.lib")
#endif
