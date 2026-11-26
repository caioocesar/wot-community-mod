# DLSS, Frame Generation and NVIDIA Smooth Motion — feasibility for Wheel of Time (2026-10-13)

Sources and per-claim labels: `notes/nvidia-technologies-research.md` (NVIDIA pages, Streamline
docs and licence, press marked as secondary). Hardware here: RTX 5060 Ti, driver 617.42
(`NVIDIA_TECHNOLOGIES.md`).

## Five different things (not interchangeable)

| Kind | What it needs from the game | Example | Reachable for WoT now? |
|---|---|---|---|
| 1. Native DLSS (SR/DLAA/RR, FG/MFG) | depth, motion vectors, camera matrices, sub-pixel jitter, exposure, reset flags; FG also HUD-less colour + UI buffer + Reflex, **D3D12 only** | Streamline integration in a renderer | **No** — only inside our own render device |
| 2. Driver-level frame generation | nothing (works on the presented image) | **NVIDIA Smooth Motion**, Lossless Scaling | **Possibly** — dgVoodoo D3D11/12 output is a supported API; untested |
| 3. Generic spatial upscaling | nothing | NIS, FSR 1 | not useful: the game is CPU/engine-bound and already renders natively up to 4K (F) |
| 4. Temporal reconstruction | depth + motion vectors + jitter | DLSS-SR, FSR 2+, TAA | **No** without our own renderer |
| 5. External post-processing | colour (+ depth if exposed) | ReShade on dgVoodoo | possible later; not evaluated (depth access through dgVoodoo is UNKNOWN) |

## Requirements of native DLSS (Streamline 2.14.1, VERIFIED from NVIDIA docs)

| Input | DLSS-SR | DLSS-FG | UE1 / WoT status |
|---|---|---|---|
| Graphics API | D3D11, D3D12, Vulkan | **D3D12 or Vulkan** (D3D12 required for FG per Streamline) | D3DDrv is D3D7; our planned renderer: D3D11 (D3D12 possible later) |
| Depth buffer | required | required | exists in the GPU only inside our renderer |
| Motion vectors | required | required | **none in UE1**: BSP and actors are re-submitted every frame; must be generated (camera motion for static BSP from previous/current `FSceneNode` matrices; per-actor previous transforms) |
| Camera matrices | — (jitter needed) | required, without jitter | available as `FSceneNode` coords inside a render device |
| Sub-pixel jitter + mip bias | required | — | renderer-side projection jitter; texture LOD bias |
| Exposure | optional (auto) | — | fixed (LDR game) |
| HUD composition | render HUD after upscale | **HUD-less colour + UI buffer** | UE1 draws HUD/canvas through the same device calls (`DrawTile` after the world) — separable in our renderer |
| Synchronisation / pacing | — | **Reflex markers mandatory**, HW scheduling on (it is on here) | engine has no frame pacing; the game must also stay **≤ 200 real fps** (engine speed bug, F) |

**Does DLSS make sense here?** For performance, no: the original game reaches 330–570 real fps
and must be *capped* (F). For image quality, **DLAA** (DLSS at native resolution) would be the
best anti-aliasing for a future D3D11 renderer — a nice-to-have once the renderer exists.
Frame Generation adds smoothness the game does not need and requires D3D12 + Reflex: not
recommended.

Licensing (VERIFIED, licence text): Streamline source is MIT; DLSS binaries are under the NVIDIA
RTX SDK licence — ship only NVIDIA-signed production DLLs inside the mod (never stand-alone),
attribution/marks per the RTX supplement, no implied endorsement, DLSS files never placed under an
open-source licence. Whether the "notify before commercial release" clause matters for a free mod
is UNKNOWN (likely not).

Not done in this phase (as instructed): no custom DLSS renderer was implemented.

## A2 — NVIDIA Smooth Motion with WoT → dgVoodoo2 → D3D11

| Question | Answer | Label |
|---|---|---|
| Supported GPU | RTX 50 (this machine) and RTX 40 | VERIFIED (NVIDIA) |
| Supported APIs | DX11, DX12, Vulkan → dgVoodoo's D3D11 output qualifies on paper | VERIFIED (APIs) / UNKNOWN (dgVoodoo in practice) |
| Does the driver recognise the game? | Not checked: it requires opening the NVIDIA App / driver profiles (owner action). `WoT.exe` from the working copy is a new path; a profile may have to be added manually | UNKNOWN |
| Enable mechanism | NVIDIA App → Graphics → Program settings → add `<cache>\workcopy\System\WoT.exe` → Driver settings → **Smooth Motion = On**. Per program; no global switch documented | VERIFIED (procedure) |
| Effect on simulation timing | none: frames are interpolated at presentation; engine ticks/DeltaTime unchanged. The FPS limiter **stays** (it is in dgVoodoo, before the driver) | VERIFIED (NVIDIA wording) / LIKELY (Windows) |
| Real vs generated frames | game-rendered frames = engine frame counter (our `FGame` perf lines, ~60); displayed frames = PresentMon/FrameView or the NVIDIA overlay (~120 if SM works). Our logs only count real frames | method defined |
| HUD and weave VFX | expect ghosting on HUD text/crosshair and fast particles (documented SM limitation) | LIKELY |
| Multiplayer | unaffected in principle (client-side presentation only) | LIKELY |
| Works on the invisible test desktop? | **no** — interpolation needs a visible, presented swap chain | — |

**Status: AWAITING OWNER ACTION** (driver per-program setting + a visible run). Prepared:

```powershell
$env:PYTHONPATH = "tools"
python -m wotlab profile apply experiments/A-nvidia/profiles/dgv-d3d11-fps60-smoothmotion.json
# owner: enable Smooth Motion for ...\workcopy\System\WoT.exe in the NVIDIA App, then:
python -m wotlab --visible run --label a2-smoothmotion -- "Arena_05?Game=WoTModF.FGame?ExitAfter=24?FixedView=1" -nosound
```

The profile caps the game at **60 real fps** (dgVoodoo `FPSLimit=60`) so interpolation can
present ~120 on the 120 Hz display while the game speed stays correct. Baseline without Smooth
Motion (hidden desktop, evidence `*-a2-fps60-baseline`): **59 real fps, game speed 1.04**.
Acceptance: displayed ≈ 2× real fps (NVIDIA overlay or FrameView), game speed still ≈ 1.0, HUD and
weave effects inspected on screenshots, then one MP client run. Do not raise the cap above 200.
Rollback: switch Smooth Motion off for that program; `wotlab profile apply` any other profile.
