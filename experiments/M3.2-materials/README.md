# M3.2 — normal-mapped, scan-guided Shadar Logoth floor (private, local)

Results: [RESULTS.md](RESULTS.md). Designs: `docs/research/MATERIAL_RENDERING.md`,
`docs/research/SCAN_GUIDED_RETEXTURING.md`. Same rules as M3/M3.1: only original code and docs
live here; game-derived inputs/outputs and captures stay in
`<cache>\private\m3_2\` and `...\evidence\`; the CC0 scans in
`...\materials\`. Review derived images through engine captures only.

| File | Purpose |
|---|---|
| `capture32.py` | one run = camera steps + HDTextures files (albedo, normal map, descriptor) + renderer INI + diagnostics + optional DLL swap; everything restored; layout guard `run_checked` |
| `track_a.py` | diagnostic assets (our own dome normal map / orientation albedo), regression vs the M3.1 DLL, tangent audit |
| `track_b.py` | CC0 scan convention check; C1/C2/C3 reconstruction + metrics + tiling sheets |
| `track_c_uv.py` | UV-discontinuity variants (texture / global / ridge) |
| `review32.py` | capture matrix (1080p/1440p), unlit panels, mip probe, 60 s performance, local gallery |

## Reproduce (PowerShell)

```powershell
$env:PYTHONPATH = '<repo>\tools'   # absolute: scripts cd around
python native/build.py wotd3d11drv
python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json
# prerequisites from M3.1: private\m3_1\source.png, base.png; WoTModM31 built (see M3.1 README)
# CC0 scans (see SCAN_GUIDED_RETEXTURING.md) in <cache>\materials
cd experiments/M3.2-materials
python track_a.py assets; python track_a.py regression; python track_a.py tangent
python track_b.py scancheck; python track_b.py build
python track_c_uv.py
python review32.py matrix
python review32.py matrix --width 2560 --height 1440 --only original C2-albedo C2-nm C2-nm-lit C3-nm-lit neutral-original neutral-C2-nm
python review32.py panels; python review32.py probe; python review32.py perf
python review32.py gallery        # private\m3_2\review\index.html
```

Check `nvidia-smi` for other projects' GPU work first; keep ComfyUI stopped during performance runs.
