// Original work - Wheel of Time Community Mod. MIT licence (see native/README.md).
//
// True-colour HD texture overrides (Milestone 2, A3). WoT's own texture import always quantizes
// to 8-bit paletted data (ADR-014), so higher-quality replacement art is delivered to the GPU by
// the renderer instead: when a texture is first uploaded, the device looks for
//     <game>\HDTextures\<Package>.<Group>.<Name>.png      (full engine path, case-insensitive)
// and, if present, creates an RGBA8 texture from it (any power-of-two size up to 4096; mips are
// generated with gamma-correct box filtering) in place of the paletted data. UV mapping is
// unchanged because texture coordinates are normalised by the ORIGINAL texture size, so a
// 1024-pixel override of a 256-pixel texture simply carries four times the detail.
// Nothing in the game packages is changed; removing the folder restores the original look.
#pragma once

#ifdef WOT

#include <vector>
#include <string>
#include <cstdint>

struct WoTHDImage
{
	int Width = 0, Height = 0;
	std::vector<std::vector<uint32_t>> Mips;	// RGBA8 (R in the low byte), level 0 first
};

// Scans the override folder once (called from Init). Returns the number of files found.
int WoTHDScan(bool Enabled);

// Decodes any PNG to RGBA8 (R in the low byte) through WIC.
bool WoTHDDecodeFile(const std::wstring& File, int& W, int& H, std::vector<uint32_t>& Pixels);

// Loads the override for Info.Texture (if any) into Out. False when there is none or it is invalid.
// (Synchronous M2-M3.2 path; since M3.3 used only with WOT_HD_MIP_VERIFY, see WoTTextureJobs.h.)
bool WoTHDLoad(const FTextureInfo& Info, WoTHDImage& Out);

// M3.3: the override file for Info.Texture ("" if none), without decoding it.
std::wstring WoTHDFileFor(const FTextureInfo& Info);

// M4.5 D4: AssetPipeline flipbook frames. HDTextures\*.vfx.ini (written by `wotlab vfx`) maps frame
// textures of the mod package ("<prefix>NN") to cells of true-colour atlases that are read in place
// from the AssetPipeline delivery (never copied). Their index entries are virtual paths
// "vfx:<set>:<frame>"; WoTVfxCell crops (and tints) the cell. Thread-safe (texture jobs call it).
bool WoTVfxCell(const wchar_t* VirtualPath, int& W, int& H, std::vector<uint32_t>& Pixels);
extern long GWoTVfxFrames, GWoTVfxSets;

// Statistics for the WOTD3D11 log lines.
extern long GWoTHDLoaded, GWoTHDFailed;
// M4: the run-time look comparison (WOTLOOK): true = the original textures, no overrides.
extern bool GWoTLookOriginal;
// CPU milliseconds of the most recent override's PNG decode and mip generation (M3.1 split).
extern double GWoTHDDecodeMs, GWoTHDMipsMs;

#endif
