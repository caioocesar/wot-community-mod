# Third-party notices

This file lists everything in or around this repository that is **not** original work of this
project, and under which terms it is used. Nothing in the "not included" sections is
redistributed here.

## 1. Included in this repository

### dpJudas' D3D11Drv (zlib licence)

`native/wotd3d11drv/` is a fork of the Direct3D 11 render device from
[dpJudas/UT99VulkanDrv](https://github.com/dpjudas/UT99VulkanDrv), pinned at commit
`a29e9ac0df1c60ad302d91bc3a51ab026c1a307c` (2025-02-13).

> Copyright (c) 2020-2023 Magnus Norddahl
>
> This software is provided 'as-is', without any express or implied warranty. In no event will the
> authors be held liable for any damages arising from the use of this software.
>
> Permission is granted to anyone to use this software for any purpose, including commercial
> applications, and to alter it and redistribute it freely, subject to the following restrictions:
>
> 1. The origin of this software must not be misrepresented; you must not claim that you wrote the
>    original software. If you use this software in a product, an acknowledgment in the product
>    documentation would be appreciated but is not required.
> 2. Altered source versions must be plainly marked as such, and must not be misrepresented as being
>    the original software.
> 3. This notice may not be removed or altered from any source distribution.

The full text is kept in `native/wotd3d11drv/LICENSE-zlib.txt`. Its last heading ("License for
Thirdparty/ut432pubsrc") is copied from the upstream file and refers to a folder of the upstream
repository that is **not** part of this repository.

| Status | Files |
|---|---|
| **Unmodified upstream** (zlib) | `ComPtr.h`, `CycleTimer.cpp/.h`, `FileResource.h`, `halffloat.cpp/.h` (based on "Fast Half Float Conversions" by Jeroen van der Zijp), `mat.cpp/.h`, `Precomp.cpp/.h`, `TextureUploader.h`, `UploadManager.h`, `UTF16.cpp/.h`, `vec.h` |
| **Altered by this project** (zlib, clause 2: each begins with `// ALTERED SOURCE VERSION`) | `CachedTexture.h`, `D3D11Drv.cpp`, `FileResource.cpp`, `TextureManager.cpp/.h`, `TextureUploader.cpp`, `UD3D11RenderDevice.cpp/.h`, `UploadManager.cpp` |
| **Original work of this project** (MIT) | `WoT*.cpp/.h` (`WoTCompat`, `WoTHDTextures`, `WoTMaterials`, `WoTTextureJobs`, `WoTMoonShadow`, `WoTSpellShadow`, `WoTAmbientOcclusion`, `WoTDistort`, `WoTFlames`, `WoTGlobes`, `WoTStrands`) |

Altered files stay under the zlib licence; our changes inside them are offered under the same
terms. Every change is inside `#ifdef WOT` or marked `WOT:`. By line count, `native/` is roughly
5.9k lines original (MIT), 7.8k lines altered upstream and 4.4k lines unmodified upstream.

## 2. Needed to build, not included

| Component | Why it is needed | Terms | How you get it |
|---|---|---|---|
| Unreal 226 Gold public headers (Epic Games) | `native/build.py` compiles the renderer against them | Epic's terms for these headers (they ship inside the upstream D3D11Drv repository under a non-commercial-use licence). **Never redistributed here**: the build script copies them from your own clone into a build folder outside the repository and patches them there. | Clone `dpjudas/UT99VulkanDrv` at the pinned commit (see `docs/building.md`) |
| `Core.dll` / `Engine.dll` of the game | The build generates import libraries from the **export names** of these two DLLs | Part of the proprietary game | Your own legitimate installation |
| Microsoft Visual Studio (MSVC x86 toolset, Windows SDK) | Compiler, linker, `d3dcompiler_47` | Microsoft's licence terms | Visual Studio Build Tools |

## 3. Python dependencies (installed from PyPI, not bundled)

| Package | Licence |
|---|---|
| numpy | BSD-3-Clause |
| Pillow | MIT-CMU (HPND) |
| scipy | BSD-3-Clause |
| scikit-image | BSD-3-Clause |

## 4. Optional data and tools, not included

| Item | Used by | Note |
|---|---|---|
| Cinzel and EB Garamond fonts | `tools/wotlab/coopui.py` bakes bitmap glyph atlases for the co-op HUD | SIL Open Font License 1.1. Download them yourself; the generated atlases are derivatives permitted by the OFL. |
| Strand-set data (`assetpipeline.strand_set/1`) and VFX flipbooks from the maintainer's separate, private AssetPipeline project | `wotlab strands`, `wotlab vfx`, `WoTStrands.cpp` | **Not published** (their licensing review is still open). The renderer and the mod run without them: the renderer logs "woven strands off" and the effects keep their sprites. |
| dgVoodoo2, Real-ESRGAN, FLUX.2 klein, ComfyUI, Blender, Poly Haven CC0 scans | Experiments recorded in `docs/` and `experiments/` | Used locally by the maintainer for research. Licences as recorded in `docs/DECISIONS.md` (ADR-010, ADR-021, ADR-024) and `docs/research/`; verify them yourself before relying on them. No weights, scans or generated art are included. |

## 5. Never included

*The Wheel of Time* (1999) executables, libraries, packages, maps, textures, sounds, music,
movies, localisation files, extracted or exported assets and recovered script source. See
[docs/legal.md](docs/legal.md) and the guard in `tools/wotaudit/repoguard.py`.
