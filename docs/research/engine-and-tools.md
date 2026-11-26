# Engine and modding-tools research (Milestone 0)

Date: 2026-10-13. Web research (time-boxed ≈25 min, no game files involved) reconciled with
local read-only package analysis (`docs/audits/gameplay-architecture.md`). Several sites
(PCGamingWiki, VOGONS, ModDB, FilePlanet, Fandom, GOG support) refused automated fetches;
claims taken only from search snippets say so.

Labels: **VERIFIED** (a fetched source says it explicitly, or local evidence shows it) ·
**LIKELY** · **UNKNOWN** · **BLOCKED**. "Local" = checked against `<game-dir>`
with `wotaudit` (read-only).

## Summary

| Topic | Conclusion | Label |
|---|---|---|
| Engine | Unreal Engine 1, an Epic build of the ~224/225 era (contemporary with Nerf Arena Blast, older than UT 4xx). WoT's "333" is Legend's patch number, not an Epic build number | VERIFIED (UELib table) + local `Version: 333` |
| Package format | Standard UE1, licensee 0 everywhere. All 20 script packages and 45 maps are v68; 24 older sound/texture packages are v63 (20) or v61 (4) — matching UELib's "63–68" | VERIFIED (local) |
| Script source | Embedded `ScriptText` in all script packages | VERIFIED (local) |
| Best inspection libs | UELib (MIT) and UE Explorer (GPL-3.0) explicitly support WoT; umodel (MIT) supports WoT textures (not meshes) | VERIFIED |
| Editor | WoTEd shipped broken; community fix chain: WoTEd fix 3 → UnrealEd fix 4 → 333b. No modern-Windows/GOG guide found | VERIFIED / UNKNOWN |
| Modern renderer | Only candidate: darknovismc DirectX 11 renderer v1.6.2 "WoT edition" (closed, no licence found). Kentie D3D10 explicitly does **not** work; UTGLR not for WoT | LIKELY / VERIFIED negative |
| RTX Remix | Needs a purpose-built fixed-function D3D9 render device (as for Deus Ex/UT 469d). No WoT evidence; no WoT engine headers public | UNKNOWN → effectively BLOCKED for now |
| HD textures | An 810 MB community "WoT ESRGAN Upscale Pack v1.1" exists. Stock engine has no S3TC; all 3,664 shipped textures are 8-bit paletted, ≤ 256×256 | VERIFIED |
| Multiplayer revival | 333networks lists WoT as supported; WoT-specific master-server keys undocumented | VERIFIED / UNKNOWN |
| Mutators | `Engine.Mutator` exists in WoT's `Engine.u`; `GameInfo` declares `BaseMutator` | VERIFIED (local) — runtime use UNKNOWN |

## 1. Engine lineage

- UELib's compatibility table lists **The Wheel of Time** as engine branch `225:WoT`,
  package/licensee `63-68/000`, script/audio/texture supported. Neighbours: Unreal 100–226
  (pkg 61), Nerf 225 (63–68), UT 338–436 (68–69), Deus Ex (68). — **VERIFIED**,
  <https://github.com/EliotVU/Unreal-Library>.
- umodel's table lists WoT at package version 68, textures yes, meshes "-". — **VERIFIED**,
  <https://www.gildor.org/projects/umodel/compat>.
- Local: `WoT.log` → `Version: 333`, `Compiled: Jan 12 2000`; scripts/maps FileVersion 68, 24 older
  sound/texture packages v61/v63, LicenseeVersion 0 throughout; engine DLLs linked 2000-01-13. — **VERIFIED**.
- UELib needing a named `WoT` branch implies at least one serialization quirk (likely in
  meshes or Legend-specific native classes). Our own reader parsed every header, name,
  import and export table and every `TextBuffer` without a quirk. — **LIKELY** the quirk is in
  object bodies we do not yet read (e.g. meshes).

## 2. Package format

Standard UE1 layout (Unreal Wiki "Package File Format", <https://unrealarchive.org/wikis/unreal-wiki/Legacy:Package_File_Format.html>):
tag `0x9E2A83C1`; version word (FileVersion | Licensee<<16); flags; name/export/import
count+offset; for v≥68 a GUID and generation list. Names: length-prefixed (v≥64). Export
entry: Class, Super (compact index), Outer (int32), Name, Flags, SerialSize, SerialOffset.
Our implementation: `tools/wotaudit/upkg.py`, tested in `tests/test_upkg.py`. — **VERIFIED**
against all local packages.

`.wot` maps are ordinary UE1 packages with a custom extension (`[Core.System] Paths=..\Maps\*.wot`). — **VERIFIED** (local).

## 3. Editors and IDEs

| Tool | Facts | Label |
|---|---|---|
| WoTEd (`System/WoTEd.exe`, 1999-09-19 build, VB/OCX front-end) | Shipped without a working editor engine; needed specific `COMDLG32.OCX`/`TABCTL32.OCX`; fix chain WoTEd fix 3 → UnrealEd fix 4 → 333b (<https://unrealarchive.org/wikis/unreal-wiki/UE1:UnrealEd_1.html>) | VERIFIED |
| WoTEd on Windows 11 / GOG build | No guide found. The GOG install ships `comctl32.ocx`, `comdlg32.ocx` (2000-05-27), `threed32.ocx`, `msoutl32.ocx`, `picclp32.ocx` in `System/` — but no `TABCTL32.OCX` | UNKNOWN (local file list VERIFIED) |
| WOTgreal | UnrealScript IDE originally made for WoT (Dean Harmon), shareware (snippet of FilePlanet) | LIKELY |
| `UCC.exe` (shipped, 2000-01-13) | Whether WoT's UCC supports `make`/`batchexport` | UNKNOWN — Experiment B |

## 4. Inspection and extraction libraries

| Tool | WoT support | Licence | Notes |
|---|---|---|---|
| UELib (EliotVU) | Explicit (`225:WoT`) | MIT | NuGet `Eliot.UELib` 1.12.0 (2025-09). Usable as a library for deeper object parsing |
| UE Explorer | Via UELib | GPL-3.0 | GUI decompiler/browser; using it is fine, do not vendor its code into this repo without accepting GPL |
| UE Viewer / umodel (Gildor) | Textures yes, meshes "-" (2008 forum: "works like a charm") | MIT | Paletted textures, sounds (`-sounds`) |
| UTX-Viewer | Lists WoT among tested UE1 builds | — | Texture viewing |
| UTPT | Not documented for WoT | — | 2004 beta |
| Our `wotaudit` | Headers, tables, tagged properties, ScriptText (all local packages) | ours | stdlib only; offline-tested + run on the real install |

**Recommendation:** keep `wotaudit` for inventory/structure (no dependency), use umodel for
private texture export in Milestone 0.5, and UELib/UE Explorer only if we need bytecode or
mesh parsing. — decision recorded in `docs/DECISIONS.md` ADR-003.

## 5. Patches and community

- Official **333** (player IDs, console voting, Net Speed) and **333b** (Disguise crash
  fix, seal exploit fix, no more Epic master-server reporting, "all previous Direct3D
  enhancements included"); a separate "Direct3D Update 2 for 333b" changed `D3DDrv.dll`. —
  **VERIFIED** (<https://www.gamepressure.com/download.asp?ID=76979>; D3D update from snippets).
- Local: `D3DDrv.dll` link time 2000-04-25 vs 2000-01-13 for all other engine DLLs. —
  **LIKELY** the GOG build includes a post-333 D3D update. The installed `Help/ReadMe333.htm`
  is the **333B** readme (string "VERSION 333B") while `WoT.log` prints `Version: 333` — **LIKELY**
  the install is 333b (the engine version string does not carry the letter).
- GOG/Nightdive 2022 re-release: hi-res options, Windows 7–11 support. Local: `WoT.exe`
  relinked **2022-11-15**, `ddraw.dll` = "GOG.com DirectX 1-7 wrapper" 4.7.0.700,
  `dxcfg.exe` GOG wrapper configurator, nGlide 2.10 Glide wrapper (2019). — **VERIFIED**.
- Community files (GamePressure, <https://www.gamepressure.com/games/the-wheel-of-time/mods-trainers/zc14c4>):
  "Portal Stone" map (2025-06), **WoT ESRGAN Upscale Pack v1.1** (≈810 MB, 2021-11),
  DirectX11 Renderer v1.6.2, 333b. — **VERIFIED**.
- OldUnreal: no WoT patch. Active forums/Discord: weak evidence only (a 2022 Reddit post). — VERIFIED / LIKELY.

## 6. Renderers

| Renderer | Status for WoT | Label |
|---|---|---|
| Shipped: SoftDrv, GlideDrv (+nGlide), D3DDrv (DX6/7-era via GOG ddraw wrapper), OpenGlDrv, MeTaLDrv, SGLDrv | Present; WoT.ini saves `GameRenderDevice=SoftDrv.SoftwareRenderDevice`, but the last session log shows `D3DDrv.dll` bound mid-session (renderer switched in-game) | VERIFIED (local) |
| darknovismc DirectX 11 v1.6.2 "WoT edition" (2021-01) | Only modern renderer claimed for WoT (FHD, SSAO, SSR, HDR, tessellation; needs VC++2010 x86). No source, no licence found; unsigned third-party DLL | LIKELY works — must be tested in the working copy after a malware scan |
| Kentie D3D10 | Author: tried WoT, "didn't work" (<https://kentie.net/article/d3d10drv/>) | VERIFIED negative |
| UTGLR (Dohnal) OpenGL/D3D9 | Targets UT 436 / DX / Rune, built on Epic 432 headers (<https://www.cwdohnal.com/utglr/>) | LIKELY incompatible |
| dgVoodoo2 (Glide path) | One user report: works, more banding, resolution forced in control panel | LIKELY |
| nGlide (shipped) | Works, recommended | VERIFIED (GOG ships it) |

## 7. RTX Remix

- Remix targets fixed-function **D3D8/D3D9** games
  (<https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/introduction/intro-compatibility.html>). — VERIFIED.
- UE1 games feed Remix pre-transformed "vertex soup" unless a purpose-built D3D9 render
  device is used (Deus Ex Echelon Renderer, MIT, <https://github.com/onnoj/DeusExEchelonRenderer>;
  UT 469d `d3d9drvrtx`, <https://gitlab.com/mmdanggg2/d3d9drvrtx>); animated-mesh
  replacement is not possible there. — VERIFIED.
- WoT's renderers are DX6/7-era or Glide/OpenGL 1.x; the GOG wrapper translates DX1–7.
  No WoT render-device SDK/headers are public. — **UNKNOWN → BLOCKED** until someone can
  build a render device against WoT's 225-era ABI (would require reverse-engineering the
  `URenderDevice` interface from `Engine.dll`/`Render.dll` exports).

## 8. Textures and HD

- Local: 3,664 textures, **100 % P8** (8-bit paletted); sizes mostly 256² (1,369), 128²
  (700), 64² (632). Only 8 exceed 256 px on a side: five 512×512 (`AesSedaiT`, `NatureT`,
  3× `Environment`) and three 512×128/128×512 (`WhiteCloakT`) — so the engine already
  handles 512 px textures. Procedural `FireTexture`/`WetTexture`/`WaveTexture`/`IceTexture`
  are used. — VERIFIED.
- S3TC arrived in UT 428/436, after WoT's build; no S3TC tag for WoT on VOGONS' MeTaL list. — LIKELY absent.
- Practical HD route: replacement packages with larger P8 (or possibly RGBA8, format 5 —
  engine support UNKNOWN) textures; max texture size the WoT renderers accept is UNKNOWN →
  Experiment A.

## 9. Multiplayer extension mechanisms

- UE1 replication (Role/RemoteRole, `simulated`, reliable/unreliable `replication`
  statements) — documented on the Unreal Wiki
  (<https://unrealarchive.org/wikis/unreal-wiki/Legacy:Introduction_To_Replication.html>) and
  **used throughout WoT** (75 classes). — VERIFIED.
- `ServerPackages` (Angreal, WOTPawns, 25 sound/skin packages) and `ServerActors`
  (`IpDrv.UdpBeacon`, `IpServer.UdpServerQuery`, two `UdpServerUplink` lines for
  `master.gamespy.com` and `wotmaster.legendmaster.com`) in `WoT.ini [Engine.GameEngine]`. —
  VERIFIED (local). Adding a mod package to `ServerPackages` is the standard way to make
  clients download/load it. — LIKELY works identically.
- `Engine.Mutator` exists (functions `ModifyPlayer`, `CheckReplacement`, `AddMutator`,
  `IsRelevant`, …) — VERIFIED (local); OldUnreal forum was unsure whether 224 had it
  (<https://www.oldunreal.com/phpBB3/viewtopic.php?p=100048>), local evidence settles it.
- Modes: Arena and Citadel. GOG store says multiplayer "for up to 4 players"; local
  `MaxPlayers=6`. — both VERIFIED; effective limit UNKNOWN.
- Master server: GameSpy is dead; **333networks** lists WoT
  (<https://333networks.com/instructions/wot>) but gives only generic UT keys; WoT's
  `GameName` in `WoT.ini [WOTBrowserAll]` is `wot` (local, VERIFIED) → LIKELY workable by
  pointing `ListFactories`/`UdpServerUplink` at `master.333networks.com` (in the working copy).

## 10. Shadar Logoth (game)

Walkthrough (Tim Warren v2.1, <https://coregamers.com/walkthrough/the-wheel-of-time>):
Missions 2–4 are Streets / Bowels / Escape from Shadar Logoth; Mashadar appears as damaging
"lines of white mist", countered by the Spirit Shield. — VERIFIED.
Local LevelInfo titles confirm `Mission_02` "The Streets of Shadar Logoth", `Mission_03`
"The Bowels of Shadar Logoth", `Mission_04` "Escape from Shadar Logoth", plus the arena
`Arena_05` "Aridhol Awakens" (Aridhol = the city's former name). — VERIFIED (local).
Mashadar is implemented in `WoTPawns` (`MashadarManager`, `MashadarGuide`, …), not `MachinShin`
(the Ways' Black Wind). — VERIFIED (local). Details: `docs/audits/shadar-logoth-feasibility.md`.

## 11. Legal facts (see also `docs/LEGAL_CONSIDERATIONS.md`)

- Developer Legend Entertainment, publisher GT Interactive (1999). **Red Eagle Games**
  (affiliate of iwot productions) holds the video-game rights; Nightdive/GOG re-released it
  2022-04-06 "with permission from Red Eagle Games"; GOG page: "Distributed under license
  from Red Eagle Games", also lists Atari. — VERIFIED
  (<https://en.wikipedia.org/wiki/The_Wheel_of_Time_(video_game)>, <https://www.gog.com/en/game/the_wheel_of_time>).
- GOG User Agreement §11.1(c): no reverse engineering/decompiling/derivative works without
  GOG permission "unless you're allowed … by the law in your country"; §11.1(e) mentions
  "mods" (scope not fully readable). Mirror: <https://tostracker.app/document/gog/version/1516>. — VERIFIED (mirror).
- No official statement on WoT mods; original 1999 EULA not found. — UNKNOWN.

## Sources

<https://github.com/EliotVU/Unreal-Library> · <https://feed.nuget.org/packages/Eliot.UELib> ·
<https://github.com/ue-explorer/ue-explorer> · <https://www.gildor.org/projects/umodel/compat> ·
<https://www.gildor.org/projects/umodel/readme> · <https://www.gildor.org/smf/index.php?topic=10.0> ·
<https://unrealarchive.org/wikis/unreal-wiki/Legacy:Package_File_Format.html> ·
<https://unrealarchive.org/wikis/unreal-wiki/Legacy:Package_File_Format/Data_Details.html> ·
<https://unrealarchive.org/wikis/unreal-wiki/UE1:UnrealEd_1.html> ·
<https://unrealarchive.org/wikis/unreal-wiki/Legacy:UTX-Viewer.html> ·
<https://unrealarchive.org/wikis/unreal-wiki/UTPT.html> ·
<https://unrealarchive.org/wikis/unreal-wiki/Legacy:Role.html> ·
<https://unrealarchive.org/wikis/unreal-wiki/Legacy:Introduction_To_Replication.html> ·
<https://www.oldunreal.com/phpBB3/viewtopic.php?p=100048> ·
<https://en.wikipedia.org/wiki/The_Wheel_of_Time_(video_game)> · <https://www.gog.com/en/game/the_wheel_of_time> ·
<https://www.gamepressure.com/download.asp?ID=76979> ·
<https://www.gamepressure.com/games/the-wheel-of-time/mods-trainers/zc14c4> ·
<https://www.gamepressure.com/download/the-wheel-of-time-directx11-renderer-v162-mod/zf12cc6> ·
<https://333networks.com/instructions/wot> · <https://kentie.net/article/d3d10drv/> ·
<https://www.cwdohnal.com/utglr/> ·
<https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/introduction/intro-compatibility.html> ·
<https://github.com/onnoj/DeusExEchelonRenderer/blob/main/README.md> · <https://gitlab.com/mmdanggg2/d3d9drvrtx> ·
<https://coregamers.com/walkthrough/the-wheel-of-time> · <https://tostracker.app/document/gog/version/1516>.
Snippet-only (fetch refused): VOGONS p=393425, 610421, 1189266, 1312767; FilePlanet WoT v333 and WOTgreal; PCGamingWiki 333b.
