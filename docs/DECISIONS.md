# Decisions (ADR log)

## ADR-001 — Read-only audit with our own stdlib parser (2026-10-13)

**Context.** Milestone 0 must not modify or run anything in `<game-dir>`, and
dependencies with unclear licences are to be avoided.
**Decision.** Write `tools/wotaudit` (Python stdlib only) to parse UE1 package headers,
tables, tagged properties and TextBuffers; all files opened `rb`; every output path goes
through `ensure_safe_output`, which refuses the install directory.
**Consequences.** Zero dependencies, fast (all scans ≈5 s), fully unit-tested on synthetic
packages. Object bodies beyond properties/TextBuffers (meshes, bytecode, class defaults)
are not parsed; UELib/umodel are the fallback when needed.

## ADR-002 — Embedded script source stays local; only identifiers leave the machine (2026-10-13)

**Context.** Every WoT script package embeds its UnrealScript source. The owner's rules
forbid publishing recovered source and sending proprietary content to external AI services
without permission; a coding agent's model context is such a service.
**Decision.** `scan-scripts` reduces script text locally to identifiers (class header,
function names/modifiers, states, variable names/types, replication lists with
conditions). Agents analyse that JSON, never the text. `dump-scripts` exists for the
owner's private local use and refuses to write inside the repo or the install. Docs contain
identifiers and our own descriptions only.
**Consequences.** Analysis depth is limited to structure (no control flow, no default
values). If deeper analysis is needed, the owner must explicitly permit specific excerpts.

## ADR-003 — Tool choices for later milestones (2026-10-13)

**Decision.** Keep `wotaudit` for inventory/structure; use umodel (MIT) for private texture
export in the working copy; use UELib (MIT) / UE Explorer (GPL-3.0, used as a tool only,
never vendored) only for bytecode or mesh parsing. Third-party renderers (darknovismc DX11)
are evaluated only in the working copy, after a malware scan, and never committed.

## ADR-004 — Co-op survival built on Arena_05 via a new package (2026-10-13, proposed)

**Context.** Shadar Logoth appears in SP missions 02–04 (single `PlayerStart`, scripted)
and in MP arena `Arena_05` "Aridhol Awakens" (13 starts, Mashadar actors, AI nav graph).
**Decision (proposed, pending Milestone 0.5).** Base the co-op survival mode on `Arena_05`
with a new game type in a new package; spawn waves at runtime; no map modification.
**Consequences.** Nothing proprietary needs redistributing; day/night is limited to
runtime-changeable properties (fog, ambient, sky, dynamic lights) because lightmaps are
baked.

## ADR-005 — Commit guard (2026-10-13)

**Decision.** Versioned `.githooks/pre-commit` runs `wotaudit.repoguard` (Unreal package
magic, PE magic, forbidden extensions, files > 2 MB). Enabled per clone with
`git config core.hooksPath .githooks`. A unit test asserts the tracked tree is clean.

## ADR-006 — Working copy harness and invisible desktop (2026-10-13)

**Context.** The owner approved an isolated copy for Milestone 0.5 and asked that tests not
occupy their monitor.
**Decision.** All builds and runs go through `python -m wotlab` against
`<cache>\workcopy` (refuses unmarked paths and the original install).
Game and server processes start on a separate Windows desktop (`CreateDesktop`); the
software renderer draws into memory, so logs and `shot` screenshots still work. Hardware
renderers need `--visible`, announced to the owner first.
**Consequences.** Fully automated, unattended experiments; hardware-renderer checks remain
a scheduled, visible step.

## ADR-007 — Graphics track depends on a new renderer (2026-10-13)

**Context.** Mip-probe tests show D3DDrv (the GOG build's hardware path) never samples above
256×256 and OpenGlDrv crashes; the engine/software renderer handles 2048×2048; textures are
always 8-bit paletted.
**Decision.** No HD texture production until a hardware renderer that lifts the cap is
verified (first candidate: darknovismc DX11, after vetting). Texture work meanwhile is limited
to pipeline tooling and in-place swaps for testing.

## ADR-008 — Gameplay work stays in UnrealScript packages (2026-10-13)

**Context.** B0/C/D/E proved new game types, waves, weaves and replication from script.
**Decision.** Milestone 1 (co-op survival) is pure UnrealScript in new packages under `mod/`,
loaded via `?Game=`/`ServerPackages`; original packages are never modified.

## ADR-009 — Recommended renderer setup: dgVoodoo2 → D3D11 with a frame limiter (2026-10-13)

**Context.** Experiment F measured the original D3D (GOG wrapper), dgVoodoo2 D3D11/D3D12 and
SoftDrv; the darknovismc DX11 renderer could not be obtained automatically. Above 200 real fps the
engine advances a fixed 5 ms per frame, so the game runs too fast.
**Decision.** Development and testing use dgVoodoo2 v2.87.5 (official, hash-verified) → D3D11 with
an emulated windowed-capable card (GeForce Ti 4800), `FPSLimit` ≤ 200, 16× AF, MSAA; profiles in
`experiments/F-renderers/profiles/`. The 256 px texture cap (inside `D3DDrv`) stays until a new
render device is adopted (ADR-007).
**Consequences.** Correct game speed, 1080p–4K, AF/MSAA, MP-compatible, headless automation. No
HD textures or modern effects from this path.

## ADR-010 — Third-party binaries: acquisition and vetting rules (2026-10-13)

**Decision.** Only official sources (author's GitHub/site, recognised distributors); never
bypass CAPTCHA, login or bot protection — such cases are recorded as BLOCKED and handed to the
owner for a manual download. Before any execution: SHA-256 (compared with a published digest when
available), Defender scan, Authenticode check, `wotaudit.pe` import/risk inspection; binaries live
only under `<cache>\downloads\` and the working copy, never in Git.

## ADR-011 — HD textures come from our own render device, not from patching D3DDrv (2026-10-13)

**Context.** The 256 px limit is a compile-time `MAX_TEX_SIZE` inside `D3DDrv.dll` (VERIFIED).
The original OpenGlDrv with our `wotgl32` shim reaches 1024 px but renders with a blue cast and
broken particle blending. Our minimal render device `WoTProbeDrv` loads in WoT, runs a full
session and receives 2048 px textures with the Unreal-226 `FTextureInfo` layout (VERIFIED).
**Decision.** No binary patching of game DLLs. The HD-texture/visual track is a new open-source
render device: fork of dpJudas' D3D11Drv (zlib) with a `WOT` configuration (Milestone 2). The
OpenGL shim stays a test tool only.
**Consequences.** Weeks of native work, but a maintainable, redistributable component; also the
only place for DLAA/DLSS-SR, better lighting and VFX.

## ADR-012 — RTX Remix and DLSS Frame Generation are optional later tracks (2026-10-13)

**Context.** WoT's D3DDrv submits pre-transformed (XYZRHW) vertices — Remix never ray-traces
them; dgVoodoo outputs D3D11/12 which Remix cannot hook. DLSS-FG needs D3D12 + Reflex + engine
data; the game already exceeds 120 fps.
**Decision.** No Remix wrapper chains are installed. Remix would need a dedicated D3D9 render
device (after ADR-011). DLSS-FG is not pursued; DLAA/DLSS-SR may be offered by our renderer.
Smooth Motion is left to an owner test (driver setting).

## ADR-013 — Channeling and circles as server-side Info actors with console commands (2026-10-13)

**Decision.** `ChannelerInfo`/`CoopCircle`/`CoopState` replicated `Info` actors own all state;
clients change it only through server functions reachable from `CoopHUD` exec commands. Lore
rules (both sources weave all five Powers; affinities are tendencies; women form links; men do
not outnumber women; consent; leader directs) are separated from gameplay numbers
(`docs/architecture/channeling-and-circles.md`). Automated tests drive players through the same
console commands.

## ADR-014 — Texture conversion: pre-quantize offline, import 8-bit (2026-10-13)

**Context.** UCC's own quantizer shifts colours (ΔE 4.95, chroma histogram distance 1.26) while an
offline median-cut palette keeps ΔE 0.81 and is preserved exactly by an 8-bit BMP import.
**Decision.** Every replacement texture is palettized offline (`wotlab.retex`), style-gated
against the original, and imported as an 8-bit BMP into a mod package.

## ADR-015 — WoTD3D11Drv: 226 headers patched at build time, WoT-specific fields through reflection (2026-10-14)

**Context.** WoT's engine is Unreal 226 + Legend extensions (ADR-011). A fork of dpJudas' D3D11Drv
needs C++ headers and import libraries that match WoT, but Epic's headers must not be relicensed or
committed, and several WoT classes differ from 226 beyond the measured vtable shift.
**Decision.** Vendor the zlib D3D11Drv sources (altered files marked, all changes under `WOT`);
copy the Unreal 226 Gold headers from the pinned clone and patch them in the build folder
(7 `UObject` virtuals, `URenderDevice` size); generate import libraries from export names. Fields
whose layout differs or is unknown (device config bools, `UClient::Brightness`, actor FOV) are
reached through the engine's own reflection or derived data (`FSceneNode::Proj`), and the 226
capability fields are never written (doing so made WinDrv re-create the device endlessly).
Global `new/delete` belong to the engine allocator: no static objects that free memory at unload.
**Consequences.** Builds reproducibly from a pinned third-party commit; layout mistakes show up as
logged reflection mismatches instead of silent corruption.

## ADR-016 — Visual parity target is the original D3DDrv; lightmaps 1× by default (2026-10-14)

**Context.** Players know WoT through its D3D renderer. Measured on fixed cameras, D3D11Drv's
2× lightmap modulation was twice as bright (mean abs. error 14.3 vs D3DDrv); `OneXBlending`
gives 2.9–3.8, closer than SoftDrv (5.2–5.9).
**Decision.** `LightMode=OneXBlending` is the WoT default; parity is judged by same-camera
screenshots against D3DDrv (dgVoodoo) with a pixel metric plus human review; improvements only
after parity (A3).

## ADR-017 — HD art reaches the GPU through the renderer's `HDTextures` folder (2026-10-14)

**Context.** Packages are always 8-bit paletted (ADR-014); the new renderer can display any size.
**Decision.** WoTD3D11Drv replaces a texture's P8 data with `<game>\HDTextures\<Package>.<Group>.<Name>.png`
(RGBA8, gamma-correct mips, UVs unchanged) when present. Game packages stay untouched; removing
the folder restores the original look. Packaged P8 imports remain for renderers without overrides.
**Consequences.** True-colour HD/AI-assisted art is possible; it only shows on WoTD3D11Drv.

## ADR-018 — Co-op respawn is handled by the game type (2026-10-14)

**Context.** In WoT multiplayer the player's `Dying` state never respawns on fire (measured), so
the M1A "no respawn during a wave" rule held only by accident and players who fell before the
first wave stayed down.
**Decision.** `CoopGame` respawns fallen players itself (automatic 3 s after a fall outside waves,
`respawn` command), refuses it during a wave and revives everyone at the respite.

## ADR-019 — Night atmosphere by view darkening only (prototype) (2026-10-14)

**Context.** Arena_05 lighting is baked. The engine's view flash (`ConstantGlowScale/Fog`) is
renderer-independent, but WoT drops each fog component below ~0.03–0.04 on its own; tinted grades
broke into odd colours or lifted the blacks (rejected on review).
**Decision.** Keep only the scalar darkening driven by the replicated night depth. A coloured
dawn/fog needs per-channel grading — later, either in WoTD3D11Drv or via zone ambient + light-cache
flush — and human review.

## ADR-020 — AI material tooling stays isolated from AssetPipeline; Remix needs a D3D9 device (2026-10-14)

**Context.** `ComfyUI-RTX-Remix` pins dependencies that conflict with the shared AssetPipeline
ComfyUI; other projects run GPU jobs on the same 16 GB card. Remix 1.6 adds no D3D7/D3D11 capture;
its API reaches 32-bit games only partially through the bridge.
**Decision.** No installs into AssetPipeline's ComfyUI; read-only use of it is allowed only with
our own dirs/port, custom nodes disabled, and only when no other project is using the GPU. Remix
nodes and PBRify go into a separate install under the WoT cache after owner approval of the
downloads. Any Remix runtime path is a future 32-bit D3D9 render device; WoTD3D11Drv is not a
Remix client.

## ADR-021 — Source-guided private texture trials and optional measurement hooks (2026-10-14)

**Context.** The M2 text-only AI material changed layout/colour; renderer support already
existed. M3 needs actual source preservation, equivalent cameras, observed mip selection
and honest load/GPU evidence, not another render-device implementation.

**Decision.** Read the original P8 material from the marked working copy and keep all
derived outputs private. Compare learned restoration (Real-ESRGAN), local ReferenceLatent
diffusion and periodic source-masked procedural grain. Correct only broad A drift for A2;
never erase new detail just to pass a metric. Reject the native-2048 B2 trial for drift.
Use the existing HDTextures delivery and original test scene code, never edit game packages.
No new Python installation: Pillow/numpy are existing optional dependencies; ComfyUI/torch
remain an external read-only runtime with own dirs and disabled custom nodes. Official
Real-ESRGAN weights (67 MB, BSD-3-Clause) stay in the isolated cache; exact source/hash and
licensing evidence are in the M3 report. Shared FLUX resource hashes match the registry.

Add localized process-only diagnostic hooks: exact-texture false-colour mips, source-surface
metadata, opt-in nonblocking D3D11 GPU timestamps. Log HD decode/mip CPU time separately from
CPU texture creation/submission; never call asynchronous submission GPU transfer latency.

**Consequences.** The three-method experiment and review package are reproducible; no
architecture/dependency upgrade or shared-repository edit. A2/B are review candidates, not
approved/production art; B2 is rejected. 1024 learned output expanded to 2048 and loader
stalls limit value today. Owner review precedes any batch pack or PBR work.

## ADR-022 — Structure-guided, region-aware material reconstruction; engine-only review (2026-10-15)

**Context.** M3's A2/B kept the palette but added little visible detail, used a global
denoise as the only preservation control, and (measured in M3.1) carried a 1-pixel wrap seam
from non-periodic upscaling. The agent must not view extracted textures directly.

**Decision.** Separate identity from detail with an explicit Stage A structure
(`wotlab.material_structure`: joint polarity, periodic basin watershed of stones, measured
mortar mask, persistent-edge border-strip detection, stone distance fields). Generation and
integration are region-aware (`wotlab.material_detail`, `experiments/M3.1-retexturing`):
DifferentialDiffusion per-pixel strength from the masks, AI detail only below a per-region
frequency limit and mostly as luminance, per-stone/joint/strip colour matching, four
half-period diffusion passes blended by a partition of unity, periodic filters everywhere.
`scipy.ndimage` and `scikit-image` (both BSD-3-Clause, already installed, no new download)
are allowed for these experiment tools only. All visual review happens through engine
captures (`WoTModM31` config-driven camera/panel steps); world-space facet logging and a
mip-filter verification hook are process-only diagnostics. The HD loader's mip filter uses
a threshold search instead of `powf` (verified in game: 1 differing byte of 5,592,404 in a 2048 chain, a float tie at a rounding boundary; mip generation 141-150 ms -> 64-68 ms).

**Consequences.** Candidates are reproducible and comparable on identical cameras; the
structure masks also drive optional height/normal/roughness/AO (unused by the renderer).
Quality is still bounded by an 8x super-resolution of a 256-texel source: coarse content is
the source by construction. Artistic approval remains the owner's decision.

## ADR-023 — Optional material descriptors and lightmap-preserving relief lighting (2026-10-15)

**Context.** M3.1 showed that texture detail alone disappears at gameplay distance under
Shadar Logoth's dark baked lighting. UE1 lightmaps carry intensity only; the render device
receives camera-space BSP polygons with their texture axes, and no light list.

**Decision.** WoTD3D11Drv reads an optional INI descriptor per texture
(`HDTextures\<texture>.material.ini`) next to the unchanged single-PNG override: albedo file,
tangent-space normal map (OpenGL/DirectX), relief parameters, optional planar world
projection. Only textures with a descriptor use the normal-mapped path (vertex flag 128); the
tangent frame is the dual basis of each facet's own texture axes, so skewed, scaled and
mirrored mappings need no handedness data. Lighting keeps the lightmap as the only intensity
and redistributes it with a ratio that is exactly 1 for an unperturbed normal; the direction
is estimated per vertex from the level's light actors, read by name through the engine's
reflection (copies refreshed every 0.5 s; no actor pointers kept). Normal maps get linear,
renormalised mips. Neutral-light, debug and fill-light modes are process-only environment
diagnostics. `NormalMapping` (INI, default on, inert without descriptors) restores the
original path.

**Consequences.** Original rendering is bit-identical without descriptors; one material costs
~0.02 ms CPU and no measurable GPU time per frame, +22 MB per 2048 map. The direction estimate
ignores shadowing; meshes are not normal-mapped; the experimental fill light does not reach
meshes. A wider rollout needs per-facet light lists (all-BSP worst case 1.1 ms CPU).

## ADR-024 — Scan-guided reconstruction from CC0 scanned materials (2026-10-15)

**Context.** Super-resolution/diffusion inside the 256-texel source (M3, M3.1) produced only
microscopic detail and needed generative freedom that invented structures.

**Decision.** Use real scanned stone (Poly Haven, CC0, provenance and hashes recorded in
`docs/research/SCAN_GUIDED_RETEXTURING.md`; files only in the cache, never in Git) as the detail
source: each original stone samples the scan through its own frame (offset, rotation),
mortar/strip through a periodic global frame; height from structure (bevels, chipping, recessed
mortar, strip profile) plus scan relief; normals blend the rotated scan normal map (RNM) with the
structural normals; original bands are reduced only inside stones; per-region colour matching.
Code `wotlab.material_scan` / `material_normals` (numpy, scipy, Pillow — already allowed,
ADR-022). Downloads ≤ 2 GB of CC0 material were authorized for M3.2 (91 MB used).

**Consequences.** Layout and colour identity are preserved by construction (ΔE ≤ 0.7 per region);
relief survives mips as shading. Detail character is that of the chosen scan (uniform granular
stone); areas where segmentation fails stay flat. Artistic approval remains the owner's decision.

## ADR-025 — Background texture loading and a baked DDS cache (2026-10-15)

**Context.** A 2048 HD override cost ~135 ms on the render thread (PNG decode ~70 ms, mips
~65 ms, create ~9 ms) and a normal map ~140 ms: visible stalls. The D3D11 device is created
single-threaded and the engine's allocator and log are not thread-safe.

**Decision.** One worker thread reads/decodes and builds mips into its own VirtualAlloc buffers
and never calls the engine or the device; the render thread creates the GPU textures at `Lock`
within a 4 ms budget and swaps them into the engine's texture cache (original texture or original
shading until then). An optional `<name>.dds` next to the PNG (BC7 colour / BC5 normals / BC4
roughness / RGBA8, full mips) made offline by `wotlab texcache` (own encoder: BC7 mode 6 + one
least-squares refinement, BC4/BC5 endpoint search) is used only when it records the PNG's size and
write time and the device reports format support. PNG overrides stay the authoring format.
`AsyncTextureLoading=False` keeps synchronous loading.

**Consequences.** No decode work on the render thread; BC formats cut GPU memory 4:1 (BC5) and
2:1–4:1 (BC7) at a measured quality cost (C2 albedo BC7 49.5 dB; C2 normal BC5 mean 1.5°, p99
4.9°). HD textures pop in a few frames after first use instead of stalling.

## ADR-026 — Moonlight: additive, shadow-mapped, off by default (2026-10-15)

**Context.** The M3.2 fill light (unshadowed, BSP only) brightened covered places — the M3.2 review
floor is in a vaulted passage — and did not reach characters.

**Decision.** `MoonLight*` INI settings (default off). The moon is added on top of the original
lighting with one formula for BSP and meshes; visibility from two static orthographic depth maps
(moon direction, zenith) rendered once per level from the level model's polygons (sky ceiling,
invisible, portal and translucent polygons excluded). Default: a high moon (68°), faint
(intensity 0.065, sky share 0.35). Per-vertex CPU line checks were tried and rejected (solid sky
ceiling, triangular gradients).

**Consequences.** Outdoor streets and characters gain 12–26 % luma, covered places 0–5 %; the level
stays dark. Actors and movers cast no moon shadows; 2×32 MB GPU memory per level (4096² D16).

## ADR-027 — Config booleans through the engine's bit masks (2026-10-15)

**Context.** `NormalMapping=False` / `HDTextures=False` had never switched anything off: the engine
assigns each config bool its own bit mask (0x40, 0x20, …; logged), while the code read the whole
DWORD with a default of 1.

**Decision.** WOT booleans default to all bits set (on) or 0 (off) and are reduced to 0/1 through
their engine mask at Init. Upstream booleans (`UseVSync`, `GammaCorrectScreenshots`, `UsePrecache`)
behave the same way and are left unchanged for now: fixing `UseVSync` would change every timing
baseline measured since M2 (owner decision).

**Consequences.** All M3.3 switches work both ways (verified by log); earlier "NormalMapping=False"
statements in M3.2 documents were never exercised and are corrected in STATUS.

## ADR-028 — One Power identity: the source is a white point and a motion (2026-10-15)

**Context.** Saidin and saidar must read as white light, not as yellow or blue magic, and stay
distinguishable from the five elements.

**Decision.** Saidin = warm white (~4750 K black body; white core, golden undertone in falloff),
turbulent crackling motion; saidar = neutral white (~6300 K), smooth spiralling ribbons. Elements
are secondary, dim, mostly desaturated layers (Air almost colourless). Effects are client-local
sprites spawned on every client from replicated channel state (no extra replication traffic);
textures are generated by our own code. Specification:
`docs/research/ONE_POWER_VISUAL_IDENTITY.md`.

**Consequences.** Works with any renderer (UE1 translucent sprites). Distinction relies on
motion as much as colour; the owner's artistic review decides the final look.

## ADR-029 — Co-op front end by subclassing the original menus (2026-10-15)

**Context.** WoT's menus are UnrealScript `Engine.Menu` subclasses with hard-coded navigation; no
data-driven game-type list exists.

**Decision.** Subclass `menuMain` (append "Cooperative Survival"), `menuStartArenaServer`
(`GameClass = CoopGame`), `MenuHUD` and `giEntry`; select the front end through the working copy's
URL/INI. No separate launcher unless a blocker appears.

**Consequences.** Every original entry keeps its original code; game files stay untouched. The
layout of the appended entry and keyboard navigation need an owner test on the visible desktop.

## ADR-030 - Co-op launch profile with its own INI files (2026-10-15)

**Context.** Players must start the co-op mode without editing INIs; the owner's PC needs
`UseDirectDraw=False`; the player's own settings must stay intact.

**Decision.** `wotlab coop-profile` creates `System\WoTCoop.ini` / `WoTCoopUser.ini` from the
player's files and a `Play Cooperative Survival.cmd` launcher that starts `WoT.exe -ini= -userini=`
(supported by Core.dll). The profile owns only its keys (renderer, window, front end, bindings,
moonlight); re-running keeps the player's other changes.

**Consequences.** Original `WoT.ini`/`User.ini` untouched; the co-op settings are explicit and
repeatable. Arguments must be quoted in PowerShell (an unquoted `-ini=X.ini` creates a stray `X`
INI that selects Glide and can shadow a package).

## ADR-031 - Graphical HUD from generated art and OFL glyph atlases (2026-10-15)

**Context.** The engine's bitmap fonts do not scale; UE1 Canvas has no vector drawing; the owner
needs a readable fantasy HUD at 720p-1440p.

**Decision.** All UI art is generated by our code (`wotlab.coopui`); text is drawn glyph by glyph
from atlases rasterised from SIL OFL fonts (Cinzel, EB Garamond); translucent + modulated
styles only, DrawColor for tints; layout in 1920x1080 reference units scaled by screen height.

**Consequences.** No third-party art; works with any renderer; fonts are distributable (OFL) but
stay in the cache until a distribution decision.

## ADR-032 - One Power feedback: screen-space in first person, replicated events elsewhere (2026-10-15)

**Context.** Own 3D effects near the camera either cover the view or are hidden (M3.3 hid them);
weave visuals must follow server decisions without per-particle replication.

**Decision.** First person: the HUD draws edge glow, edge threads and hand motes (centre clear).
Third person and weaves: the server spawns one short-lived `CoopFxEvent` (bNetTemporary) per
event; every client simulates a local `CoopFx` burst. Persistent states (aura, shield, bind,
circle links) are client-local actors driven by replicated state.

**Consequences.** Traffic stays tiny; visuals always match server outcomes; the local player now
perceives their own channeling.

## ADR-033 - Lobby and results as phases of the co-op game (2026-10-15)

**Context.** A lobby needs server-authoritative state, joining, leaving and host rules; UE1 has no
lobby framework.

**Decision.** `CoopGame` phase 5 (Lobby) and the end phases host in-level menus (`CoopMenuLobby`,
`CoopMenuResults`); every change is a replicated server request validated by caller and phase; the
host is the listen server's player or the first player of a dedicated server (hand-over on leave).

**Consequences.** Players walk the level while waiting; retry/return to the lobby without a map
reload. Changing a pawn's model in the lobby is not offered (the source's rules and light change).

## ADR-034 - Borderless fullscreen in the renderer (2026-10-15)

**Context.** WinDrv's exclusive fullscreen relies on DirectDraw, which the co-op profile disables
to keep the window on screen; the M3.3 owner session crashed entering fullscreen.

**Decision.** `FullscreenMode=0` (default): the renderer turns a fullscreen request into a
borderless popup at the monitor's resolution and handles WinDrv's F12 re-creation as a toggle;
`FullscreenMode=1` keeps the exclusive path.

**Consequences.** No mode switches; alt-tab safe; verified on the invisible desktop, the visible
desktop needs the owner's session.

## ADR-035 - A perceptible moonlight preset and a live look comparison (2026-10-15)

**Context.** 0.065 was invisible to the owner; the brief asks for an obvious ON/OFF comparison.

**Decision.** Co-op profile moonlight 0.20 (shadows, characters); renderer console command
`WOTLOOK ORIGINAL|REMASTER|TOGGLE|MOON <i>` bound to F7/F8 (run time, nothing saved).

**Consequences.** The renderer defaults (moon off) and WoT.ini are unchanged; the owner can compare
in the same frame of play.

## ADR-036 - Mashadar from the game's own actors (2026-10-15)

**Context.** Arena_05 places no Mashadar; forcing the guide's functions from script left it in an
inconsistent state.

**Decision.** Spawn `WOTPawns.MashadarGuide` at the Mashadar path node nearest the defenders in the
last wave with Mission_04's settings and let its own code wake and hunt; host option, default on.

**Consequences.** Original behaviour (lurks until approached, lethal on contact); multiplayer
visibility still to verify.

## ADR-037 - Asset registry in this repository (2026-10-15)

**Context.** The owner asked to register assets and captures in AssetPipeline; its project ids are
fixed in code, it is frozen for features, its licence gate refuses franchise-derived content, and
this project must not modify it.

**Decision.** `wotlab.assetregistry` writes `docs/assets/registry.json` (metadata in AssetPipeline's
import fields: provenance, licence, sha256, lineage, approval) and a private captures index.

**Consequences.** Importable later if the owner extends AssetPipeline; no files leave the cache.

## ADR-038 - Fire Stream and Spirit Ward as weave actors (2026-10-20)

**Context.** M4.1 B5 asks for one modest, complete Fire and Spirit weave without sacrificing the
existing four; the M2 framework (`CoopWeave`, `ChannelerInfo.TryCast`) pays and validates on the server.

**Decision.** Both are `CoopWeave` subclasses (HUD slots 5/6, keys 6/7). The persistent part is one
replicated actor each (`CoopFireStream`: caster, source, compressed aim, end flag; `CoopWard`: source,
radius, time left) whose rules run on the server and whose visuals are simulated per client, like the
M4 bind. The ward's damage cut lives in `CoopGame.ReduceDamage` (all blow kinds, x0.6) to stay distinct
from the Air Shield (personal, mostly ranged). Names and numbers are gameplay proposals, not canon.

**Consequences.** No per-particle replication; the stream stops on fall/release/exhaustion/link; one
ward per channeler. Balance is provisional until the owner plays.

## ADR-039 - Refused casts are replicated feedback (2026-10-20)

**Context.** A refused weave only printed a console line; the owner's M3.3 verdict asked for visual
and UI indicators.

**Decision.** `ChannelerInfo.NoteRefusal(slot, reason)` increments a replicated serial with the reason;
the HUD pulses the slot and shows a short player-facing reason above the bar.

**Consequences.** Every refusal path (cooldown, power, target, exhaustion, link) reaches the player
without a clock comparison between client and server.

## ADR-040 - Night mist as a renderer distance fog driven by the game (2026-10-20)

**Context.** C4 asks for atmosphere changes between waves; M2 proved the engine's view flash cannot
grade colours (only darken), and the darkening it used buried the M4 moonlight in late waves.

**Decision.** WoTD3D11Drv gets an exponential distance fog in the scene pixel shader, selected per blend
mode by pipeline (opaque -> fog colour, additive -> fade, modulated -> neutral), set at run time by
`WOTLOOK FOG`, off in the original look. `CoopHUD` eases a moonlit, untinted grey mist per wave
(heavier with Mashadar, lifting at dawn), detects support from the `WOTLOOK` reply and keeps the old
darkening only for other renderers. F9 toggles the mist only.

**Consequences.** No INI change and no global tint; costs nothing measurable (perf run 120 fps, max
15.5 ms). Other renderers ignore the command.

## ADR-041 - Spike attribution: test screenshots are logged (2026-10-20)

**Context.** M4 reported two unexplained >100 ms frames per session.

**Decision.** Every scripted screenshot goes through `ChannelerInfo.TestShot`, which logs it;
`CoopTest=perfquiet` is the perf fight without screenshots; `spikes_m41.py` tags each spike with the
events logged before it.

**Consequences.** Both M4 spikes were the test clients' own screenshots (wave start, ClientExitTick-2).
Performance numbers are taken from screenshot-free runs from now on.

## ADR-042 - Captures shown in AssetPipeline as external evidence galleries (2026-10-20)

**Context.** The owner asked to see the captures in AssetPipeline's local dashboard (again; ADR-037
kept them out because its project ids are fixed and its licence gate refuses franchise content), and
on 2026-10-20 explicitly authorized changing AssetPipeline for it, as an exception to the brief.

**Decision.** AssetPipeline gains a generic read-only gallery view of `evidence-gallery/1` manifests
from folders in its gitignored `workspace.local.yaml` - not a third project, no catalogue, no
generation or approval. This repository writes the manifests and reduced JPEGs to
`private/galleries/<id>/` (`gallery_m41.py`), labelled PROPRIETARY_LOCAL_ONLY and PENDING_OWNER_REVIEW.

**Consequences.** Game-derived images stay in the private cache and are served only on 127.0.0.1.

## ADR-043 - Spell lights are lit per pixel by the renderer, with an engine-light fallback (2026-10-21)

**Context.** M4.2 requires weaves (and the new Light Orb) to light walls, floors and characters for
real. UE1's dynamic lights re-bake lightmaps on the CPU: coarse, no normal-map response, no shadows,
and they flood (linear falloff).

**Decision.** Client-local `CoopLight` actors carry linear colour, intensity, radius, source size,
specular and a shadow flag; WoTD3D11Drv reads them through the engine's reflection every frame and
lights them per pixel (BSP and lit meshes). The engine does not light them while the renderer reports
`spell=1` in its `WOTLOOK` reply; otherwise (other renderers, original look, F10) the same values drive
an engine light. Details `docs/research/DYNAMIC_SPELL_LIGHTING.md`.

**Consequences.** No replication cost (lights are simulated by the effects on each client); one
comparison key shows per-pixel vs the 1999 method; renderer and script share a field-name contract.

## ADR-044 - Dynamic shadows from last frame's mesh polygons (2026-10-21)

**Context.** Characters never cast shadows (M3.3 moon map is level-only); spell lights should cast too.

**Decision.** The renderer collects the world-space polygons of meshes it drew (near shadowed spell
lights and within 2600 uu of the camera) and renders them, one frame later, into omnidirectional maps
for up to two spell lights and into a camera-centred moon map multiplied into the static one.

**Consequences.** Characters, enemies and props cast moon and spell-light shadows with no engine
changes; one frame of latency; off-screen meshes and the first-person body do not cast. F11 compares.

## ADR-045 - Ambient occlusion darkens only baked light, from an opaque-only scene target (2026-10-21)

**Context.** UE1 interleaves opaque and translucent draws, clears depth mid-frame and draws the HUD
into the same buffer; there is no clean pre-translucency point and no normal buffer.

**Decision.** A third scene render target written only by opaque pipelines holds the baked lighting
and linear depth; GTAO-style horizon integration + depth-aware blur at the end of the frame subtracts
`(1 - ao^1.8) * intensity * baked` from the colour (`docs/research/AMBIENT_OCCLUSION.md`).

**Consequences.** Particles never occlude, the HUD and lights are not darkened, dark places keep their
visibility; the effect is subtle at night (~7 % mean) and stronger in lit places. Off with MSAA.

## ADR-046 - Replicated co-op effect actors are not net-temporary; weaves are re-granted on restart (2026-10-21)

**Context.** WoT's `Effects` replicates once by default: client copies of wards, fire streams, binds
(and the first Light Orb) never received their end flag or destruction. Separately, respawned players
had lost every weave since M2 (inventory dropped on death, weaves given only at login).

**Decision.** `bNetTemporary=False` on every replicated co-op effect (CoopLightOrb, CoopWard,
CoopFireStream, CoopBindEffect); `CoopGame.RestartPlayer` re-grants the weaves (no duplicates).

**Consequences.** Verified on loopback: client orbs unravel (0 -> 4 per client), a risen player weaves
again; earlier MP reports' wards/fires "ending on clients" were never verified and were LIKELY wrong.

## ADR-047 - No SSGI or ray tracing in M4.x (2026-10-21)

**Context.** The brief asks to evaluate SSGI and keep DXR separate.

**Decision.** Assessed only (`docs/research/SSGI_FEASIBILITY.md`): the AO foundation makes a one-bounce
SSGI feasible, but the lightmaps already contain bounce light and the scenes are dark; not built.

**Consequences.** No extra GPU cost or temporal machinery; a focused prototype stays possible on the
current buffers if the owner asks after reviewing the spell lights.

## ADR-048 - Remaster scope: the route the waves use, chosen by measured coverage (2026-10-21)

**Context.** The brief asks to leave the single courtyard for a representative adjacent route, without
mass retexturing and without approval of the courtyard set yet.

**Decision.** Route courtyard -> passage hall -> start area; the six most visible non-courtyard
textures on six rig cameras (~52 % of each view) rebuilt with the unchanged M4 identity-first
pipeline; nothing beyond them.

**Consequences.** Ten materials in total, all PENDING_OWNER_REVIEW; the method scales one route at a
time and stays reviewable with identical cameras (`experiments/M4.4-remaster/route_m44.py`).

## ADR-049 - Per-node material constants, refreshed at every 3D draw (2026-10-22)

**Context.** The owner saw the lighting of the whole environment change when looking up or down
(M4.4 play session). Measured with a pitch-only sweep and rotation reprojection of the same surfaces
(`experiments/M4.5/lighting_a45.py`): the main level was drawn with the sky zone's scene-node constants
(camera ~5100 units up) whenever a sky polygon was visible, so moon shadows, light positions and mist
jumped. A second, smaller cause: half-float depth in the AO buffer.

**Decision.** The material constants belong to the node being drawn: `WoTEnsureFrame` compares each
3D draw's `FSceneNode` with the one the constants were built for, flushes and rebuilds when it differs.
The AO base target is 32-bit float.

**Consequences.** Fixed surfaces stay within 0.985-1.000 median brightness across pitch changes (M4.4:
down to 0.739), the original renderer's own noise floor. Cost: one pointer compare per draw plus one
rebuild per node change (~2 per frame with sky in view); +16 MB at 1080p for the AO buffer.
See `docs/research/LIGHTING_STABILITY.md`.

## ADR-050 - Original ter'angreal are used through the game's own code, from a separate panel (2026-10-22)

**Context.** Pickups worked but the co-op HUD hid the game's hand of angreal and the profile rebound the
fire button, so collected items were unusable. Reimplementing 60+ items is neither possible without
reading their scripts nor desirable.

**Decision.** `G`/`H` (held use / next) call `ChannelerInfo.ServerUseTerAngreal`, which calls
`WOTPlayer.UseSpecifiedAngreal` on the server - the original selection, reflector, charge and effect
code. A compact panel (bottom right, separate from the nine weave slots) shows the carried items with the
game's own icons; the server mirrors class, name and charges. Ter'angreal never raise capacity; a
"resonance" adaptation lowers the cost of weaves of the item's element (explicit table, no stacking).

**Consequences.** Items behave as in the original game, server-authoritative, also for network clients.
The original hand selection keys still work internally but are not shown. See
`docs/research/TERANGREAL_INTEGRATION.md`.

## ADR-051 - Magical detection by enemy capability through the original AI's HearNoise (2026-10-22)

**Context.** Holding the Source should matter beyond casting, without a global detection-radius
multiplier and without claiming that every Shadowspawn senses channeling (the books do not say so).

**Decision.** A server-side signature per channeler (holding 0.35, linked 0.5, a weave's flare, a held
Fire Stream); a per-class capability table (`CoopGame.SenseRange`): Myrddraal sense either half within
2600 x signature (documented gameplay adaptation), Trollocs and Mashadar never. A sensing enemy that is
not already fighting the player gets `HearNoise(signature, player)` - the original AI investigates.
The HUD's "SENSED" cue mirrors the server's count. No drain for holding the Source.

**Consequences.** Released players are found only by sight and hearing; holding is a faint signature;
casting near a Fade draws it in. Verified with a Fade and a Trolloc at equal distances (m45). The table
is ready for genuine channelers. See `docs/research/SOURCE_AND_DETECTION.md`.

## ADR-052 - Circles require the Source held; freed members keep holding it (2026-10-22)

**Decision.** Offering and accepting a link need the Source held (an accept while released is
deferred, the offer stays open); releasing while linked leaves the circle; a member freed by a broken
circle stays holding (since M2 they dropped to released). Auto-embrace never accepts a link. Interrupted
holds and links are reported on the HUD.

**Consequences.** Circle test scenarios embrace first (updated scripts); `m45mp` covers the new rules.

## ADR-053 - AssetPipeline VFX: frame textures in the package, true-colour atlas cells in the renderer (2026-10-22)

**Context.** AssetPipeline (M7) delivers Fireball v005 and Arcane Weaving v004 as UE1 packages (8-bit BMP
frames) plus engine-neutral true-colour flipbook atlases (`assetpipeline.flipbook_set/1`), pinned by
sha256 in `integrations/assetpipeline/*/delivery_manifest.json` (merged from its branch, text only).
It had never targeted WoTD3D11Drv; its in-game checks used SoftDrv and D3DDrv.

**Decision.** No Niagara-like runtime. `wotlab vfx` verifies every consumed file against the manifest and
writes (a) `CoopVfxAP.uc` + the BMP frames into the private build assets (UE1 textures, the fallback for
every renderer) and (b) `HDTextures\WoTCoop.vfx.ini`, mapping each frame texture to its atlas cell, read
in place from the AssetPipeline delivery. WoTD3D11Drv resolves `vfx:<set>:<frame>` index entries by
cropping (optionally desaturating and tinting) the cell from an atlas decoded once. Timing stays in
UnrealScript (client-side visuals of server events); effects fall back to the M4.4 visuals when the
frames are missing or when the player chooses "classic" (F3). Saidin and saidar use the weave art
twice, desaturated, with their own whites, and differ in motion and timing.

**Consequences.** No copies of atlases, no AssetPipeline modification; derivatives stay review-PENDING
and LICENSING_REVIEW_REQUIRED as recorded upstream. Not implemented: soft-particle depth fade,
distortion, ribbons (the deliveries contain baked flipbooks only).

## ADR-054 - Cooperative Survival is the second main-menu entry (2026-10-22)

**Decision.** The entry is inserted after the first original entry (single player); selections below it
are passed to the original menu code with their original numbers. A breathing Source emblem and a short
subtitle are drawn over the original menu at measured positions; nothing else is redrawn.

## ADR-055 - Mouse for every menu through a console subclass (2026-10-22)

**Decision.** `WoTCoop.CoopConsole` (extends `WOT.uiConsole`, set by the co-op profile) turns the mouse into the
menus' own keys in the `Menuing`/`MenuTyping` states: hover selects (only when the mouse moved), left click = Enter
or a value step, right click = Escape, wheel = Up/Down or value. Hit boxes come from each menu's own layout
(`menuWOT.MenuListPosX/Y[n]`, column offsets, entry text width) or from the rows the co-op screens publish. Windows
cursor where the viewport offers it (`bShowWindowsMouse`, `WindowsMouseX/Y`), a drawn cursor moved by the mouse axes
otherwise; axes are consumed in menus; clicks are swallowed for 0.35 s after a menu closes.
**Why.** The original menus are keyboard menus; replacing them (UWindow, own menus) would redesign approved screens.
**Rejected.** The `uiHUD.Mouse` cursor (exists only for the in-game item windows); hard-coded desktop coordinates.

## ADR-056 - The Light Orb is a globe; true-colour FX textures through HDTextures (2026-10-22)

**Decision.** New look: a luminous sphere sprite (512 px true colour via `HDTextures\WoTCoop.Fx.Globe*.png`, P8 in the
package), threads only while it forms, no sustained threads/arcs/trail/bursts, contraction on dissipation; light
2.0 / body 145 / reach 1200 (was 1.5 / 130 / 1000). `wotlab vfx` installs the package's own true-colour FX textures.
**Why.** Owner review of M4.5; the game's 8-bit import bands smooth gradients. Measured +25 % light on the stone.

## ADR-057 - Woven strands: GPU ribbons from engine-neutral strand sets (2026-10-22)

**Decision.** WoTD3D11Drv draws `CoopStrandFx` actors (reflection) as camera-facing ribbons generated in the vertex
shader from one structured buffer of strand keys (Catmull-Rom along, linear in time), once per frame at the first
canvas tile (found with a draw-call trace), restoring the scene pass afterwards. Strands are client-local cosmetic
actors spawned from existing replicated state/events: nothing new is replicated.
**Why.** Sprites cannot braid, wrap or lie on the ground; per-frame CPU geometry and per-particle replication are
avoided. **Rejected.** Baked strand flipbooks only (M4.5: not noticed in play); a geometry shader path.

## ADR-058 - Strand data is an AssetPipeline export, delivered text-only and read in place (2026-10-22)

**Decision.** AssetPipeline owns `assetpipeline.strand_set/1` (`asset_pipeline.vfx.strands`, generic recipes,
deliverable `shared.woven-strands`); the mod receives a sha256-pinned delivery manifest via `asset-cli integrate`
(int_4a8f12ca9395) and `wotlab strands` converts in place. Recipes stay engine- and game-neutral.
**Why.** Owner authorization (M4.6 Track D) to produce through the shared pipeline; one canonical schema that Unity/
Unreal ribbons can reuse; provenance and approval stay in AssetPipeline.

## ADR-059 - Soft particles from the AO base depth, distance per sprite (2026-10-22)

**Decision.** The AO base target (view depth) is bound whenever AO, soft particles or strands need it; blended batches
read it (t10) instead of writing it; world sprites fade by depth difference over a quarter of their own world width
(3..24 units). **Why.** No new depth pre-pass, no typeless depth buffer; small sparks and stones keep their edges.
**Limits.** Surfaces drawn after a sprite in the same frame are not faded against; off with MSAA.

## ADR-060 - F3 compares the previous build's effects with the new ones (2026-10-22)

**Decision.** `bClassicVfx` now means "the M4.5 look" (its AssetPipeline Fireball/weave frames included);
`CoopApFx.Use()` depends only on the frames being present, `Wanted()` gates the M4.6 additions. Labels: "PREVIOUS
(M4.5)" / "NEW (M4.6)". **Why.** The owner judges improvements against what was reviewed last.

## ADR-061 - The Light Orb's body is an opaque sphere impostor, not a brighter sprite (2026-10-23)

**Decision.** WoTD3D11Drv draws `CoopGlobe` actors (reflection, like the strands) as a camera-facing quad whose pixel
shader shades a sphere in screen space (always round: a true-perspective sphere near the view's edge reads as an egg)
with premultiplied alpha - opacity 0.96, white heart, the Source's colour at the rim, a slow surface drift - plus an
additive halo; depth-aware (hardware depth at the sphere's front, scene depth per pixel). The orb's light is unchanged.
**Why.** Owner (M4.6): "too transparent". Additive sprites cannot cover the background; more light only washes them
out. **Fallback.** Other renderers, `WOTGLOBES 0` and the original look keep the M4.6 sprite globe.

## ADR-062 - First person: weaves form as two-handed gestures at a focus below the crosshair (2026-10-23)

**Decision.** One gameplay event, two presentations (`CoopPresent`): the caster in first person sees the weave form
at a focus 44 units ahead and 7 below the eye, from two hands just below the view, following the view with a short lag
(rate 14/s); everybody else sees it beside the caster's right shoulder. The formation is a new AssetPipeline composition
(`gesture`, strand generation v002, ADR-153 there). Effects that start at the caster (Bind thread) start at that focus
for the caster; structures round the body (Air Shield lattice) are not drawn for their owner. The renderer fades
ribbons out between 10 and 34 units from the camera and caps a ribbon at 2.2 % of the view height.
**Why.** M4.6 captures: ribbons crossed the whole first-person view (lattice round the camera, threads from under the
camera, helices end-on). **Rejected.** Screen-space (HUD) weaves - the owner asked for world-space threads.

## ADR-063 - Third person: a shoulder camera in a thin subclass of each channeler class (2026-10-23)

**Decision.** `CoopGame.Login` spawns `CoopAesSedai` / `CoopForsaken` (subclasses of the game's classes, only
`PlayerCalcView` overridden) whose behind view asks `CoopHUD.ShoulderCamera`: 140 units behind the right shoulder,
box-traced so it pulls in at walls (see-through self when very close), eased (configurable), never replicated. Key V
(`ToggleCamera`); declining a link moved to N. Settings in `CoopMenuControls` (globalconfig, co-op user ini).
**Why.** The game has only the engine's console `behindview` (centred, rigid, no key). A camera actor as ViewTarget
would change the engine's own-pawn and first-person-hand rules; a subclass keeps behind view semantics (pawn drawn,
no hands) and every existing first/third-person check. Original scripts never compare the player class exactly
(identifier scan of WOT). **Aim.** The weaves still trace from the eyes (server-authoritative): no advantage through
walls; a marker shows where the aim lands when it differs from the screen centre.

## ADR-064 - The final image never goes below black (2026-10-23)

**Decision.** The present pass clamps the scene colour at 0 before colour correction and gamma; modulated polygons are
never lit by moon/spell light. **Why.** AO subtracts darkening from baked light in the HDR target; over dark blended
sprites drawn after the opaque scene (the Myrddraal's black smoke) the colour went negative and became NaN after gamma:
flat white/cyan/green blocks (since M4.3; green spots in the M4.6 captures). Measured: ~2000 white pixels -> 6 with AO
on. A subtractive AO pass that knew the final colour would be exact; the clamp is the safe minimum.

## ADR-065 - Local glow for the One Power only, no global bloom (2026-10-23)

**Decision.** Strands and globes are drawn a second time into the bloom chain's half-resolution target (glow shaders: thread
cores and leading points; only a globe's limb), blurred at two radii with the existing gaussian, added to the scene colour
before the canvas. INI `StrandGlow`/`GlowIntensity`/`GlowRadius`. **Why.** The owner wants threads that look luminous, not
merely coloured; a threshold bloom over the whole image would wash out the dark city and the HUD. **Limits.** Under MSAA the
glow is not depth-tested per pixel (hardware depth only for the strands themselves).

## ADR-066 - Screen-space distortion from a mid-frame scene copy (2026-10-23)

**Decision.** `CoopDistort` actors (pressure, heat, ring) read a copy of the scene colour taken in the strand slot (resolved
under MSAA) through depth-tested camera-facing quads; never over the HUD; INI `Distortion`/`DistortStrength`. **Why.** The
insertion point already existed (ADR-057) and needs no change to the frame's other passes. **Limits.** Sprites drawn earlier
in the frame are distorted with the background; later transparent surfaces are not.

## ADR-067 - Soft particles with MSAA through a multisampled depth target (2026-10-23)

**Decision.** With MSAA the AO base target is created multisampled (AO stays off with MSAA) and blended scene pipelines use
MSAA shader variants reading `Texture2DMS` sample 0. **Why.** The owner's AA choice should not silently disable a feature;
sample 0 is sufficient for a fade over 3-24 units. **Rejected.** Resolving depth each time a blended batch starts (cost).

## ADR-068 - The courtyard dressed client-side with stand-ins of the game's decorations (2026-10-23)

**Decision.** `CoopEnvironment` places, by deterministic traces on every client, non-colliding `CoopProp` stand-ins wearing
the game's own decoration meshes (rocks, skull torches, Mordeth's statue) plus warm torch and cold statue CoopLights; hidden in
the original look; `ToggleEnvironment` for A/B. **Why.** The original decorations are `bStatic` (cannot be spawned); the level
file must not be edited; no collision means no change to gameplay or AI paths. **Status.** A modest, PARTIAL improvement: new
geometry and authored props would be the next step.

## ADR-069 - Spawns need a path; stuck Shadowspawn are moved (2026-10-23)

**Decision.** A wave spawn point is used only if the new Shadowspawn has a path (`FindPathToward`) or line of sight to its
target (the last of three rounds accepts any point); Mashadar's path nodes are excluded; a Shadowspawn that has an enemy but has
not moved for 20 s and cannot see it is moved to a reachable point out of the players' sight. Both are logged as navigation,
separately from magical detection. **Why.** M4.6: a Myrddraal spawned off the path network sensed the players and never came.

## ADR-070 - Load the Shadowspawn's sound packages at level start (2026-10-23)

**Decision.** Server and clients load TrollocA/MyrddraalA/AesSedaiA (and the Shadowspawn classes) when the level starts.
**Why.** The M4.6 frames over 40 ms at the first spawn were these packages loading from disk mid-fight (log order), not
texture uploads. Measured after: no frame over 40 ms at 720p/1080p/1440p, no package loaded during play.

## ADR-071 - Organic threads: AssetPipeline generator v4 strand sets, filaments expanded in the vertex shader (2026-10-23)

**Decision.** The One Power's threads come from AssetPipeline's new `organic` composition (bundles that braid, part and rejoin;
data-driven behaviours; generic `turbulent_channeling` / `harmonious_channeling` profiles mapped to saidin / saidar; ADR-157 there - renumbered from 156 on merge),
delivered pinned (`integrations/assetpipeline/strands_m471`). The strand file becomes `WOTSTRD2` (152-byte records with the set's
`filaments/1` block; `WOTSTRD1` still read) and WoTD3D11Drv draws every strand as `count` finer threads with one instanced draw
per effect (SV_InstanceID = filament), the offset formula mirroring AssetPipeline's reference; filaments may be 1.6 px instead of
4. Every weave formation, the held Shield / Bind / Ward, the circle links and the orb's forming use them; F4 (`ToggleStrands`,
`CoopHUD.bClassicStrands`) and a renderer without them keep the M4.7 gestures; `WOTSTRANDS FILAMENTS 0|1`, INI `StrandFilaments`.
**Why.** The owner: "too geometric, like wireframes; thick and isolated" and approved a reference of dense interwoven silk.
Hundreds of threads from tens of curves keeps the data small and the GPU cost bounded. The loose source sparks of the impacts
(owner: "disconnected glowing dots") are dropped in this look.

## ADR-072 - The Fire Stream's fire is a renderer feature: ray-marched flame volumes (2026-10-23)

**Decision.** `CoopFlame` actors (client-local; tube or ball; R0, R1, length, heat, smoke, density, flow, bend, shell) are drawn
by WoTD3D11Drv's new pass (`WoTFlames.cpp`): the back faces of a bounding box, 14 (high) or 8 (low) steps per pixel through a
domain-warped, advected value-noise field with ridged tongues, a blackbody-like ramp (no white blob), smoke absorption of the cool
parts, clipped by the scene depth (walls cut the fire). The Fire Stream pours two of them (an outer cone and a hotter core),
splashes a ball where it meets a wall, cools and collapses when released; the threads only ignite it (organic `ignite`) and
wisp round the hand. The Fireball, its explosion and burning Shadowspawn use the same volumes. `WOTFLAMES 0|1|2`, INI
`FlameQuality`; without them the AssetPipeline Fireball v005 flipbooks stay. **Why.** The owner rejected the stream as "a glowing
coil"; the v005 projectile flipbooks could not make a sustained, directional, wall-aware stream. **Rejected.** New flipbooks of a
stream (flat billboards were the complaint); a particle swarm (overdraw, no continuity).

## ADR-073 - The Fire ability's two modes: tap = Fireball, hold = Fire Stream (2026-10-23)

**Decision.** The Fire key (6) only starts a clock when pressed; released before `FireHoldSeconds` (0.22 s, configurable) it throws
a Fireball (`CoopWeaveFireball`, server projectile: 24 direct + 22 blast within 190 units with fall-off, players never hurt,
16 Power, 2.2 s cooldown); held past it the Fire Stream pours (unchanged numbers) until the key is released (`ServerFireRelease`,
no refund) or its 2.4 s end. Nothing is sent at the press, so a hold never throws a Fireball first; the decision is made on the
client (no network round trip). Alternative: Controls > "Fire key: separate keys" (6 toggles the stream as before, 9 throws).
HUD: a small ball on the Fire slot shows the Fireball's readiness and cooldown. **Why.** The owner's choice (option B). The
stream's damage and cooldown rules are untouched; only its end (release) is new.

## ADR-074 - Hit reactions: mass-scaled push and a short stagger with recovery immunity (2026-10-23)

**Decision.** `CoopReact` (server): the Lance pushes the struck Shadowspawn back along its flight, the Shockwave throws back and
up with a 0.65 s stagger, the Fireball's blast pushes radially with a 0.45 s stagger; push scaled by 100/mass (0.35..1.4); stagger
= ground/air speed x 0.25 for its time, then 1.3 s in which blows land but barely move it and never stagger (no stun-lock). The
game's own pain animations still come from the damage events; no animation data is changed. Clients see dust, stones and a
pressure ring (`FX_KNOCK`), burning bodies (`CoopBurn`). **Why.** Owner: "enemy reactions and combat feedback need improvement" -
without raising damage numbers.

## ADR-075 - The chat and its commands: a console state, an explicit registry, server delivery (2026-10-23)

**Decision.** The chat lives in the co-op console (state `CoopChat`: Enter opens in play; every key press goes to the chat, key
releases and mouse aiming pass) and the co-op HUD (bottom left, above the health block, never over the weave bar; fades when
closed). Messages go to the server (`ServerChat`: sender from the server's own record, 160 characters, 6 per 5 s) and back to each
recipient's ChannelerInfo (`ClientChat`, reliable, owner-only); channels all / team / circle / whisper. Slash commands are an
explicit registry (`CoopChat`, data rows with aliases) routed to the same server functions the keys use. **No path from chat text
to the engine console exists.** **Why.** The owner's M4.7.2 requirements: a polished chat, safe commands, Balefire reachable only by
command. **Rejected.** Reusing the engine's `say`/console typing (it executes console text and its overlay is the developer console).

## ADR-076 - Balefire: command-only, server-authoritative unmaking, a replicated beam drawn as a flame volume (2026-10-23)

**Decision.** Balefire (Fogo Devastador) exists only as a chat command (`/cast balefire|fogodevastador`, `/stop [balefire]`) and is
always available. There is no slot, unlock or key. The server owns it (`ChannelerInfo.ServerBalefire` -> `CoopBalefire`):
* It costs 30 Power to start, then drains 18 Power/s x the cost factor, never less than 1.6 x the best regeneration, so it always
  ends.
* It ends on stop, exhaustion, death, release, a link under another leader, the end of the defence, and disconnect.
* It traces up to four enemies in a line, then the world.
* Ordinary enemies are unmade (`CoopUnmade`: `Killed` with damage type `Balefire`, no corpse, a white fade). Bosses (the Director's
  Elite, or health >= 600) are burnt at 120/s and only their last health is unmade. Mashadar is immune.

Clients draw it from one always-relevant actor (caster, Source, aim, length, an unmake serial; its Location is the origin) as
WoTD3D11Drv flame volume kind 3, which mirrors AssetPipeline beam profile `beam_shared_liquid_energy_v001` (ADR-158 there). The
march for kind 3 is confined to the part of the ray near the axis. **Why.** The owner's M4.7.3 requirements: an overwhelming,
unmistakable weave, server-confirmed, never unlimited, readable in first and third person. **Rejected.** A hitscan damage weave on
the weave bar (it would be just another weave and could be bound to keys); a sprite or texture-strip beam (it reads as a laser and
cannot ripple in depth); destroying corpses after a normal death (the death animation and ragdoll would play first); unmaking
bosses at a touch (the Elite and Mashadar finales would end in a second).

## ADR-077 - Cooperative Survival 2.0 completed: budget floor, Siege raiders, reachability repositioning, accounting, silk threads (2026-10-24)

**Context.** The M4.8 checkpoint's director ran, but the first all-archetype match showed: solo waves of one or two Trollocs
(the budget scaled below a fight), an Elite Assault of the Fade alone (the leader's cost ate the budget), a Seal nobody
attacked (it only counted who happened to stand near it), the same ter'angreal every time (the LCG's low bits repeat with a
period of eight), and the upgrade screen crashing the game when it opened after a wave (an iterator on a not-yet-set
PlayerOwner). The owner also asked for a Balefire that reads as a clearly outlined bar of incandescent fire with targets that
flare before they vanish, and for threads that are slower, denser, more visible and volumetric. **Decision.**
* A budget floor of `(2 + wave) x CostWeak` whatever the party; parties change composition and count, never health.
* The Elite's leader is not charged to the budget; its death makes the rest "waver" (defenders' blows x1.35 for the wave).
* Siege: every second Trolloc is a raider; the Seal calls raiders every 3 s through the original AI's own `HearNoise` (no new
  AI state); within 220 units they wear it down, faster with no defender within 450; the HUD counts them.
* Navigation: an enemy that can neither see nor path to its defender beyond 400 units for 6 s is repositioned; every
  repositioning tries up to four candidate nodes (nearest first, out of the defenders' sight) and keeps only one from which the
  defender is reachable; never onto a player.
* One `EnemyDown` per death in the director's accounting (duplicates counted and ignored); a per-wave accounting line.
* The LCG returns its high bits. Tests may keep a scripted defender alive (`?TestGuard=1`, heals counted) - never in play.
* Balefire: a crisp-edged bar (narrow edge smoothstep, small ripple), a white-hot heart cooling to gold and a thin orange rim,
  about 1.5x thicker; an unmade body kindles white-hot for 0.42 s (every skin an original white-hot texture, glow rising), then
  flashes and is gone; the rules (immediate unmaking, kill accounting) unchanged.
* Threads: the AssetPipeline silk sets (ADR-161 there) for every organic family, the M4.7.1 organic sets kept for the F4 A/B
  (silk -> organic -> M4.7 gestures); formation lives x1.35 so the threads overlap the cast instead of delaying it; the silk
  Air Shield is dimmed from inside its owner's view.
**Why.** The owner's M4.8 brief: enjoyable, readable waves that always reach their objective, enemies that reach the
defenders, and visuals judged in play. **Rejected.** Health multipliers per player; teleporting enemies next to players; a new
AI state machine for raiders (the original's goals already follow noises); slowing every strand animation by one factor.
