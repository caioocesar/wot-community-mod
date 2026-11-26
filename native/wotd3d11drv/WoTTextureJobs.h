// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// Milestone 3.3, Track A3: HD texture / material map loading without frame stalls.
//
// * Baked cache: next to an override "<name>.png" an optional "<name>.dds" made by
//   `python -m wotlab texcache` holds the complete mip chain, BC7 (colour), BC5 (normal maps,
//   x/y only) or RGBA8. It is used only when it records the PNG's current size and write time
//   (otherwise the PNG is decoded as before) and when the device supports the format
//   (CheckFormatSupport). PNG overrides keep working unchanged.
// * Background decoding: one worker thread reads the DDS or decodes the PNG (WIC) and builds the
//   mips into its own VirtualAlloc buffers. It never calls the engine (whose allocator and log
//   are not thread-safe) and never touches the D3D11 device (created single-threaded).
// * Upload scheduling: the render thread creates the GPU textures of finished jobs at the start
//   of a frame (Lock), within a small time budget; until then the original texture / the
//   original (not normal-mapped) shading is drawn.
// Setting AsyncTextureLoading=False performs the same work synchronously on first use.
#pragma once

#ifdef WOT

#include <string>

class UD3D11RenderDevice;
class CachedTexture;
struct WoTMaterial;

void WoTJobsInit(UD3D11RenderDevice* R, bool Async, double BudgetMs);
void WoTJobsShutdown();

// Albedo override for a game texture being uploaded. Returns true when the HD texture was put
// into Tex now (synchronous mode); false when a background job was queued (or nothing to do).
bool WoTJobsRequestAlbedo(UD3D11RenderDevice* R, CachedTexture* Tex, const FTextureInfo& Info, const std::wstring& File, int Masked);

// Normal / roughness maps of a material (sets M.PendingJobs; completes M.Loaded when done).
void WoTJobsRequestMaterial(UD3D11RenderDevice* R, WoTMaterial& M);

// Render thread, once per frame: create GPU textures for finished jobs (time budget).
void WoTJobsPump(UD3D11RenderDevice* R);

// True while any job is queued, running or waiting for its upload.
bool WoTJobsBusy();

// Statistics (render thread).
extern long GWoTJobsQueued, GWoTJobsDone, GWoTJobsFromCache, GWoTJobsFailed, GWoTJobsDiscarded;
extern double GWoTJobsCreateMsMax;

#endif
