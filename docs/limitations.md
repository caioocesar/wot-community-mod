# Known limitations

Nothing here is hidden elsewhere: this is the honest list, drawn from the project's own results
documents ([STATUS.md](STATUS.md) and the `experiments/*/RESULTS.md` files).

## Product

* **No release, no installer, no packaged download.** Developer workflow only
  ([installation.md](installation.md)).
* **No art assets are distributed.** HUD and effect textures are generated procedurally at build time; HD
  texture overrides are experiments, none was accepted as production art.
* Requires a **legitimate copy of the game**, the GOG build 333 being the only one examined.

## Multiplayer

* Evidence is **loopback only** (dedicated or listen server plus up to 4 clients on one PC). LAN, internet,
  firewall behaviour and latency are UNKNOWN.
* Balance of Cooperative Survival 2.0 is recorded as **PARTIAL**
  ([experiments/M4.8/RESULTS.md](../experiments/M4.8/RESULTS.md)).

## Rendering

* **Visual quality is unreviewed.** The maintainer's verdicts exist for early milestones (some REJECTED, for
  example the first aura and moonlight, because they were imperceptible); the later glow, distortion, flame,
  strand and Balefire looks are marked `PENDING_OWNER_REVIEW` in the development log.
* **Borderless fullscreen** (`FullscreenMode=0`) was verified only on an invisible desktop. The original
  exclusive-fullscreen path crashed in WinDrv on the maintainer's machine with this renderer
  ([research/FULLSCREEN_COMPATIBILITY.md](research/FULLSCREEN_COMPATIBILITY.md)). Alt+Enter is disabled.
* The device must keep its frame cap at or below 200 fps; uncapped the engine's clock runs too fast.
* Engine ABI facts still unidentified: 16 extra bytes of WoT's `URenderDevice`; two `PolyFlags` bits (14 and 24) on
  meshes and tiles, ignored with no visible effect.
* Bloom, HDR and MSAA inherited from upstream were not validated as general features; MSAA is validated only
  with the soft-particle path. Normal mapping works on BSP surfaces for one test material; **meshes are a prototype**.
* No SSGI or ray tracing: assessed and deliberately not built (ADR-047). DLSS and RTX Remix are research only.

## Optional data that is not published

The strand sets and VFX flipbooks consumed by `wotlab strands` / `wotlab vfx` come from the maintainer's separate,
private AssetPipeline project. Their licensing review is still open, so they are **not** in this repository
(`integrations/` was left out on purpose). Without `WoTCoop.strands.bin` the renderer draws no woven strands and the
effects keep their sprites. The converters are included and tested against synthetic fixtures.

**Run without the optional data (2026-11-26, 2 runs).** Fresh isolated copy built from this repository, with
`WoTD3D11Drv` and the co-op profile but no `HDTextures` folder at all: dedicated server plus 4 loopback clients,
the Balefire / Fire scenario (`CoopTest=m473mp`). Server and clients logged **0 script errors** in both runs;
Balefire was cast, its beams were logged and enemies were unmade. The renderer logged `woven strands off` and drew
0 ribbons, while ray-marched flames and distortion were still drawn (they are renderer features, not data). Each
client logs one non-fatal warning, `Failed to load 'Texture WoTCoop.APFire_core00'`, for the missing flipbook frame.
In that scenario the fourth client disconnects on purpose, so it never receives the exit tick and is stopped by the
harness timeout; the other three exit with code 0. Not evaluated: how the result *looks* without the effects, and
performance (the numbers in this run are not comparable with the development log).

## Legal and provenance

* The "original work" status of the UnrealScript and native code rests on (a) the project's rule that recovered
  game script was never pasted into AI tooling, (b) the enforced `// Original work` header, and (c) a one-off local
  similarity scan of all 103 `.uc` files against the game's embedded script (24-token shingles): 65 hits in 6 files,
  all short idiomatic fragments such as a pawn-list loop or a `Killed` override signature. This is strong
  evidence, **not a legal opinion**. See [legal.md](legal.md).
* The repository names the game and uses terms from the book series (weaves, saidin, saidar, Balefire...). These
  belong to their owners; they are used only to describe how this fan project interoperates with the game.

## Tooling

* `native/build.py` hard-requires MSVC x86 and Epic's Unreal 226 headers from a third-party clone; there is no
  cross-platform build.
* The experiment harnesses under `experiments/` need the game, a GPU, and often ComfyUI or Blender; they are
  reference implementations of the validation runs and are not exercised by CI.
* CI cannot compile the native code or the mod because both need proprietary files.
