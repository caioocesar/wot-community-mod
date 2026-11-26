# Roadmap

Ordered by what unblocks the most. Each milestone ends with `docs/STATUS.md`,
`docs/HANDOFF.md` and `docs/DECISIONS.md` updated.

## Milestone 0 — Bootstrap & read-only feasibility audit — DONE (2026-10-13)

Private repo, read-only tooling, inventory, engine/tool research, gameplay architecture,
Shadar Logoth and graphics feasibility, PoC plan.

## Milestone 0.5 — Controlled proof of concept — DONE (2026-10-13)

B0, A, C, D, E executed and passed with in-game evidence; F executed for the original D3D and
dgVoodoo2 D3D11/D3D12 (darknovismc DX11 blocked at acquisition). See `docs/MILESTONE_0_5_RESULTS.md`.

## Milestone 1 — Graphics research + Milestone 1A co-op survival — DONE as prototype (2026-10-13)

- **1A gameplay** (`mod/WoTCoop`, `experiments/M1A-coop/RESULTS.md`): cooperative survival game
  type on `Arena_05` (≤ 4 players, progressive server-spawned waves, wave completion, respite,
  revive, victory/defeat, wave HUD), saidin/saidar channeling with the five Powers as
  tendencies, two-player (up to 13) circles with consent, shared casting and dissolution rules.
  Validated on loopback (dedicated + listen, 4 clients). Not validated between machines.
- **Graphics research** (`docs/research/NVIDIA_TECHNOLOGIES.md` and siblings,
  `docs/audits/HD_TEXTURE_SUPPORT.md`): 256 cap root cause found; own render device loads and
  receives 2048 px textures; OpenGL shim reaches 1024 (visually rejected); RTX Remix blocked for
  the original renderer; Smooth Motion awaiting an owner test.

## Milestone 2 — D3D11 renderer, co-op iteration, AI material research — DONE per track (2026-10-14)

- **Track A (renderer) — done for A1/A2, A3 one improvement**: `WoTD3D11Drv` (dpJudas D3D11Drv fork,
  `WOT` configuration) matches the original D3DDrv on fixed cameras, renders 2048×2048 at mip0,
  loads true-colour `HDTextures` overrides, stable on 66 MP client runs (loopback). Open: Mashadar
  not observed, Bloom/HDR/MSAA unvalidated, fullscreen/alt-tab untested.
- **Track B (co-op) — B1/B2/B3 done, B4 prototype**: LOS aiming, real damage logging, explicit
  respawn rule, circle range/re-link/expiry/hand-over/backlash, Earth Shockwave / Water Bind / Air
  Shield validated on real enemies; night = darkening only. Loopback only.
- **Track C (AI materials) — research and prototype done, not art**: Remix 1.6 unreleased until
  2026-10-23; Remix ComfyUI nodes need a separate install; local FLUX.2 klein → PBR maps → Blender →
  in-game base colour works, candidate rejected on review.

## Milestone 3 — source-guided AI retexturing experiments (2026-10-14)

Owner selected one private Shadar Logoth material as the implementation/visual-validation
scope. Three methods and five HD trials ran; actual-floor same-camera screenshots, tiling,
mip selection, GPU/render/load measurements, 1440p and short memory observations recorded.
**Technical experiments executed; artistic acceptance PENDING**, with no production-quality
success claimed. A2/B submitted for review; native-2048 B2 rejected. No batch pack or PBR
work. See `experiments/M3-retexturing/RESULTS.md` and its reproduction README.

## Milestone 3.1 — artistic reconstruction of the same surface (2026-10-15)

Stage A structure guidance, region-masked native-2048 diffusion, frequency-limited detail
integration, per-region colour, seam-safe offset passes; three distinct candidates (C1/C2/C3)
on six identical in-game cameras plus unlit panels at 1080p/1440p, mip proof, loader
speed-up, local review gallery. **Technical milestone complete; artistic acceptance REJECTED
by agent review (owner may overrule).** See `experiments/M3.1-retexturing/RESULTS.md`.

Next gate (owner decision): either renderer relief lighting from a reviewed height/normal map
for this one surface, or a re-authored per-stone material layer from an approved CC0 source —
still one surface, no mass retexturing. The following earlier proposals remain separate
future work, not implied authorization from this milestone.

## Milestone 3.2 — normal mapping + scan-guided retexturing (2026-10-15)

Optional material descriptors and tangent-space normal mapping in WoTD3D11Drv (BSP), relief
lighting that preserves the baked lightmaps (direction from the level's lights), CC0-scan
reconstruction of the same surface (C1/C2/C3), neutral-light and real-light captures at
1080p/1440p, a non-destructive ridge UV remap. **Tracks A/B/C complete; candidates submitted for
owner approval.** See `experiments/M3.2-materials/RESULTS.md`.

Next gate (owner): approve or reject C2 (+ improved lighting, + ridge remap). If approved:
make the fill light a real option that also reaches meshes, per-facet light lists, compressed
maps, then ONE more representative surface with the same pipeline. Still no mass retexturing,
no PBR rewrite, no RTX Remix.

## Milestone 3.3 — renderer scalability, unified lighting, One Power visuals (2026-10-15)

Scalable material path (light selection per facet + static-light cache, 128 materials,
background loading, baked BC7/BC5 DDS cache, profiling), optional moonlight with GPU shadow maps
on world and characters (off by default), mesh normal-map prototype, saidin/saidar auras and the
Air Shield visual in the co-op mod, front-end menu feasibility prototype, multiplayer regression.
See `experiments/M3.3-renderer/RESULTS.md`. Artistic approval of the lighting and the VFX:
**pending owner review**.

## Milestone 4 - complete co-op experience, One Power VFX, visual remaster (2026-10-16)

Graphical HUD and first-person One Power feedback (owner verdict on M3.3), weave and circle VFX,
co-op front end (host/join/source), four-player lobby, results with retry/lobby, party-size and
difficulty scaling, Mashadar in the last wave, perceptible moonlight with a live F7/F8 comparison,
the courtyard remaster set, borderless fullscreen, co-op launch profile. See
`experiments/M4-coop/RESULTS.md`. Artistic acceptance of HUD, VFX, lighting and remaster:
**pending owner review**.

## Milestone 4.1 - player experience and co-op polish (2026-10-20) - review checkpoint

Fire Stream and Spirit Ward, refused-cast and exhaustion feedback, lobby explanations, solo balance,
renderer night mist driven per wave, frame spikes explained (test screenshots), MP regression on the new
build, captures in AssetPipeline's dashboard as an external gallery. See
`experiments/M4.1-coop/RESULTS.md`. Everything visual: **pending the owner's play session**.

## Milestones 4.2-4.4 - Light Orb, dynamic spell lighting, AO, shadows, atmosphere, route remaster (2026-10-21) - review checkpoint

Light Orb weave and per-pixel spell lights with omnidirectional shadows (M4.2), GTAO-style ambient
occlusion, character moon shadows, ground mist, ambience, SSGI assessed (M4.3), the route the waves
use remastered, MP regression and performance on the final build (M4.4). See
`experiments/M4.4-remaster/RESULTS.md`. Everything visual: **pending the owner's play session**.

## Milestone 4.5 - lighting stability, original ter'angreal, Source consequences, AssetPipeline VFX (2026-10-22) - review checkpoint

After the owner's M4.4 play session: the camera-dependent lighting fixed at its two causes (sky-node
constants, half-float AO depth), the game's own ter'angreal usable from a separate panel, holding the
Source matters (links, magical detection by Fades), Fireball v005 and Arcane Weaving v004 from
AssetPipeline drawn by WoTD3D11Drv, Cooperative Survival second in the main menu, two more route
materials. See `experiments/M4.5/RESULTS.md`. Everything visual: **pending the owner's play session**.

## Milestone 4.6 - mouse in every menu, Light Orb globe, the weaves re-woven from AssetPipeline strands (2026-10-22) - review checkpoint

After the owner's M4.5 play session (lighting, menu, HUD approved in direction; effects not noticed; orb with rays;
mouse wanted): a mouse layer for the original and co-op menus; the Light Orb as a clean globe with a little more
light; GPU woven strands in WoTD3D11Drv fed by a new AssetPipeline export (`assetpipeline.strand_set/1`) and every
weave re-woven with its own shape; soft particles; the east quarter. See `experiments/M4.6/RESULTS.md`. Everything
visual: **pending the owner's play session** (`docs/reviews/M4.6_OWNER_REVIEW.md`).

## Milestone 4.6.1 - corrections from the owner's M4.6 playtest (2026-10-23) - review checkpoint

Owner: mouse approved; orb too transparent; weaves strange in first person; no way to reach third person. Opaque globe impostor;
two-handed gestures (AssetPipeline strand generation v002) at a first-person focus, nothing across the camera; V shoulder camera
with a Controls screen; two renderer bugs fixed (AO below black, clients drawing no strands). `experiments/M4.6.1/RESULTS.md`.

## Milestone 4.7 - glow, distortion, MSAA soft particles, elemental gestures, the courtyard (2026-10-23) - review checkpoint

Local glow and distortion for the One Power only; soft particles with MSAA; element shaping in the gestures (generator v3);
the courtyard of Aridhol dressed client-side (modest); first-spawn stall removed; Myrddraal navigation rules.
`experiments/M4.7/RESULTS.md`.

## Milestone 4.7.1 - organic weaving, real fire, the Fireball, hit reactions (2026-10-23) - review checkpoint

The owner's M4.7 playtest answered: organic silk-like threads from AssetPipeline generator v4 (bundles + filaments expanded in the
vertex shader, saidin/saidar profiles), the Fire Stream rebuilt as ray-marched flame volumes, the Fireball (tap; hold = stream),
mass-scaled knockback and stagger with recovery immunity, the loose dots and 8-bit motes gone in the new look, GPU timing of the
effects pass. `experiments/M4.7.1/RESULTS.md`.

## Milestone 4.7.2 - multiplayer chat and slash commands (2026-10-23) - review checkpoint

A translucent chat with history, completion and scroll; server-validated delivery; an explicit command registry with no console
execution. `experiments/M4.7.2/RESULTS.md`.

## Milestone 4.7.3 - Balefire / Fogo Devastador (2026-10-23) - review checkpoint

A command-only sustained beam of white liquid fire that unmakes ordinary Shadowspawn (bosses burnt, Mashadar immune), drains
Power until it ends, server-authoritative and replicated to every client. `experiments/M4.7.3/RESULTS.md`.

## Milestone 4.8 - Cooperative Survival 2.0 (2026-10-24) - review checkpoint

Done: `experiments/M4.8/RESULTS.md`. Next: M4.9 (`docs/research/WORLD_REMASTER_M49_PLAN.md`).

Original scope:

Wave Director (seeded archetypes: Standard, Flanking, Elite, Siege/Defend the Seal, Darkness, Survival Timer, Purification,
Mashadar), budgeted compositions and sector spawning, objectives, in-run upgrades (data rows with caps), ter'angreal rewards, the
HUD for all of it, balance for one to four players, MP regression. Then M4.9 - world remaster (sky, mountains, materials, one
complete area).

## Later - from the M4.6.1/M4.7 proposal (still open)

1. Real two-machine LAN test; native fullscreen only if a safe fix is found (borderless F12 stays the supported path).
2. Camera on the real desktop with the owner (sensitivity, smoothing defaults); third-person animation alignment of the hands.

## Milestone 4.7 - original proposal (written after M4.6, superseded by the sections above)

1. The owner's M4.6 verdicts first: are the weaves noticed in play now? Iterate the strand sets (v002 in
   AssetPipeline) on what is rejected - thickness, brightness, timing - not a new system.
2. Mouse on the real desktop: cursor visibility, Alt+Tab, 125 % DPI with the owner; fix whatever shows.
3. Screen-space distortion for Air Lance / Fire heat / Shockwave (mid-frame scene-colour copy at the strand pass).
4. A localized glow pass for the strands only (half-resolution blur of the strand layer) if the owner wants more
   bloom than the ribbon halo gives - the global upstream bloom stays off.
5. Environment: lighting composition of a dark quarter (lamps, moonlit openings) rather than more texture sets -
   the measurements show the texture sets alone are hard to notice at gameplay distance.
6. Real two-machine LAN test; per-item effects for the ter'angreal panel.

## Milestone 5 - proposal (after the owner's review of M4.5)

0. The owner's M4.5 verdicts first (lighting in play, effects new vs classic, item panel, detection).
   Then, if the effects are kept: soft-particle depth fade and a ribbon/strand renderer for the weaves
   (needs AssetPipeline polyline exports), per-item effects for the ter'angreal panel feedback.

1. Fix what the owner's play session finds first (usability, readability, balance).
2. Real two-machine LAN test (host + join from the menu); Mashadar and effects seen by clients;
   then decide Internet play (port forwarding guide only; no matchmaking service).
3. Remaster: extend the scan-guided set from the courtyard to the routes the waves use (one route
   at a time, gameplay-distance review), mesh normal maps for Trollocs/Myrddraal if approved.
4. Gameplay depth: balance pass of the seven weaves with recorded owner sessions; polish of the four
   M4 weaves after the owner's verdict; Mashadar warning and visibility verified on network clients.
5. Mouse support in the co-op menus verified (or a UWindow-based screen if the HUD cursor is
   not available in menus). - Done in M4.6 (CoopConsole, every menu); real-desktop check pending.

## Other proposed tracks

1. **Real network + polish of what exists** (priority): two-machine LAN/Internet test with
   WoTD3D11Drv clients, late join, netspeed defaults, fullscreen/alt-tab, Mashadar trigger and
   check, HUD/glow screenshot review, balance pass of the three weaves.
2. **Renderer colour-grade hook** (small, justified by B4): per-channel grade driven by a replicated
   value or a console command, so dawn/fog/Mashadar mist read correctly; validate Bloom/MSAA.
3. **One style-preserving HD surface** (after owner-approved downloads): separate ComfyUI + PBRify,
   generation from one private original Shadar Logoth texture, seam inpainting, style gate,
   same-camera in-game comparison, owner approval — not mass retexturing.
4. Later: normal-map "detail lighting" in the renderer (needs approved PBR art first); D3D9/Remix
   device experiment only if Remix 1.6 notes improve bridge API coverage.

## Later — optional tracks

- NVIDIA Smooth Motion (owner test, `docs/research/DLSS_FRAME_GENERATION.md`).
- DLAA/DLSS-SR inside our renderer (Streamline, D3D11) — image quality, not performance.
- RTX Remix through a dedicated D3D9 render device (`docs/research/RTX_REMIX_FEASIBILITY.md`).

## Cross-cutting

- Legal review before anything is shared beyond the owner (`docs/LEGAL_CONSIDERATIONS.md`).
- Master-server revival via 333networks (test in the working copy).
- Deeper tooling only when needed: class default properties reader; UELib for bytecode/meshes.
