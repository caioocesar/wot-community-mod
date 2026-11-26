# NVIDIA technologies for the Wheel of Time (1999) mod: research report

- Date: 2026-10-13
- Scope: web research only. Nothing was downloaded, executed, installed or configured. No sign-ins and no bot-protection bypass. Some pages returned HTTP 403 (PCGamingWiki, guru3d story page, PC Games Hardware, Nexus Mods, mezha.ua), so they were not read. Where only a search snippet was available, the claim is labelled no higher than LIKELY.
- Target stack: WoT.exe (UE1 derivative, D3D7 renderer) -> dgVoodoo2 v2.87.5 -> D3D11 or D3D12.
- Labels:
  - **VERIFIED**: an official NVIDIA page or document says so (quoted or closely paraphrased).
  - **LIKELY**: reputable secondary sources agree, or the claim is a strong inference from official text.
  - **UNKNOWN**: no source found, or the sources conflict.
- Secondary sources are marked *(secondary)*.

---

## Summary table

| # | Question | Answer | Label |
|---|---|---|---|
| 1a | What Smooth Motion is | Driver-based AI frame interpolation that infers one extra frame between two rendered frames, for games without DLSS Frame Generation. The game needs no integration. | VERIFIED [N1] |
| 1b | GPU support | Launched on RTX 50 (NVIDIA app 11.0.2, ~Jan 30 2025, with the RTX 50 launch driver ~572.16). RTX 40 added Aug 18-19 2025 (NVIDIA app update plus a new Game Ready Driver, reported as 581.08). RTX 20/30 have no official support; community DLL hacks exist. | VERIFIED (RTX 50, RTX 40, date) / LIKELY (driver numbers) [N1][N2][S1][S2][S13] |
| 1c | APIs | DX11 and DX12 at launch. Vulkan added ~May 2025 and confirmed by NVIDIA in Aug 2025. OpenGL: no source mentions it. | VERIFIED (DX11/DX12/Vulkan) / UNKNOWN (OpenGL) [N1][N2][N3] |
| 1d | How to enable | NVIDIA App > Graphics > Program settings > [game] > Driver Settings > Smooth Motion. Per program, with no documented global toggle. Needs an NVIDIA driver profile; Profile Inspector can force it (the RTX 40 preview driver used this route). Linux: `NVPRESENT_ENABLE_SMOOTH_MOTION=1`. | VERIFIED (per-program path, Linux env var) / LIKELY (profile requirement, Inspector) [N1][N2][N3][S3][S4] |
| 1e | Fullscreen, flip model, VSync, G-SYNC | NVIDIA documents no fullscreen or flip-model requirement. Works with VRR per DSOGaming. Frame limiters placed after Smooth Motion add large latency; cap the game at about half the display rate before FG. The Windows driver has no built-in limiter for this per NVIDIA forum staff (Linux context). | UNKNOWN (fullscreen/flip) / LIKELY (VRR, limiter guidance) [S3][N9] |
| 1f | Limitations | About +10 ms latency in DSOGaming tests. Ghosting on HUD/crosshair, blur in fast motion. Crashes with RTSS/Afterburner. Must not be combined with native DLSS-FG. Press claims it works best at 60-120 fps base. | VERIFIED (no combining with DLSS-FG) / LIKELY (rest) [N3][S3][S4][S5] |
| 1g | Wrapped and old games (dgVoodoo, DXVK) | No source tests Smooth Motion on dgVoodoo output. Press reports it working with Vulkan emulators and Proton/DXVK. dgVoodoo presents a real D3D11/D12 swap chain, so it should qualify technically, but it is untested and may need a manual profile. | UNKNOWN (dgVoodoo) / LIKELY (DXVK/Vulkan) [S6][S7] |
| 1h | Game simulation timing | Frame generation is "transparent to the game engine". Generated frames are created at presentation, so the engine's tick count and DeltaTime are unchanged. Only displayed fps and latency change. | VERIFIED (Linux doc wording) / LIKELY (Windows) [N3][N1] |
| 2 | DLSS by generation | SR, DLAA and RR: RTX 20/30/40/50. FG (2x): RTX 40/50. MFG 3x/4x: RTX 50 only. DLSS 4.5 adds MFG 6X and Dynamic MFG, RTX 50 only, Dynamic MFG shipped Mar 31 2026. DLSS 4.5 second-generation transformer SR (models M/L) runs on all RTX, but RTX 20/30 lack FP8, so NVIDIA suggests Model K there. | VERIFIED [N4][N5][N6][N7] |
| 3a | Streamline version and licence | v2.14.1 (Sep 8 2026, matching "SL 2.14.1 / NGX 310.9.1" in the DLSS 4.5 UE plugin). The Streamline source is MIT-style. DLSS binaries fall under the NVIDIA RTX SDKs License (Mar 14 2024) plus the RTX Supplement. | VERIFIED [N8][N10][N11][N12] |
| 3b | APIs per feature | Streamline engine requirement is "DirectX 11/DirectX 12". "DirectX 12 is required for DLSS Frame Generation". The DLSS-G guide covers D3D12 and Vulkan only, and Dynamic MFG and DLSS-G VSync are D3D12 only. DLSS-SR works on D3D11. | VERIFIED [N13][N14][N15] |
| 3c | Required inputs | SR: render-res colour, depth, motion vectors, exposure (optional, else auto-exposure), sub-pixel jitter, mip bias, `reset` flag. FG: depth, MVs, HUD-less colour and UI (alpha or colour+alpha), camera matrices without jitter, `mvecScale`, frame index, Reflex via Streamline (mandatory). Plus Win10 2004+ and HW GPU scheduling. | VERIFIED [N13][N14][N15][N16] |
| 3d | Free fan mod obligations | Ship only production signed DLLs. Redistribute DLSS only as object code inside an app with "material additional functionality", never stand-alone. Credit the SDK and show NVIDIA marks per the RTX Supplement. Don't imply endorsement. Notify NVIDIA before *commercial* release. An NVIDIA app ID is "optional" for Streamline but recommended for DLSS-SR. Licence must not become subject to an open-source licence. | VERIFIED (licence text) / UNKNOWN (how "commercial" applies to a free mod) [N11][N12][N13][N16] |
| 4 | UE1 precedent | No DLSS/FSR/FG added to UT99, Unreal or Deus Ex through native UE1 render data was found. Closest precedent is the Deus Ex Echelon Renderer: a fixed-function UE1 render device feeding NVIDIA RTX Remix (D3D9 -> Remix/DXVK), which gets DLSS/RR because Remix rebuilds the scene. OptiScaler needs a game that already ships DLSS2+/FSR2+/XeSS, and its FG is DX12-only. Lossless Scaling and Smooth Motion need no engine data (interpolation from the image only). | LIKELY [S8][S9][S10][S11][N17] |
| 5 | Driver-side spatial and downsampling | NIS: driver spatial upscale+sharpen on all GeForce GPUs, applied when the game runs fullscreen at a lower resolution, or by lowering desktop resolution for windowed games. The NIS SDK is MIT, for DX11/DX12/Vulkan. DSR/DLDSR render above native and downsample; DLDSR (1.78x/2.25x) needs RTX Tensor Cores. In windowed mode both need the desktop set to the scaled resolution. | VERIFIED (NIS, DLDSR basics) / LIKELY (windowed behaviour) [N18][N19][N20][S12] |

**Bottom line for the mod (analysis, not a source claim):**

1. Smooth Motion is the only NVIDIA frame-generation path that needs nothing from the engine. It is officially DX11/DX12/Vulkan on RTX 40/50, and dgVoodoo's D3D11 output is the natural target. Its compatibility with dgVoodoo and with WoT.exe is untested. It must be verified on hardware (RTX 40/50 only). Expect HUD and text ghosting, and keep a sensible base fps.
2. DLSS-SR is reachable on D3D11 through Streamline, but only from a custom renderer (our own render device), not through dgVoodoo. That renderer must produce depth, motion vectors, jitter and a reset flag. UE1/D3D7 provides none of these natively.
3. DLSS Frame Generation via Streamline is D3D12-only and additionally needs HUD-less colour, a UI buffer and Reflex. It is not realistic for the D3D7 -> dgVoodoo path.

---

## 1. NVIDIA Smooth Motion

### 1.1 What it is
- NVIDIA describes it as "a driver-based AI model that delivers smoother gameplay by inferring an additional frame between two rendered frames, for titles without DLSS Frame Generation support." **VERIFIED** [N1]
- The NVIDIA driver guide's gaming chapter calls it a "Frame generation feature for titles that do not natively support DLSS Frame Generation." It also says "the Frame Generation is transparent to the game engine and gets applied automatically." **VERIFIED** [N3]
- On Linux it is a Vulkan implicit layer (`VK_LAYER_NV_present`) that "takes over the application's presentation to insert extra frames" and presents from an async compute queue. **VERIFIED** [N21]
- Press describe it as motion estimation from the output images, with no access to game motion vectors (Igor's Lab, Club386, forum). NVIDIA does not document the internal algorithm. **LIKELY** [S4][S5]

### 1.2 GPU generations and driver versions
| Generation | Status | Label | Source |
|---|---|---|---|
| RTX 50 | Supported since launch. NVIDIA app 11.0.2 highlights: "NVIDIA Smooth Motion is available for DirectX 11, and DirectX 12 titles on GeForce RTX 50 Series GPUs." | VERIFIED | [N2] |
| RTX 50 launch driver | 572.16 (RTX 5090/5080 launch, ~Jan 30 2025). WePC noted it was absent from the driver release notes. | LIKELY | [S1][S13] |
| RTX 40 | NVIDIA article dated Aug 18 2025 says the app update introduces "support for all GeForce RTX 40 Series GPUs" when "the new NVIDIA app and Game Ready Driver updates are both installed". Availability was reported from Aug 19 2025. An earlier unofficial preview ran in driver 590.26 through Profile Inspector. | VERIFIED (support, date) | [N1][S4][S5] |
| RTX 40 driver number | 581.08 WHQL is cited by Guru3D and iTechGuides as the driver that enabled RTX 40 support. | LIKELY | [S2][S14] |
| RTX 20/30 | Not supported officially; the Sep 2026 coverage still says "RTX 40 and newer". Community hacks (NVSmooth30, dlssg_for_sm86) work unofficially and are risky with anti-cheat. | VERIFIED (absence on NVIDIA pages) / LIKELY (hacks) | [N1][N21][S15][S16] |
| Linux | Added in 575.51.02 beta for RTX 50. READMEs for 580.126.18 and 595.x say "GeForce RTX 40 Series and newer". | VERIFIED (README) / LIKELY (575 version) | [N21][S17] |

### 1.3 APIs
- **DX11, DX12:** supported from launch. **VERIFIED** [N2]
- **Vulkan:** first spotted in the NVIDIA App description around May 2025, alongside Game Ready 576.40 per PurePC and Tom's Hardware. Officially confirmed in NVIDIA's Aug 2025 article: "a compatible DirectX 11, DirectX 12 or Vulkan game". **VERIFIED** [N1]; date and driver are **LIKELY** [S6][S7]
- **OpenGL:** no official or secondary source mentions it. **UNKNOWN**.
- **DX9 or older native APIs:** not listed. They would only work through a wrapper that presents via DX11, DX12 or Vulkan (dgVoodoo, DXVK). **LIKELY** (inference from the API list)

### 1.4 How to enable
- NVIDIA App: select the game in Graphics > Program settings, scroll to "Driver Settings", and "switch Smooth Motion on". **VERIFIED** [N1][N2]
- Per program only. Neither NVIDIA page documents a global toggle. DSOGaming could not force it through Global Settings for FF7 Rebirth, and it needed an NVIDIA game profile. A manually created profile can work. **VERIFIED** (per-program) / **LIKELY** (profile dependency) [S3]
- NVIDIA Profile Inspector: the route used for the unofficial RTX 40 preview (590.26), per Igor's Lab and Multiplayer.it. **LIKELY** [S4]
- Linux/Proton: `NVPRESENT_ENABLE_SMOOTH_MOTION=1`. NVIDIA's example wrapper also sets `DXVK_NVAPI_VKREFLEX=1`. **VERIFIED** [N3][N21]

### 1.5 Presentation mode, VSync, G-SYNC, frame caps
- Fullscreen or flip-model requirement: none documented by NVIDIA. NVIDIA says "Smooth Motion has no requirement, it can be enabled for any title without native DLSS support." **UNKNOWN** for exclusive vs borderless. One troubleshooting blog reports better pacing in exclusive fullscreen (anecdotal).
- VRR/G-SYNC: DSOGaming says it "works with VRR". **LIKELY** [S3]
- Frame limiters: NVIDIA developer-forum staff (wcampbell, Linux thread) say an external limiter running *after* Smooth Motion "will delay pacing of generated frames, adding significant latency". Their advice is to "limit the app's framerate to ~half the monitor's display rate". They also note "The Nvidia driver does not currently expose an FPS limiter" (Linux context). **LIKELY** [N9]
- Reflex: NVIDIA's Linux wrapper example enables Reflex alongside Smooth Motion. No Windows statement was found. **UNKNOWN** (Windows) [N3]

### 1.6 Known limitations
- Must not be combined with native DLSS FG: "competing technologies and should not be used together", because doing so "results in lower performance and visual artifacts." **VERIFIED** [N3]
- Latency: about +10 ms in Black Myth: Wukong compared with no FG. It felt laggier than DLSS 3 FG in several titles. **LIKELY** [S3]
- Artifacts: crosshair ghosting (RE4), minor artifacts in fast camera motion (Spider-Man 2). Generated frames look blurrier and less detailed (PCGH snippet). Every on-screen element is interpolated, including UI and text. **LIKELY** [S3][S5][S18]
- Base fps: press attributes "works best in the 60-120 fps range" to NVIDIA, but no NVIDIA page saying this was found. Higher base fps hides artifacts. **LIKELY/UNKNOWN** [S19]
- Overlays: crashes with MSI Afterburner/RTSS (DSOGaming). On Linux, the async-compute present queue can conflict with overlays; the workaround is `NVPRESENT_QUEUE_FAMILY=1`. **LIKELY** (Windows) / **VERIFIED** (Linux) [S3][N21]

### 1.7 Wrapped and old games (dgVoodoo, DXVK, DX9 via wrappers)
- Tom's Hardware says Vulkan support "will allow Smooth Motion to work with emulators, bringing frame generation to older games that are emulated through Proton or DXVK". Emulators (Cemu, RPCS3) are reported working. **LIKELY** [S6][S7]
- dgVoodoo2: **no source found** that tests Smooth Motion on dgVoodoo output. A VOGONS user thought dgVoodoo users rarely need FG, but did not test it. **UNKNOWN** [S20]
- Technical reasoning (analysis): dgVoodoo2 creates a genuine D3D11 (or D3D12) device and DXGI swap chain inside the game process. The driver should therefore see a DX11/DX12 title, which is in scope.
- Open risks for WoT:
  1. WoT.exe has no NVIDIA profile, so it may need to be added manually in the NVIDIA App.
  2. dgVoodoo's own frame-rate limiter or VSync settings could interact with pacing.
  3. HUD and text ghosting.
  4. A requirement for RTX 40/50.

### 1.8 Effect on simulation timing
- NVIDIA: "the Frame Generation is transparent to the game engine and gets applied automatically". The feature infers a frame "between two rendered frames". Generated frames are inserted at presentation, and the engine does not run a tick for them. **VERIFIED** (Linux driver doc) [N3][N1]
- Implications (analysis):
  - UE1 game speed, physics and DeltaTime see only the real rendered frames.
  - Smooth Motion holds back a frame for interpolation, so input-to-photon latency rises.
  - If the engine fps is capped to about half the refresh rate, as NVIDIA staff advise, the UE1 simulation also runs at that capped rate. This matters for UE1 high-fps physics quirks, but in the "safer" direction.

---

## 2. DLSS family per GPU generation

NVIDIA "DLSS Supported Hardware" table on the DLSS technology page [N4], plus [N5][N6][N7]:

| Feature | RTX 20 | RTX 30 | RTX 40 | RTX 50 | Label |
|---|---|---|---|---|---|
| Super Resolution / DLAA | Yes | Yes | Yes | Yes | VERIFIED [N4] |
| Ray Reconstruction | Yes | Yes | Yes | Yes | VERIFIED [N4] |
| Frame Generation (2x) | No | No | Yes | Yes | VERIFIED [N4] |
| Multi Frame Generation 3x/4x (DLSS 4, Jan 2025) | No | No | No | Yes | VERIFIED [N4][N8] |
| MFG 6X mode (DLSS 4.5; "up to five additional frames per rendered frame") | No | No | No | Yes | VERIFIED [N5][N6][N7] |
| Dynamic MFG (DLSS 4.5; picks the multiplier in real time; available Mar 31 2026) | No | No | No | Yes | VERIFIED [N4][N7] |
| DLSS 4 transformer SR/RR (model K) | Yes | Yes | Yes | Yes | VERIFIED [N6] |
| DLSS 4.5 second-generation transformer SR (models M/L) | Yes, but slower without FP8; NVIDIA suggests model K | same as RTX 20 | Yes | Yes | VERIFIED [N6] |
| "3D-Guided Neural Rendering" (new row in the 2026 table) | No | No | No | Yes | VERIFIED [N4] |
| Smooth Motion (driver, not DLSS-integrated) | No | No | Yes | Yes | VERIFIED [N1] |

- DLSS 4.5 was announced at CES on Jan 14 2026. Second-generation transformer SR shipped that day for "all GeForce RTX GPUs in over 400 games and apps", through the NVIDIA app override. **VERIFIED** [N5][N6]
- Model M is tuned for Performance mode and model L for 4K Ultra Performance. "GeForce RTX 20 and 30 Series GPUs lack native FP8 support, so Models M and L carry a heavier performance impact". **VERIFIED** [N6]
- Modes between 4x and 6x: the Streamline DLSS-G guide says the maximum multiplier is 6x (5 generated frames + 1 real). Any count up to `numFramesToGenerateMax` is selectable, so 5x is possible through the API. No separately marketed "5X" mode was found. **VERIFIED** (6x max) / **UNKNOWN** (5X marketing) [N14]
- RTX 40 owners get the newer FG model but not MFG (tbreak and Club386). **LIKELY** [S21]

---

## 3. NVIDIA Streamline SDK

### 3.1 Version and licence
- Current release is **2.14.1**, dated 08 Sep (2026, consistent with the DLSS 4.5 UE plugin's "SL 2.14.1 / NGX 310.9.1", last updated Sep 2026). It adds VSync and frame-limiter support to Dynamic MFG plus `VK_NV_low_latency2`. Earlier releases:
  - 2.12.0: Jun 23
  - 2.11.1: Apr 21, added Dynamic MFG
  - 2.10.3: Jan 28
  - 2.10.0: Jan 6

  **VERIFIED** [N8][N10]
- Streamline repository licence: MIT-text ("to use, copy, modify, merge, publish, distribute, sublicense, and/or sell", with the notice kept). `sl_nvperf.dll` is under the separate Nsight Perf SDK licence. **VERIFIED** [N11]
- "The DLSS-G plugin is provided as prebuilt DLLs only." DLSS feature DLLs and SL DLLs ship on the GitHub releases page, not in the repo. **VERIFIED** [N10]
- DLSS SDK (NVIDIA/DLSS repo) licence: **NVIDIA RTX SDKs License (v. Mar 14 2024)** plus the **NVIDIA RTX Supplement**. **VERIFIED** [N12]

### 3.2 API support per feature
| Feature | D3D11 | D3D12 | Vulkan | Label / source |
|---|---|---|---|---|
| Streamline core | Yes ("GPU supporting DirectX 11 and Vulkan 1.2 or higher"; engine requirement "DirectX 11/DirectX 12") | Yes | Yes | VERIFIED [N10][N13][N15] |
| DLSS Super Resolution | Yes (Streamline engine requirement lists DX11; the guide references d3d11 init) | Yes | Yes | VERIFIED (DX11 listed) / LIKELY (current builds) [N13][N16] |
| DLSS Frame Generation / MFG | **No**: "DirectX 12 is required for DLSS Frame Generation" | Yes | Yes (the DLSS-G guide covers Vulkan; native optical flow needs driver 527.64+) | VERIFIED [N13][N14] |
| Dynamic MFG, DLSS-G VSync | No | Yes (D3D12 only; Dynamic MFG needs driver 595.41+) | No | VERIFIED [N14] |
| Ray Reconstruction | Not documented for D3D11 | Yes | Yes | UNKNOWN (D3D11) |
| Reflex | Yes (Reflex supports DX11) | Yes | Yes (`VK_NV_low_latency2`) | LIKELY [N8][N22] |
| NIS (Streamline plugin / SDK) | Yes | Yes | Yes | VERIFIED [N19] |

- Community note: Skyrim Community Shaders (D3D11) used an *older* Streamline and DLSS-G DLL for DX11 FG; "Later versions of either plugins do not support DX11". This is a third-party claim and the page could not be read (403). **LIKELY** [S22]

### 3.3 Required inputs

#### DLSS-SR [N16][N13]
- **Buffers:** render-res colour, final-res output, depth and motion vectors.
- **Exposure:** optional; auto-exposure is used if it is not supplied, but NVIDIA strongly advises providing it.
- **Jitter:** sub-pixel jitter offsets in pixel space (`jitterOffset`). Matrices must be jitter-free.
- **Integration checklist:**
  - texture mip-bias set,
  - "Motion vectors for all scenes, materials, and objects are accurate",
  - static scenes resolve,
  - exposure each frame.

#### DLSS-G / MFG [N14]
- **Required tags:** depth, motion vectors and backbuffer (intercepted automatically).
- **Strongly recommended:** it is "**critical** to provide a Hudless (pre-UI) buffer and a UI buffer". UI can be UI Alpha (preferred) or UI Colour+Alpha, at backbuffer extent.
- **Optional:** bidirectional distortion field.
- **Invalid inputs:** set tags to null when inputs are invalid (menus, loading, cutscenes).
- **Constants:** row-major matrices without jitter, `mvecScale`, frame index matching the present, set once per frame.
- **Reflex:** "Any existing Reflex SDK integration that does not use Streamline cannot be used with DLSS-G." `PresentStart`/`PresentEnd` markers must carry the frame index. The get-started page says "Proper integration of FG is dependent on a proper integration of Reflex." **VERIFIED** [N13][N14]
- **System requirements:**
  - Win10 20H1 (build 19041) or newer.
  - "Display Hardware-accelerated GPU Scheduling (HWS) must be enabled".
  - Disable DLSS-G around resize and fullscreen transitions, and recreate the swap chain when toggling it.
  - VSync `SyncInterval` 0 or 1 only. Low-latency VSync relies on Independent Flip.
  - FP16/scRGB is not supported. **VERIFIED** [N14]

#### Common constants (`sl::Constants`) [N15]
- `cameraViewToClip`, `clipToCameraView`, `jitterOffset`, `mvecScale`, `cameraPos`, `depthInverted`, `cameraMotionIncluded`, `motionVectors3D`.
- `reset`: "Specifies if previous frame has no connection to the current one (i.e. motion vectors are invalid)". This is the camera-cut flag.
- DLSS-G also has auto scene-change detection using camera forward/right/up vectors. **VERIFIED**

#### PCL markers
- NVIDIA's PC Latency (PCL) guidance defines `SIMULATION_START`, `RENDERSUBMIT_*` and `PRESENT_*` markers keyed by frame ID. No Streamline-specific PCL guide was read in this session. **LIKELY** [N22]

### 3.4 Developer requirements
- **App ID:**
  - `applicationId` is "Provided by NVDA, required if using NGX components (DLSS 2/3)" (DLSS guide).
  - The core Programming Guide says "Optional - Id provided by NVIDIA, if not specified then engine type and version are required".
  - The get-started page warns that omitting it may affect hardware support, fixes and OTA updates for DLSS-SR.
  - Treat it as "request one if possible". **VERIFIED** (conflicting wording across official docs) [N13][N15][N16]
- **Signing:**
  - "Only use production builds when releasing your software"; "use either the original NVIDIA-signed SL DLLs or implement your own signing system".
  - Unsigned development DLLs "should be used ONLY in development/debugging situations and never shipped".
  - The application should check the signature of `sl.interposer.dll`.
  - Never ship the NVIDIA-confidential watermark build.
  - "Full production non-watermarked DLSS library (nvngx_dlss.dll) is packaged in the release build." **VERIFIED** [N10][N13][N15]
- **OS:** Windows 10 RS3+ for Streamline core; Win10 20H1+ and HW GPU scheduling for DLSS-G. **VERIFIED** [N14][N15]

### 3.5 Licence obligations relevant to a free fan mod
All quotes are from the NVIDIA RTX SDKs License and RTX Supplement [N12]. This is a summary, not legal advice.
- **Redistribution:**
  - Only as object code "incorporated ... into a software application".
  - "An application must have material additional functionality, beyond the included portions of the SDK."
  - "you may not distribute or sublicense the SDK as a stand-alone product".

  A renderer DLL that actually renders the game would qualify; shipping `nvngx_dlss.dll` alone would not. **VERIFIED**
- **No modification of the SDK binaries** (only sample source may be modified), and no circumvention of technical limitations. **VERIFIED**
- **Attribution and branding:**
  - Applications incorporating the DLSS SDK must "attribute the use of the applicable SDK and include the NVIDIA Marks on splash screens", the about box and credits (Supplement 7.1(b)).
  - Must not imply sponsorship or endorsement by NVIDIA.
  - Combining NVIDIA Marks with other content needs prior written approval (7.3(b)). **VERIFIED**
- **Notification:** notify NVIDIA "prior to commercial release". The licence does not define how a free, non-commercial mod is treated. **UNKNOWN** whether a free mod must notify NVIDIA; asking NVIDIA is safest.
- **Open source:** "You may not use the SDK in any manner that would cause it to become subject to an open source software license." Any GPL-licensed mod code must keep the DLSS binaries separate, and downstream terms must be "at least as protective". **VERIFIED**
- **Platform:** licensed for use "only for their use in systems with NVIDIA GPUs". **VERIFIED**
- **Also applies:** the third-party game itself and its EULA. A WoT mod is already a derivative of a commercial game; this is outside NVIDIA's licence and not researched here.

---

## 4. Precedent: DLSS / FSR / FG in Unreal Engine 1 games

| Project / tool | What it does | Engine data needed | Worked? | Label |
|---|---|---|---|---|
| **Deus Ex Echelon Renderer** (onnoj, MIT, 2024) | A from-scratch fixed-function UE1 render device for Deus Ex, built for RTX Remix. Sends stable geometry and real map lights to Remix (D3D9 -> Remix runtime -> DXVK/Vulkan). | Remix reconstructs the scene from D3D9 FF calls, so it gets its own depth, MVs and camera. The renderer's job is to keep geometry stable and stop software vertex transforms. | Playable WIP builds with path tracing. DLSS RR is reported improving clarity. NVIDIA featured it in its Apr 2024 Remix/DLSS 3.5 article. Known issues: unstable object meshes, no skeletal animation. | LIKELY [S8][N17] |
| **RTX Remix** generally | D3D8/D3D9 fixed-function hook, path tracing, DLSS SR/RR, Reflex. The Open Beta added DLSS 3.5 RR and FG per Guru3D and DSOGaming. | Fixed-function D3D9 calls | Yes for many DX8/DX9 titles | VERIFIED (RR, Reflex) / LIKELY (FG) [N17][S9] |
| **UT99 DirectX11 Renderer** (darknovismc) and other community D3D9/D3D10/D3D11 renderers | Modern effects (AO, SSR, HDR, POM) | n/a | No upscaler or FG integration found | LIKELY (absence) [S10] |
| **OptiScaler** | Replaces an *existing* DLSS2+/FSR2+/XeSS integration with another backend. DX11/DX12/Vulkan upscaling; OptiFG frame generation "only supported in DX12". | Needs the game's existing upscaler inputs (depth, MVs, jitter) | Not applicable to UE1, which has no upscaler hooks | VERIFIED (README) [S11] |
| **DLSS Enabler / DLSSG-to-FSR3** | Only "games with native DLSS-FG" | Native DLSS-FG | Not applicable | VERIFIED (OptiScaler README) [S11] |
| **Lossless Scaling (LSFG)** | Captures the window (DXGI/WGC) and interpolates. Spatial scalers plus FG. Works with any game that runs windowed or borderless; "Exclusive Fullscreen is NOT supported". | None (image-based) | Works generically. No UE1-specific test found. | LIKELY [S12][S20] |
| **Smooth Motion / AMD AFMF** | Driver image-based FG | None | See section 1.7: untested on dgVoodoo | UNKNOWN |

- No source was found of DLSS-SR, FSR2/3 or DLSS-FG wired into a native UE1 renderer (UT99 469, Unreal 227, Deus Ex, Rune, WoT) using engine-provided motion vectors. **UNKNOWN / not found**
- Analysis: a WoT render device would have to supply the following itself.
  1. Depth: available from the z-buffer in a custom D3D11 renderer.
  2. Camera motion vectors: reconstructable from depth plus the previous and current view-projection matrices.
  3. Object motion vectors: movers and vertex-animated meshes need previous-frame transforms or vertex positions.
  4. Sub-pixel jitter.
  5. A camera-cut `reset` flag.
  6. For FG only: a HUD-less buffer and a UI buffer, which UE1's Canvas/HUD pass makes separable, plus D3D12 and Reflex.

---

## 5. Driver-side spatial and downsampling scalers

### NVIDIA Image Scaling (NIS)
- "a driver-based spatial upscaler and sharpener for GeForce GPUs". It "supports all GeForce GPUs and games". It is non-temporal, so it needs no MVs or depth. **VERIFIED** [N18]
- Enabled in NVIDIA Control Panel > Manage 3D Settings > Image Scaling, with sharpness set globally or per program. An overlay indicator shows green (scaling+sharpening) or blue (sharpening only). It offers five render-scale options from 85% down to 50%. **VERIFIED** [N18]
- Windowed apps: NVIDIA says to select Fullscreen in-game at a lower resolution. "For games that don't offer Full Screen mode, you can lower the render resolution of your desktop." So in a windowed DX11 app NIS only scales if the desktop resolution is lowered; otherwise it may only sharpen. **VERIFIED** (instructions) / **LIKELY** (windowed behaviour) [N18][S23]
- The NIS SDK is MIT-licensed (2022) and integrable into DX11, DX12 and Vulkan apps, applied after tone mapping. It is a viable option for a custom renderer with no licence friction. **VERIFIED** [N19]
- A wiki quoting an NVIDIA support article lists the driver NIS for DX9/10/11/12, Vulkan and OpenGL. The NVIDIA original was not read. **LIKELY** [S23]

### DSR / DLDSR
- DSR renders at a resolution above native and downsamples. DLDSR (Jan 14 2022 driver) is the AI version: "image quality of DLDSR 2.25X comparable to that of DSR 4X", with factors 1.78x and 2.25x, enabled under NVIDIA Control Panel > DSR Factors. It needs Tensor Cores (RTX GPUs). **VERIFIED** [N20]
- Windowed DX11: the extra resolutions are exposed as display modes. A windowed or borderless game benefits only if the desktop is switched to the DSR resolution or the game runs fullscreen at it. **LIKELY** (general behaviour; no official windowed statement read)
- For WoT via dgVoodoo, dgVoodoo's own forced resolution and MSAA/resampling can substitute for DSR. This is outside NVIDIA scope and not researched here.

---

## Sources

### Official NVIDIA (primary)
- [N1] NVIDIA, "NVIDIA app: global DLSS overrides, RTX 40 Series Smooth Motion" (Aug 18 2025): https://www.nvidia.com/en-us/geforce/news/nvidia-app-global-dlss-overrides-rtx-40-series-smooth-motion/
- [N2] NVIDIA app 11.0.2 release highlights: https://www.nvidia.com/en-us/geforce/release-notes/NVAPP/11_0_2/Web/nvapp-v11_0_2-web-release-highlights
- [N3] NVIDIA Driver Installation Guide, "DLSS / Smooth Motion / Reflex": https://docs.nvidia.com/datacenter/tesla/driver-installation-guide/gaming.html
- [N4] NVIDIA DLSS technology page (support table): https://www.nvidia.com/en-us/geforce/technologies/dlss/
- [N5] NVIDIA Developer blog, "NVIDIA DLSS 4.5 Delivers Super Resolution Upgrades and New Dynamic Multi Frame Generation" (Jan 14 2026): https://developer.nvidia.com/blog/nvidia-dlss-4-5-delivers-super-resolution-upgrades-and-new-dynamic-multi-frame-generation/
- [N6] NVIDIA, "DLSS 4.5 Super Resolution Available Now" (Jan 14 2026): https://www.nvidia.com/en-us/geforce/news/dlss-4-5-super-resolution-available-now/
- [N7] NVIDIA, "DLSS 4.5 ... Dynamic Multi Frame Gen Available March 31" (GDC 2026): https://www.nvidia.com/en-us/geforce/news/dlss-4-5-rtx-path-tracing-game-announcements-gdc-2026/ ; also https://blogs.nvidia.com/blog/dlss-path-tracing-g-sync-pulsar-ces-2026/
- [N8] NVIDIA DLSS developer page / get-started (SL 2.14.1 / NGX 310.9.1; MFG on RTX 50): https://developer.nvidia.com/rtx/dlss and https://developer.nvidia.com/rtx/dlss/get-started
- [N9] NVIDIA Developer Forums, "Smooth motion with 40 series has really bad input lag": https://forums.developer.nvidia.com/t/smooth-motion-with-40-series-has-really-bad-input-lag/343915
- [N10] NVIDIAGameWorks/Streamline README and releases: https://github.com/NVIDIAGameWorks/Streamline ; https://github.com/NVIDIAGameWorks/Streamline/releases
- [N11] Streamline license.txt: https://raw.githubusercontent.com/NVIDIAGameWorks/Streamline/main/license.txt
- [N12] NVIDIA/DLSS LICENSE.txt (NVIDIA RTX SDKs License + RTX Supplement): https://raw.githubusercontent.com/NVIDIA/DLSS/main/LICENSE.txt ; repo https://github.com/NVIDIA/DLSS
- [N13] NVIDIA Streamline get-started (integration checklist, DX12 required for FG): https://developer.nvidia.com/rtx/streamline/get-started
- [N14] Streamline DLSS-G Programming Guide: https://github.com/NVIDIAGameWorks/Streamline/blob/main/docs/ProgrammingGuideDLSS_G.md
- [N15] Streamline Programming Guide (core): https://github.com/NVIDIAGameWorks/Streamline/blob/main/docs/ProgrammingGuide.md
- [N16] Streamline DLSS (SR) Programming Guide: https://github.com/NVIDIAGameWorks/Streamline/blob/main/docs/ProgrammingGuideDLSS.md
- [N17] NVIDIA, "RTX Remix: DLSS 3.5 With Ray Reconstruction" (Apr 30 2024): https://www.nvidia.com/en-my/geforce/news/rtx-remix-dlss-3-5-ray-reconstruction
- [N18] NVIDIA, "NVIDIA Image Scaler ... November 2021 updates": https://www.nvidia.com/en-gb/geforce/news/nvidia-image-scaler-dlss-rtx-november-2021-updates/
- [N19] NVIDIAGameWorks/NVIDIAImageScaling (MIT, v1.0.3): https://github.com/NVIDIAGameWorks/NVIDIAImageScaling
- [N20] NVIDIA, God of War Game Ready Driver / DLDSR (Jan 14 2022): https://www.nvidia.com/en-us/geforce/news/god-of-war-game-ready-driver/
- [N21] NVIDIA Linux driver README, Chapter 39 "NVIDIA Smooth Motion": https://download.nvidia.com/XFree86/Linux-x86_64/595.84/README/nvpresent.html ; https://download.nvidia.com/XFree86/Linux-x86_64/580.126.18/README/nvpresent.html
- [N22] NVIDIA Reflex developer page and PCL blog: https://developer.nvidia.com/reflex ; https://developer.nvidia.com/blog/understanding-and-measuring-pc-latency

### Secondary (press, community; labelled as such)
- [S1] WePC, Smooth Motion for RTX 50: https://www.wepc.com/news/nvidia-introduces-smooth-motion-a-driver-based-frame-gen-ai-for-rtx-50-gpus ; PCGH 572.16: https://www.pcgameshardware.de/Nvidia-Geforce-Grafikkarte-255598/News/Treiber-572-16-fuer-RTX-5000-mit-grosser-Ueberraschung-1464895/
- [S2] Guru3D forum, GeForce 581.08 WHQL: https://forums.guru3d.com/goto/post?id=6355688
- [S3] DSOGaming Smooth Motion review: https://www.dsogaming.com/?p=185805 ; RTX 40: https://www.dsogaming.com/news/smooth-motion-is-finally-available-to-nvidia-rtx-40-series-gpus
- [S4] Igor's Lab: https://www.igorslab.de/en/smooth-motion-von-nvidia-motion-sickness-oder-echter-fps-booster/
- [S5] Club386, RTX 40 driver-level FG: https://www.club386.com/?p=111653
- [S6] Tom's Hardware (via Yahoo), Vulkan support: https://tech.yahoo.com/gaming/articles/nvidia-adds-vulkan-compatibility-smooth-162311448.html
- [S7] Khronos news repost: https://www.khronos.org/news/permalink/nvidia-adds-vulkan-support-to-smooth-motion-frame-generation-a-boost-for-many-games-and-emulators ; PurePC tag: https://www.purepc.pl/tagi/smooth-motion
- [S8] onnoj/DeusExEchelonRenderer (GitHub): https://github.com/onnoj/DeusExEchelonRenderer ; DSOGaming v0.2.3: https://www.dsogaming.com/mods/deus-ex-rtx-remix-mod-v0-2-3-released-improving-the-quality-of-the-path-tracing-lighting/ ; TweakTown: https://www.tweaktown.com/news/97299/deus-ex-the-iconic-pc-game-just-got-an-impressive-rtx-remix-ray-tracing-mod/
- [S9] Guru3D, RTX Remix DLSS 3.5: https://www.guru3d.com/story/nvidia-rtx-remix-gets-dlss-35-with-ray-reconstruction/ ; DSOGaming: https://www.dsogaming.com/news/nvidia-rtx-remix-now-supports-dlss-3-5-with-ray-reconstruction/
- [S10] GamePressure, UT99 DirectX11 Renderer: https://www.gamepressure.com/download/unreal-tournament-1999-directx11-renderer-v161-mod/zc12add
- [S11] OptiScaler README: https://cdn.jsdelivr.net/gh/optiscaler/optiscaler@master/README.md ; releases https://github.com/cdozdil/OptiScaler/releases
- [S12] Corsair, Lossless Scaling explainer: https://www.corsair.com/br/en/explorer/gamer/gaming-pcs/lossless-scaling-everything-you-need-to-know/
- [S13] OC3D, Smooth Motion vs AFMF: https://overclock3d.net/news/gpu-displays/smooth-motion-is-nvidias-answer-to-amd-fluid-motion-frames/
- [S14] iTechGuides (581.08 claim): https://www.itechguides.com/?p=416952
- [S15] ProfesionalReview, Smooth Motion RTX 30 mods (Sep 23 2026): https://www.profesionalreview.com/2026/09/23/smooth-motion-rtx-30-comunidad-modders/
- [S16] Club386 / TechRadar on RTX 30 hacks: https://www.club386.com/?p=157601 ; https://techradar.com/computing/gpu/modders-do-what-nvidia-refuses-and-bring-new-features-to-older-gpus-and-its-time-team-green-admits-were-being-priced-out-of-new-graphics-cards
- [S17] UbuntuHandbook, 575.51.02 Smooth Motion: https://ubuntuhandbook.org/index.php/2025/04/nvidia-575-51-02-smooth-motion/
- [S18] PC Games Hardware Smooth Motion test (403, search snippet only): https://www.pcgameshardware.de/Deep-Learning-Super-Sampling-Software-277618/Specials/Nvidia-Smooth-Motion-Frame-Generation-Test-1464936/2/
- [S19] Mezha, "RTX 4000 gets Smooth Motion" (403, snippet only; "60-120 fps" claim): https://mezha.ua/en/news/rtx-4000-gets-smooth-motion-304145/
- [S20] VOGONS dgVoodoo threads: https://www.vogons.org/viewtopic.php?p=1151889 ; https://www.vogons.org/viewtopic.php?p=1144376
- [S21] tbreak DLSS 4.5: https://tbreak.com/nvidia-dlss-4-5-uae-launch-details/ ; Club386 DLSS 4.5 FG: https://www.club386.com/nvidia-dlss-4-5-frame-generation-dynamic-6x/
- [S22] Nexus Mods, Skyrim SE mod 140199 (403, snippet only): https://nexusmods.com/skyrimspecialedition/mods/140199
- [S23] SWGR wiki quoting NVIDIA NIS support article: https://swgr.org/wiki/nvidia_image_scaling/ ; Steam discussion on NIS fullscreen-only: https://steamcommunity.com/discussions/forum/11/3361397532267270137

### Not read (HTTP 403; no bypass attempted)
PCGamingWiki (Glossary: Frame generation), the Guru3D story page on Smooth Motion, PC Games Hardware, Nexus Mods and mezha.ua.
