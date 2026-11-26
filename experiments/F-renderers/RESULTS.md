# F — Renderers: original D3D, dgVoodoo2 D3D11/D3D12, darknovismc DX11 (2026-10-13)

Status: **EXECUTED** for the original D3D, SoftDrv and dgVoodoo2 (D3D11 + D3D12), with
real runs, logs, screenshots and frame statistics. **darknovismc DX11: BLOCKED (acquisition)** —
no automated download is possible without defeating anti-bot protection, which was not attempted.

All runs: working copy only, `wotlab profile apply <spec>` + `wotlab run`/`mp`; invisible desktop
unless marked *visible* (owner granted 10 minutes of the real monitor; ~2.5 min used).
Benchmark scene: `WoTModF.FGame` on `Arena_05` with `?FixedView=1` (same camera every run),
weave duel (`WoTModE`), 3 screenshots, per-second frame stats; texture limits: `WoTModA.AGame`
with mip-probe colours (mip0 red … mip3 yellow).

## 1. Sources and vetting

### dgVoodoo2 — accepted for testing

| Check | Result |
|---|---|
| Origin | Official GitHub releases of the author `dege-diosg` — <https://github.com/dege-diosg/dgVoodoo2/releases/tag/v2.87.5> (2026-09-15) |
| Version | v2.87.5 ("Hopefully an AV-undetected version"; previous build was flagged by Defender per the author) |
| SHA-256 | `5ffde6927f7355ca3fdd5d785b581256a8e6539fa13e395a891ade6ba1040850` — matches GitHub's published asset digest |
| Defender | `MpCmdRun -Scan -ScanType 3` on the zip and the extracted tree: no threats (engine 4.18.26080.4, signatures 1.459.691.0, real-time protection on) |
| Signature | Not Authenticode-signed (no file in the package is signed) |
| Static inspection (`wotaudit.pe`) | `MS/x86/DDraw.dll`, `D3DImm.dll`: x86, linked 2026-09-14, almost no static imports (packed; APIs resolved at runtime — limits static analysis, consistent with the AV history). No network/injection/persistence imports. `dgVoodooCpl.exe` (not executed): only `ShellExecuteW` flagged |
| Used files | `MS/x86/DDraw.dll` → `System/ddraw.dll`, `MS/x86/D3DImm.dll`, `dgVoodoo.conf` (copy only) |

### darknovismc D3D11Drv v1.6.2 — BLOCKED

| Source | Result |
|---|---|
| GamePressure (<https://www.gamepressure.com/download/the-wheel-of-time-directx11-renderer-v162-mod/zf12cc6>) | Download is a JavaScript-driven form. Plain POSTs return HTML; a headless Chrome run (`scripts/browser_fetch.cjs`, playwright-core 1.55.0) clicked the button but the page never issued the download request (only ad/analytics traffic) — the site does not serve automated sessions. No further circumvention attempted |
| ModDB (author's official channel per OldUnreal's README: "Darknovismc's D3D11Drv (available on moddb)") | HTTP 403 bot protection for automated clients |
| PCGamingWiki files | HTTP 403 bot protection |
| GitHub | No source or official mirror; only a third-party launcher bundling the DLL (unacceptable provenance) |
| Licence / checksum / signature | None published |

Unblock path: the owner downloads the archive from ModDB/GamePressure in a normal browser into
`<cache>\downloads\dx11-v162\`; vetting (hash, Defender, signature,
`wotaudit.pe` imports vs WoT's `Core.dll`/`Engine.dll`/`Render.dll`) and hidden tests then run
automatically. Note: GamePressure instructs WoT users to use the **Rune** build of
`d3d11drv.dll` — compatibility with WoT's 225-era engine interface is LIKELY partial at best.

## 2. Comparison matrix (measured)

Real fps = frames ÷ wall-clock seconds (`LevelInfo` real time). "Speed" = game seconds per real
second (1.00 = correct game speed).

| Renderer / profile | Starts hidden | Starts visible | Real fps (no limit) | Speed (no limit) | With FPS limit 120 | Texture cap (mip probe) | Max res tested | MP client | Notes |
|---|---|---|---|---|---|---|---|---|---|
| SoftDrv (software) | yes | yes | 220 | 1.21 | n/a (no limiter) | **none — 2048 mip0** | 1024×768 | yes (C, D, E) | CPU-only, no filtering, 16-bit look |
| D3DDrv + GOG DX1-7 wrapper (original) | **no** (hangs: fullscreen-only/exclusive mode) | yes (`dxcfg display=windowed`) | 337 | 1.71 | no limiter in the GOG wrapper (VSync untested) | **256×256** | 1024×768 | UNKNOWN (not run as client) | baseline |
| D3DDrv + dgVoodoo2 → D3D11 (`internal3D`, app fullscreen) | no (same reason) | yes | 409 | 2.05 | — | — | 1024×768 | — | |
| D3DDrv + dgVoodoo2 → D3D12 (`internal3D`, app fullscreen) | no | yes | 567 | 3.01 | — | — | 1024×768 | — | |
| D3DDrv + dgVoodoo2 → **D3D11**, emulated GeForce Ti 4800, windowed | **yes** | yes | 329 | 1.66 | **119 fps, speed 1.00** | **256×256** | **3840×2160** (also 1920×1080, 2560×1440) at the 120 cap | **yes** | AF 16× observed, MSAA 8× observed (subtle); dynamic lights, particles, decals render |
| D3DDrv + dgVoodoo2 → **D3D12**, emulated GeForce Ti 4800, windowed | **yes** | — | 417 | 2.09 | **119 fps, speed 1.04** | **256×256** | 1024×768 | **yes** | |
| darknovismc D3D11Drv | — | — | — | — | — | — | — | — | **BLOCKED** (acquisition) |
| OpenGlDrv | crash `0xC0000005` (A) | — | — | — | — | — | — | — | unusable |
| GlideDrv + nGlide | starts (A) | — | — | — | — | UNKNOWN (sprites not drawn) | — | — | |

Frametime: with the 120 fps limit the per-second maximum frame time was 41–48 ms with 3–4 frames
> 33 ms per 24-s run (1080p/1440p/4K: max 108/135/273 ms) — LIKELY the three `shot` framebuffer
readbacks of each run (spikes grow with resolution); otherwise frames were steady at ~8.3 ms.

## 3. Key findings

1. **Game-speed bug above 200 fps (VERIFIED)**. The engine advances a fixed 5 ms of game time per
   frame when the real frame rate exceeds 200 fps; the game then runs proportionally too fast
   (1.21× software, 1.71× GOG D3D, up to 3.01× dgVoodoo D3D12). `TimeDilation` and `GameSpeed`
   are 1.0. A frame limiter ≤ 200 fps restores correct speed (dgVoodoo `FPSLimit=120` → 1.00).
   Any shipped configuration must cap the frame rate.
2. **The 256×256 texture cap is in WoT's `D3DDrv.dll` (VERIFIED)**: identical under the GOG
   wrapper, dgVoodoo D3D11 and D3D12, although dgVoodoo advertises 1 GB VRAM and DXT support.
   No D3D7 wrapper can lift it; HD textures need a different render device (darknovismc DX11 or a
   new renderer) — the software renderer proves the engine core handles 2048×2048.
3. **Headless hardware rendering**: D3DDrv's exclusive fullscreen mode cannot start on a
   non-input desktop; with dgVoodoo emulating a windowed-capable card (GeForce Ti 4800) and the
   game in windowed mode, D3D11/D3D12 run fully on the invisible desktop — automated graphics
   tests no longer need the owner's monitor.
4. **High resolutions work** through the game's own viewport setting: 1920×1080, 2560×1440 and
   3840×2160 render natively (screenshots at those sizes) at the 120 fps cap under dgVoodoo D3D11.
   (The GOG/original path was only tested at 1024×768; its config ships 1920×1080 fullscreen.)

## 4. Visual features — documented vs observed

| Feature | darknovismc DX11 | dgVoodoo2 (D3D11/12) | Original D3DDrv |
|---|---|---|---|
| HD textures (> 256 px) | documented (via own renderer) — not observed (blocked) | **no** — cap observed (256) | **no** — cap observed |
| Anisotropic filtering | — | **observed** (16×, far floor stays sharp) | app-driven bilinear |
| Antialiasing | — | **observed** (8× MSAA, subtle; +42 % edge-blend pixels) | none |
| Ambient occlusion (ASSAO) | documented | not offered | no |
| Normal mapping | not documented | no | no |
| Parallax occlusion mapping | documented | no | no |
| Bloom | not documented | no | no |
| HDR | documented | no | no |
| Shadows (dynamic) | not documented | no (lightmaps only) | no |
| Screen-space reflections, tessellation | documented | no | no |
| Post-processing | documented (AO/SSR/HDR) | scaling/colour only | no |
| Dynamic lights, coronas, particles, decals | — | **observed** (weave impact) | observed (A/E) |

## 5. Recommendation

**dgVoodoo2 v2.87.5 → Direct3D 11** (`dgv-d3d11-fps120` profile family: emulated GeForce Ti 4800,
windowed-capable, `FPSLimit` ≤ 200 — e.g. 120 or the display's refresh rate — 16× AF, MSAA 8×).

- Best balance measured: correct game speed with the limiter, stable, native 1080p–4K, AF/MSAA,
  works in multiplayer, works headless for automated testing, official source with verified hash.
- D3D12 works equally (higher uncapped fps) but brings no visible benefit for a capped D3D7 game;
  D3D11 is the more conservative output for player machines.
- It does **not** solve HD textures or modern effects (AO/HDR/POM): those require a new render
  device. Next step on that track: owner-downloaded darknovismc DX11 vetting, or evaluating a port
  of an open-source UE1 renderer (dpJudas' UT99VulkanDrv / Metallicafan212's ICBINDx11Drv target
  UT 469 and would need WoT's engine interface — native work, ADR-007).
