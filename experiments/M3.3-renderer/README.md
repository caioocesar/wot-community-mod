# M3.3 — renderer scalability, unified lighting, One Power visuals (private, local)

Results: [RESULTS.md](RESULTS.md). Designs: `docs/research/RENDERER_SCALABILITY.md`,
`UNIFIED_LIGHTING.md`, `ONE_POWER_VISUAL_IDENTITY.md`, `COOP_FRONTEND_FEASIBILITY.md`.
Only original code and docs live here; captures and measurements go to
`<cache>\private\m3_3\` and `...\evidence\`.

| File | Purpose |
|---|---|
| `common33.py` | paths, M3.2 harness reuse, image diff, perf-line parser |
| `capture33.py` | captures with the `WoTModM33` rig: cameras + frozen character models + One Power effects |
| `track_a33.py` | `regression`, `profile` (A1/A2), `loading` (A3), `stress` (A4) |
| `synthetic.py` | original synthetic 2048² normal/albedo fixtures for the stress test (+ DDS bake) |
| `track_b33.py` | `consistency` (B4 lighting), `meshnm` (B3 mesh normal-map prototype) |
| `track_c33.py` | `captures` (auras, Air Shield, controls), `colour` (measured effect colour) |
| `mp33.py` | multiplayer regression campaign (M2 scenarios, 4 loopback clients) + summary |
| `gallery33.py` | local review gallery `private\m3_3\review\index.html` |

## Reproduce (PowerShell)

```powershell
$env:PYTHONPATH = '<repo>\tools'
python native/build.py wotd3d11drv
python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json
python -m wotlab.onepower <cache>\scratch\m33\fx       # VFX textures
python -m wotlab build mod/WoTCoop --assets <cache>\scratch\m33\fx
python -m wotlab build experiments/packages/WoTModM33
cd experiments/M3.3-renderer
python track_a33.py regression; python track_a33.py profile; python track_a33.py loading; python track_a33.py stress
python track_b33.py consistency; python track_b33.py meshnm
python track_c33.py captures; python track_c33.py colour
python mp33.py run; python mp33.py summary
python gallery33.py
```

`wotlab texcache <HDTextures folder>` bakes BC7/BC5/BC4 DDS caches next to PNG overrides.
Check `nvidia-smi` for other projects' GPU work first; performance runs need a quiet machine.
