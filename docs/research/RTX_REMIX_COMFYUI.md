# RTX Remix 1.6, its ComfyUI integration and the Remix API (Milestone 2, Track C1/C5)

Date: 2026-10-14. All web sources were retrieved on 2026-10-14. Nothing was downloaded, installed or run.
No game file was read. Labels: **VERIFIED** (primary source quoted), **LIKELY** (strong inference),
**UNKNOWN**, **BLOCKED** (with reason).

Research by a sub-agent (web, read-only) on 2026-10-14, reviewed by the lead. This note updates `RTX_REMIX_FEASIBILITY.md` (2026-10-13). That note's runtime findings
still hold. The changes are the 1.6 announcement, the ComfyUI integration details, and the Remix API
over the 32-bit bridge.

---

## 0. Summary

| Question | Answer | Label |
|---|---|---|
| Is RTX Remix 1.6 released? | **No.** It is announced for **Friday 2026-10-23**. The latest release is `remix-1.5.2` (2026-06-16). | VERIFIED |
| What does "ComfyUI Version 2" mean? | It is the **version 2 of Remix's ComfyUI integration** shipped in Remix 1.6 (an AI-tools layout in the Toolkit sidebar that replaces the REST-API node wiring). It is **not** a ComfyUI core version: ComfyUI core is at v0.40.0 and no "2.0" exists. | VERIFIED (blog + ComfyUI releases) |
| What is the ComfyUI integration? | A custom-node pack, `NVIDIAGameWorks/ComfyUI-RTX-Remix` (Apache-2.0; tag 3.0.0, `main` at pyproject 3.1.0). The Toolkit's "AI Tools" layout connects to an external ComfyUI over HTTP (default `127.0.0.1:8188`). | VERIFIED |
| Does it need the Toolkit running? | For the REST-API nodes, yes. For texture/PBR generation inside ComfyUI, no: the PBR models are ordinary upscale-model `.pth` files that run in core nodes. | VERIFIED / LIKELY |
| Which PBR models? | **PBRify_Remix** (CC0; normal, roughness and height plus a 4× upscaler; about 167 MB total). **PBRFusion4** (Apache-2.0; 4.32 GB diffusion model plus a 76 MB albedo LoRA on FLUX.2 [klein] 4B). Neither produces a **metallic** map. | VERIFIED |
| Is a 16 GB RTX 5060 Ti enough? | Yes. The runtime accepts "any RTX GPU". AI Tools need 8 GB minimum and 12 GB recommended. PBRFusion4 needs 8 GB at 1k, 12 GB at 2k and 24 GB at 4k (4k does not fit). torch cu128+ is needed for sm_120; the local ComfyUI already runs torch 2.14.0+cu130 on this card. | VERIFIED |
| D3D7 or D3D11 support? | **None.** Remix supports D3D8/9 fixed function, with only "experimental support for simple vertex shaders". D3D7 works only through dxwrapper (compatibility fixes landed in 0.6.0). | VERIFIED |
| Remix API for a custom renderer? | It exists (`remix_c.h`, API **0.6.5**). Native use is **x64-only**. For **32-bit** clients the bridge forwards a **subset**: meshes, materials, lights, instances and config. It does **not** forward `Startup`, `Present` or `SetupCamera`, and it needs a D3D9 device to exist first. | VERIFIED (source) |
| Consequence for WoT (32-bit) | A Remix renderer must be a **32-bit D3D9 render device**, either fixed-function with world-space geometry, or D3D9 with Remix-API mesh, material and light submission over the bridge. Our D3D11 renderer cannot feed Remix. | VERIFIED + LIKELY |

---

## 1. RTX Remix 1.6 availability (C1)

- **VERIFIED.** The NVIDIA blog post "All Systems Go: Global PC App Ecosystem Ready for NVIDIA RTX Spark" (Gerardo Delgado, **2026-10-13**), <https://blogs.nvidia.com/blog/local-ai-rtx-spark-laptops-software-updates/>, says:
  - Remix 1.6 "launches Friday, Oct. 23". "The latest RTX Remix update, including DLSS 5 support, releases on Friday, Oct. 23."
  - "ComfyUI Version 2 replaces complex REST application programming interface (API) node connections" with "a dedicated AI tools layout directly in the sidebar". It lets modders "generate physically based rendering materials natively inside RTX Remix with zero API setup required."
  - "A new batch processing feature makes it easy to scale beyond single-texture experimentation to full modding projects". "an intuitive presets system lets non-technical creators adjust key settings without touching the node graph."
- **VERIFIED (not yet released).** The GitHub releases API (<https://api.github.com/repos/NVIDIAGameWorks/rtx-remix/releases>) shows the newest release as **`remix-1.5.2`, published 2026-06-16T12:39:11Z**. Before it come `remix-1.4.2` (2026-04-21) and `remix-1.3.6` (2026-01-27). No `remix-1.6*` tag exists. Toolkit tags (<https://github.com/NVIDIAGameWorks/toolkit-remix/tags>) end at **1.5.2-0 (2026-06-04)**.
- **VERIFIED.** The 1.6 ComfyUI work is visible as unreleased work in the toolkit changelog (<https://github.com/NVIDIAGameWorks/toolkit-remix/blob/main/CHANGELOG.md>, `[Unreleased]`):
  - "REMIX-4286: Reworked ComfyUI into typed job graphs on a shared job queue"
  - "Routed tagged ComfyUI texture and mesh workflow outputs through the texture and asset pipelines"
  - Job Queue and Job Details workspaces
  - The AI Tools workspace renamed "AI Tools (Experimental)"

  Earlier: 1.4.2-0 "Added experimental AI Tools integration with ComfyUI workflows"; 1.3.0 "Added ComfyUI core & widget extensions".
- **Implication.** Until 2026-10-23, every 1.6 feature is *announced*, not released. Remix 1.6 **binaries** were not available on 2026-10-14. The node pack and the PBR models already exist and are usable today.

### Remix 1.5.2 assets (VERIFIED, releases API)
`remix-1.5.2-release.zip` 231,778,218 B; `remix-toolkit-installer-1.5.2.0.zip` 6,316,765 B (the installer downloads the Toolkit). The minimum driver is not stated. Runtime 0.5.4 raised the minimum to **560.81**; the local driver is **617.42**.

---

## 2. The ComfyUI integration (C1)

### 2.1 Node pack `NVIDIAGameWorks/ComfyUI-RTX-Remix`
Source: <https://github.com/NVIDIAGameWorks/ComfyUI-RTX-Remix> (README, pyproject, requirements, LICENSE, tags, commits).

- **VERIFIED, licence:** Apache-2.0 (`LICENSE` is the plain Apache 2.0 text, with no NVIDIA additions).
- **VERIFIED, tags:** 2.0.0 (2026-01-22) through **3.0.0 (2026-02-24)**. `main` `pyproject.toml` says **version 3.1.0**. The last commits are 2026-08-20 ("REMIX-5815: Add workflow display metadata and typed workflows") and 2026-04-30 ("Add PBRFusion4_v1.0.2 workflow template").
- **VERIFIED, requirements:**
  - `requires-comfyui = ">=0.3.72"` (V3 schema API; the Remix docs also say "ComfyUI v0.3.72 or newer")
  - `requires-python >=3.10`
  - `requirements.txt` lists `huggingface-hub, numpy, OpenEXR, pillow>=12.3.0, pydantic==2.11.5, requests, torch`
  - `comfyui-frontend-package>=1.30.0` (in the pyproject)

  The README still says "v0.3.48", which is outdated.
- **VERIFIED, nodes (README):**
  - Integration nodes (category `RTX Remix`): **RTX Remix Download Model** (HuggingFace, CivitAI or URL; SHA-256 check) and **RTX Remix Save Texture** (PNG or EXR, colour space, texture-type metadata).
  - REST API nodes (category `RTX Remix > REST API`):
    - Rest API Details (port), String Constant, Start/End Context
    - Get Textures, Set Texture, Texture Type(s), Texture Type To USD Attribute
    - Ingest Texture, Get Default Directory
    - Define Layer ID, Create/Get/Remove/Save/Mute Layer, Set/Get Edit Target, Layer Type(s)
    - Open/Get Loaded/Close Project
- **VERIFIED, status:** The README says "The RTX Remix Toolkit Integration is currently a work in progress and is not yet ready for production use."
- **VERIFIED, Toolkit dependency:**
  - The REST-API workflows need the Toolkit open with a project loaded. The port is configured manually.
  - Integration workflows run *from* the Toolkit, but "can be built and tested in ComfyUI alone".
  - **LIKELY:** For our use, standalone PBR generation needs **no Toolkit**. PBRify runs through the core nodes `UpscaleModelLoader` and `ImageUpscaleWithModel`, and the outputs can go to the core `SaveImage` node or to `RTXRemixSaveTexture`.
- **VERIFIED, installation:** Through ComfyUI Manager ("RTX Remix" / `comfyui-rtx_remix`), or by `git clone` into `custom_nodes` and running `install.bat` (pip into the ComfyUI Python).

### 2.2 Toolkit side (docs)
<https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/howto/learning-aitools.html> (docs "Last updated on Oct 12, 2026"):

- **VERIFIED.** "The RTX Remix Toolkit AI Tools integrate ComfyUI". ComfyUI is a **separate install** (Desktop app recommended, Portable, or Manual). Avoid install paths that contain spaces. The default URL is `http://127.0.0.1:8188`; you connect from AI Tools → External → Host → Connect.
- **VERIFIED.** The AI Tools need an "NVIDIA GPU with at least 8 GB of VRAM", and 12 GB or more is recommended.
- **VERIFIED, batch processing:** You can multi-select prims and queue jobs. Prims that share input data are grouped into one job. Jobs persist in SQLite across restarts. Auto and Manual apply modes exist, and Stage Manager can submit jobs. (This page already describes the 1.6-style job queue.)
- **VERIFIED, model formats:** Whatever the ComfyUI workflow loads. PBRify uses `.pth` (spandrel upscale models; DAT2 and SPAN/Compact architectures). PBRFusion4 uses `.safetensors`. Outputs are PNG or EXR.

### 2.3 PBR / material models used by the shipped workflows

| Workflow (in the repo `workflows/`) | Models (exact files) | Maps | Licence | Size |
|---|---|---|---|---|
| `integration_pbrify.json`, `restapi_pbrify.json`, `restapi_pbrify_lowVRAM.json` | `4x-PBRify_UpscalerDAT2_V1.pth`; `1x-PBRify_NormalV3.pth`; `1x-PBRify_RoughnessV2.pth`; `1x-PBRify_Height.pth` (SHA-256 values are pinned in the workflow) | albedo (4× upscaled diffuse), normal, roughness, height. **No metallic.** | **CC0-1.0**; README: trained "exclusively on high quality CC0 content from ambientCG" | 140,405,038 B + 8,942,931 + 8,938,652 + 8,938,652 B ≈ **167 MB** |
| `PBRFusion4_v1.0.2.json` | `PBRFusion4.safetensors` (4.32 GB, needs the `Night1099/COMFYUI-PBRFusion4` node pack); `PBRFusion4_Albedo.safetensors` LoRA (76 MB) on **FLUX.2 [klein] 4B fp8** (`flux-2-klein-4b-fp8.safetensors`, 4,070,624,520 B) with `qwen_3_4b.safetensors` and `flux2-vae.safetensors`; `dreamshaperXL_lightningDPMSDE.safetensors` (6,939,220,250 B); upscalers `2xAoMR_mosr.safetensors` (8,547,094 B), `4x-PBRify_UpscalerSPANV4.pth`, `4x-PBRify_UpscalerSPAN_Neutral.pth` (9,016,813 B) | albedo (FLUX.2 klein and LoRA), normal_dx, roughness, height, alpha. **No metallic seen.** | PBRFusion4: **Apache-2.0** (HF card; no `base_model` declared). FLUX.2 klein 4B: Apache-2.0 (per the AssetPipeline licence registry). DreamShaper XL Lightning: **openrail++** (HF card). 2xAoMR_mosr: **CC-BY-4.0** (attribution). | ≈ 15.5 GB from scratch; ≈ 11.4 GB if the local klein, Qwen3-4B and FLUX.2 VAE are reused |

- **VERIFIED, PBRFusion4 workflow notes:** VRAM "8GB for 1k, 12GB for 2k, and 24GB for 4k".
- **VERIFIED, workflow internals:** In the visible portion of the workflow, roughness comes from a WAS "Image Filter Adjustments" node, which is **procedural, not AI**. Normal and depth come from `AIXPOLY_PBRFusion4SimpleDepthAndNormalGenerator` (normal derived from filtered depth). The workflow also uses Impact Pack, WAS, UltimateSDUpscale and KJNodes.
- **VERIFIED, PBRify release packages:** <https://api.github.com/repos/Kim2091/PBRify_Remix/releases>. `v1.7.2_ComfyOnly` (2025-05-22) `PBRify_Remix_1.7.2_ComfyUI_ONLY.zip` is 72,544,643 B. The v1.7.1 notes say ComfyUI's `spandrel` may need upgrading for newer models; the local install has spandrel 0.4.2.
- **LIKELY:** The older built-in "AI Texture Tool" in the Toolkit (changelog 2024.2.1: "Expose Inference Mode UI for AI Texture Tool") is superseded by the ComfyUI path.

### 2.4 Licences and commercial use

| Component | Licence | Label |
|---|---|---|
| ComfyUI core | **GPL-3.0** (`LICENSE`: "GNU GENERAL PUBLIC LICENSE Version 3, 29 June 2007"). Outputs are not covered by the GPL (also recorded in `<local licence register>`). | VERIFIED |
| ComfyUI-RTX-Remix nodes | Apache-2.0 | VERIFIED |
| PBRify_Remix models | CC0-1.0 | VERIFIED |
| PBRFusion4 model and nodes | Apache-2.0 (card; no base model declared) | VERIFIED (card) / base-model provenance UNKNOWN |
| 2xAoMR_mosr | CC-BY-4.0 (attribution required) | VERIFIED (HF card) |
| DreamShaper XL Lightning | openrail++ (use restrictions attached) | VERIFIED (HF card) |
| FLUX.2 [klein] 4B, Qwen3-4B, FLUX.2 VAE | Apache-2.0 | VERIFIED locally in `LICENSES.md`, 2026-10-02 |
| RTX Remix combined repo | MIT (repo page) | VERIFIED |
| dxvk-remix runtime source | zlib/libpng (`LICENSE`) | VERIFIED |
| Toolkit | Apache-2.0 (prior note, 2026-10-13; not re-fetched) | LIKELY |
| Release binaries (DLSS, NRC and other NVIDIA SDK DLLs), mod-redistribution EULA | No terms on the release page or in `RemixRuntimeBinaries.md` | **UNKNOWN**; read the files in the release zip before shipping a mod |

For this hobby, non-commercial mod, the CC0 PBRify chain is the cleanest option: no attribution and no use restrictions.

### 2.5 Hardware fit (local)

- **VERIFIED (local, read-only):** `nvidia-smi` reports **NVIDIA GeForce RTX 5060 Ti, 16311 MiB, driver 617.42**.
- **VERIFIED, Remix runtime:** "Any RTX GPU", RTX 4070 or better recommended; Windows 10 minimum, Windows 11 recommended; 32 GB RAM recommended (<https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/introduction/intro-requirements.html>).
- **VERIFIED, Blackwell sm_120 in ComfyUI:** The AssetPipeline install already runs **torch 2.14.0+cu130** on this card. Its `docs/STATUS.md` records live FLUX, TRELLIS.2 and Pixal3D runs on the RTX 5060 Ti (sm_120).
- **LIKELY:** A new ComfyUI v0.40.0 `ComfyUI_windows_portable_nvidia.7z` ships a cu13x torch. A separate `_cu126` asset exists for older stacks, and **cu126 builds do not target sm_120**, so do not pick that one.
- **VERIFIED:** PBRify models are small (DAT2 about 140 MB, the 1× models about 9 MB each) and easily fit at 2k.
- **VERIFIED:** PBRFusion4 at 2k needs about 12 GB, so it fits. 4k does not (24 GB).

---

## 3. Runtime compatibility and the Remix API (C5)

### 3.1 Graphics API support up to 1.5.2 (and announced 1.6)
- **VERIFIED.** <https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/introduction/intro-compatibility.html> says Remix "is designed for DirectX 8 and 9 games that use a fixed function pipeline". It also says "RTX Remix functions as a replacement for DirectX 9 and doesn't directly support OpenGL or older DirectX versions". There is "experimental support for simple vertex shaders", and "DirectX 9.0c games are usually mostly shader-based and probably won't work."
- **VERIFIED, release notes:**
  - 0.5.0 added the d3d8to9 wrapper.
  - 0.6.0 added "Compatibility fixes for dxwrapper DX7" (D3D7 only through the third-party dxwrapper).
  - 1.5.2 added opt-in smooth normals for D3D9 geometry and 32-bit *index buffers* (this is about geometry, not 32-bit games).
- **VERIFIED (absence):** No release up to 1.5.2 adds D3D7-native or D3D10/11/12 capture. The 1.6 blog post mentions only DLSS 5 and the AI tools.
- **VERIFIED (prior note, still valid):** XYZRHW pre-transformed vertices are not ray traced (`TODO(REMIX-760)`). WoT's `D3DDrv` submits XYZRHW, so it is **BLOCKED** for direct capture.

### 3.2 The Remix API (`remix_c.h`)
Sources: <https://github.com/NVIDIAGameWorks/dxvk-remix/blob/main/documentation/RemixSDK.md> and <https://raw.githubusercontent.com/NVIDIAGameWorks/dxvk-remix/main/public/include/remix/remix_c.h>.

- **VERIFIED.** The API is a C header (plus a C++ wrapper `remix.h`). It is "under development and may be subject to changes". `REMIXAPI_VERSION` is **0.6.5**, and incompatible minor versions refuse to initialise (`REMIXAPI_ERROR_CODE_INCOMPATIBLE_VERSION`).
- **VERIFIED.** You load it with `remixapi_lib_loadRemixDllAndInitialize(L"d3d9.dll")`, then call `Startup(remixapi_StartupInfo{hwnd, disableSrgbConversionForOutput, forceNoVkSwapchain, editorModeEnabled, combineGuiInFinalColor})`.
- **VERIFIED, interface functions:** `CreateMaterial`/`DestroyMaterial`, `CreateMesh`/`DestroyMesh`, `SetupCamera`, `DrawInstance`, `CreateLight`/`DestroyLight`, `DrawLightInstance`, `SetConfigVariable`, `Present`, `SetCameraMediumMaterial`, picking, and D3D9 interop (`dxvk_CreateD3D9`, `dxvk_RegisterD3D9Device`, `dxvk_GetExternalSwapchain`, `dxvk_GetVkImage`, `dxvk_CopyRenderingOutput`, `dxvk_SetDefaultOutput`).
- **VERIFIED, what you can submit:**
  - **Meshes:** surfaces with a *hardcoded* vertex layout `remixapi_HardcodedVertex {position[3], normal[3], texcoord[2], color}`, optional skinning.
  - **Materials:** albedo, normal, tangent and emissive textures. `OpaqueEXT` adds roughness, metallic, height (`displaceIn/Out`), alpha test and blend. There are also subsurface, translucent and portal variants. **Textures are referenced by file path.** The docs say material support "for non-file image data" is not refined.
  - **Camera:** a view/projection matrix or parameters, with types WORLD, SKY or VIEW_MODEL.
  - **Lights:** sphere (with spot shaping), rect, disk, cylinder, distant, dome, USD.
  - **Instances:** per-frame transforms, bone transforms, blend state, particles, GPU instancing.
- **VERIFIED, 64-bit only natively.** The docs say: "Remix API is 64-bit only… the game must also be 64-bit". The header errors unless 64-bit ("Remix API requires 64-bit for the ray tracing features"). `REMIX_ALLOW_X86` bypasses the check.

### 3.3 The Remix API through the 32-bit bridge — decisive for WoT
- **VERIFIED, release notes:** remix-0.6.0 says "Added support for Remix API forwarding through the bridge, enabling 32-bit games to use the Remix API".
- **VERIFIED, source** <https://raw.githubusercontent.com/NVIDIAGameWorks/dxvk-remix/main/bridge/src/client/remix_api.cpp>:
  - The 32-bit client exports `remixapi_InitializeLibrary` (`__stdcall`) and `remixapi_RegisterCallbacks` (begin-scene, end-scene and present callbacks).
  - **Forwarded:** `CreateMaterial, DestroyMaterial, CreateMesh, DestroyMesh, DrawInstance, CreateLight, DestroyLight, DrawLightInstance, SetConfigVariable`.
  - **Stubbed (fail):** `dxvk_CreateD3D9`, `dxvk_RegisterD3D9Device`.
  - **Not provided:** `Startup, Shutdown, Present, SetupCamera`, swapchain and image interop, picking.
  - Initialisation requires **`exposeRemixApi = True` in `bridge.conf`**. The bridge server "only starts in Direct3DCreate9", so the client must call `Direct3DCreate9` or `Direct3DCreate9Ex` first. The API uses the most recently created D3D9 device.
- **VERIFIED, packaging** (`RemixRuntimeBinaries.md`): The x86 package has a 32-bit `d3d9.dll` bridge client at the top level, and `.trex/` holds the x64 `NvRemixBridge.exe` and the x64 runtime `d3d9.dll`.
- **LIKELY, consequence for WoT** (32-bit UE1-derivative, our own render device):
  1. A Remix path must be a **32-bit D3D9 render device**, for example `WoTRemixDrv`. It creates a real D3D9 device through the bridge's `d3d9.dll` and keeps D3D9 for the camera (`SetTransform(D3DTS_VIEW/PROJECTION)`), presentation (`Present`), and anything not forwarded (UI, sky, effects).
  2. World BSP, meshes, materials (with PBR file paths) and lights can then be submitted either as world-space D3D9 fixed-function draws (the D3D9DrvRTX approach), or through the forwarded Remix API calls (`CreateMesh`/`DrawInstance`/`CreateMaterial`/`CreateLight`). The API route gives stable hashes and explicit PBR materials and lights, and avoids relying on draw-call hashing.
  3. **Our D3D11 renderer cannot be a Remix client.** No D3D11 capture exists, and an in-process x64 API is impossible in a 32-bit game. The D3D11 renderer can still share the world-space batching and material-table code with a future D3D9/Remix device.
  4. Dynamic and procedural UE1 textures (fire, water, palette animation) would have to be written to files for API materials, or rely on D3D9 texture capture. This is UNKNOWN until a prototype is built.
- **UNKNOWN:** How well the bridge-forwarded API performs per frame (IPC per call). Use `DrawInstance` with persistent meshes and `GpuInstancingEXT` to limit the call count. Whether Remix 1.6 changes bridge API coverage is also unknown, because there are no 1.6 notes yet.

---

## 4. Answers for the lead engineer (C1 checklist)

| Item | Answer | Label |
|---|---|---|
| Remix 1.6 release / tag | Announced for 2026-10-23; no tag on 2026-10-14; latest is `remix-1.5.2` (2026-06-16) | VERIFIED |
| ComfyUI integration | Custom node pack (Apache-2.0), plus the Toolkit "AI Tools" layout acting as a client of an external ComfyUI on :8188. 1.6 adds "ComfyUI Version 2" (sidebar layout, batch, presets) | VERIFIED (announced parts unreleased) |
| Needs Toolkit running? | REST nodes yes; standalone PBR generation no | VERIFIED / LIKELY |
| OS / GPU / VRAM / driver | Windows 10+ (11 recommended); any RTX; AI Tools 8 GB minimum and 12 GB recommended; driver ≥ 560.81 since 0.5.4 (newer minimum not stated) | VERIFIED |
| Python / ComfyUI minimum | Python ≥ 3.10; ComfyUI ≥ 0.3.72; frontend ≥ 1.30.0; pins `pydantic==2.11.5` and `pillow>=12.3.0`; needs `OpenEXR` | VERIFIED |
| PBR models | PBRify_Remix (CC0): normal, roughness, height and 4× albedo upscale. PBRFusion4 (Apache-2.0): AI albedo via FLUX.2 klein and LoRA, normal/depth model, procedural roughness. **Neither makes metallic.** | VERIFIED |
| Batch | Toolkit job queue (multi-prim, SQLite); 1.6 "batch processing" announced; ComfyUI itself can batch-load folders | VERIFIED / announced |
| Asset replacement | Toolkit ingests textures into USD layers (REST nodes: Ingest Texture, Set Texture, layers). Requires a Remix capture of the game, so it is **BLOCKED for WoT until a D3D9/Remix render device exists** | VERIFIED + reasoning |
| Formats | Model files `.pth` / `.safetensors`; outputs PNG/EXR; Toolkit ingests to DDS/RTXIO | VERIFIED (DDS/RTXIO from the 1.5 notes, LIKELY in detail) |
| RTX 5060 Ti 16 GB | Supported; PBRify trivially, PBRFusion4 up to 2k | VERIFIED |
| Licences | See §2.4. Shipped-binary EULA is UNKNOWN | mixed |

## 5. Sources (all retrieved 2026-10-14)
- <https://blogs.nvidia.com/blog/local-ai-rtx-spark-laptops-software-updates/> (2026-10-13; 1.6 announcement)
- <https://github.com/NVIDIAGameWorks/rtx-remix/releases>, <https://api.github.com/repos/NVIDIAGameWorks/rtx-remix/releases/tags/remix-1.5.2>
- <https://github.com/NVIDIAGameWorks/toolkit-remix/tags>, <https://github.com/NVIDIAGameWorks/toolkit-remix/blob/main/CHANGELOG.md>
- <https://github.com/NVIDIAGameWorks/ComfyUI-RTX-Remix> (README, `/tags`, `/commits/main`, `pyproject.toml`, `requirements.txt`, `LICENSE`, `workflows/*.json`)
- <https://github.com/Kim2091/PBRify_Remix>, `api.github.com/repos/Kim2091/PBRify_Remix/{contents/Models,releases}`, `.../Kim2091-Models/releases/tags/4x-PBRify_UpscalerDAT2_V1`
- <https://huggingface.co/NightRaven109/PBRFusion4> (+ API and tree), <https://github.com/Night1099/COMFYUI-PBRFusion4>
- HF API: `Phips/2xAoMR_mosr`, `oguzm/dreamshaper-xl-lightning-dpmsde`, `black-forest-labs/FLUX.2-klein-4b-fp8`
- RTX Remix docs: `intro-requirements.html`, `intro-compatibility.html`, `howto/learning-aitools.html` (docs updated 2026-10-12)
- <https://github.com/NVIDIAGameWorks/dxvk-remix> README, `documentation/RemixSDK.md`, `documentation/RemixRuntimeBinaries.md`, `public/include/remix/remix_c.h`, `bridge/src/client/remix_api.cpp`, `LICENSE` (zlib)
- <https://github.com/comfyanonymous/ComfyUI/releases> (v0.40.0 on 2026-10-13; no "2.0"), `api.github.com/.../releases/latest`, `LICENSE` (GPL-3.0)

---

## 6. Conclusion for the project (C5, 2026-10-14)

- **Does 1.6 change the WoT runtime limitation?** No evidence of it: 1.6 (unreleased until
  2026-10-23) is announced with DLSS 5 and AI tools only; no D3D7/D3D11 capture. Status for the
  original renderer stays **BLOCKED** (pre-transformed XYZRHW vertices).
- **Is a D3D9 experiment justified now?** Not in Milestone 2 (no second renderer this milestone).
  New evidence makes it *more concrete* for later: a 32-bit **D3D9 render device** that creates its
  device through the Remix bridge and submits world meshes, PBR materials (texture **file paths** —
  the same files our `HDTextures` override folder already uses) and lights through the
  bridge-forwarded Remix API, keeping camera/Present on D3D9. WoTD3D11Drv proved that our own
  device can see world geometry, textures and lights in world space through the WoT interface.
- **Re-check after 2026-10-23**: 1.6 release notes for bridge API coverage (`SetupCamera`,
  `Present`), runtime EULA for redistribution, and the "ComfyUI Version 2" tooling.
