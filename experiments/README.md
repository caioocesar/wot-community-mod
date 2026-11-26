# Experiments

Milestone 3 (2026-10-14): `M3-retexturing/RESULTS.md` and `README.md` — source-guided
Real-ESRGAN, local reference-conditioned FLUX.2 klein and procedural microdetail; same-camera
actual-floor/tiling/mip/performance evidence. Technical experiments executed; artistic
acceptance pending (A2/B owner review; B2 rejected). No proprietary images in Git.

Milestone 2 (2026-10-14): `M2-renderer/RESULTS.md` (WoTD3D11Drv: correctness vs D3DDrv/SoftDrv,
HD mip probe, HD texture overrides, performance; scenes in `packages/WoTModM2/`),
`M2-coop/RESULTS.md` (combat reliability, circle rules, three new weaves, night prototype),
`RTX-Remix-ComfyUI/RESULTS.md` (local PBR material prototype; research in `docs/research/`).

Milestone 1 (2026-10-13): `B-hd-textures/RESULTS.md` (HD textures, OpenGL shim, own render
device probe, B3 retexture), `M1A-coop/RESULTS.md` (co-op survival prototype), `A-nvidia/`
(Smooth Motion test profile, awaiting the owner). The Milestone 0.5 plan follows.

# Milestone 0.5 — controlled proof-of-concept plan

Status (2026-10-13): **EXECUTED** — working copy approved, created and verified (276/276 SHA-256).
B0, A, C, D, E executed with in-game evidence; F blocked at acquisition. See
`docs/MILESTONE_0_5_RESULTS.md` and each `experiments/<X>/RESULTS.md`. Results are recorded per experiment in
`experiments/<letter>-<name>/RESULTS.md` with the label EXECUTED-PASS / EXECUTED-FAIL /
BLOCKED; static analysis never counts as a pass.

## 1. Isolated working copy (approved and created 2026-10-13)

| Item | Proposal |
|---|---|
| Source | `<game-dir>` — read only |
| Destination | `<cache>\workcopy\WheelOfTime\` (outside Git, on E:) |
| What is copied | The whole install **except** `__support\`, `unins000.*`, `goggame-*`, `goglog.ini` (store/uninstaller files) — i.e. `System\`, `Maps\`, `Textures\`, `Sounds\`, `Music\`, `Movies\`, `Help\`, `Save\` ≈ 1.1 GB. `Movies\` can be skipped to save 572 MB if intro videos are not needed (to be confirmed: UNKNOWN whether the game tolerates their absence) |
| How | `robocopy "<game-dir>" "E:\…\workcopy\WheelOfTime" /E /COPY:DAT /XD __support /XF unins000.* goggame-* goglog.ini /R:0` — robocopy only reads the source |
| Verification | `wotaudit inventory` on both trees; every SHA-256 must match (script to be added: `wotaudit verify-copy`) |
| Isolation | Experiments only ever start `WoT.exe`/`UCC.exe`/`WoTEd.exe` from the copy's `System\`. The copy's `WoT.ini` `Paths=` are relative (`..\Maps\*.wot` etc.), so it loads its own files — VERIFIED from `WoT.ini`. The GOG registry key `HKLM\Software\Unreal Technology\Installed Apps\Wheel of Time\Folder` still points at `D:`; whether any binary reads it is UNKNOWN → check `WoT.log` "Base directory" line on first launch of the copy |
| Reversibility | Each experiment works on a fresh copy or restores files from the verified original via the inventory hashes |
| Owner actions | Approve the copy; approve Windows Firewall prompts for Experiment C; play-test visual checks or allow screenshot automation |

## 2. Experiments, in priority order

| # | Experiment | Why this order | Automatable? |
|---|---|---|---|
| B0 | **Toolchain probe**: does the copy's `UCC.exe` run headless (`ucc help`, `ucc make` on an empty original package)? | Gates B, C, D, E — everything that is "new UnrealScript" | Yes (headless; logs to the copy) |
| A | **Texture replacement** with an original test texture (checkerboard + text drawn by us): new `.utx`, applied via a tiny mod actor or a copied map; measure accepted formats (P8 vs RGBA8) and max size (512/1024/2048) per renderer (GOG D3D, nGlide, DX11 renderer) | Independent of script compile if done via WoTEd; answers the HD-texture question | Partly (needs in-game screenshot) |
| B | **Custom weave**: `MyWeaveTest extends AngrealInventory` + projectile extending `AngrealProjectile` in a new package; check casting, VFX, damage, charges | Proves script extensibility | Compile: yes. Gameplay: needs play-test or a scripted bot/console exec |
| C | **Multiplayer**: listen server on `Arena_05` + one client (second instance on the same PC or LAN), using `?Listen`; check join, map load, movement, angreal use, replication of the new weave | Gates co-op | Needs two instances + firewall approval |
| D | **Enemy waves**: a `GameInfo` subclass that spawns `Minion`/`TrollocWeak` at navigation points every N seconds during a networked session | Gates the survival mode | After C |
| E | **Linked channeling** design → prototype only if B and C pass | Depends on replication + script extensibility | After B, C |

Also in scope once B0 passes: test the darknovismc DX11 renderer (after a Microsoft Defender
scan of the download; never committed), and 333networks master-server config in the copy.

## 3. Stop criteria

- B0 fails (UCC cannot compile) → B/D/E become BLOCKED pending WoTEd-based compilation
  (WoTEd "Compile changed scripts") or a UELib-based route; record and stop.
- Any experiment that would need a change to `<game-dir>` → stop and report.
- Time box per experiment: 2 hours of agent time; a failed run is investigated once, not looped.
