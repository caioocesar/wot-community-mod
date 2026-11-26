# M3 — private, source-guided material experiments

Results and artistic limitations: [RESULTS.md](RESULTS.md). This is the existing mod,
not an AssetPipeline project. Only original code/documentation belongs in this directory.
Source textures, derived PNGs, local model files, workflow histories and game captures
stay outside Git. **Do not open extracted textures in an AI agent's context.** Use the
in-game comparison sheets for review; raw reference sheets are for the owner locally.

## Reproduce

PowerShell, repository root; Python with the existing Pillow/numpy dependencies:

```powershell
$env:PYTHONPATH = 'tools'
$cache = '<cache>'
$private = "$cache\private\m3"
python experiments/M3-retexturing/workflow.py verify --out $private
python experiments/M3-retexturing/workflow.py prepare --out $private
```

Method A additionally uses the official 67,040,989-byte `RealESRGAN_x4plus.pth` from
[xinntao's v0.1.0 release](https://github.com/xinntao/Real-ESRGAN/releases/tag/v0.1.0).
Keep it in `$cache\models`, with the upstream BSD-3-Clause licence; verify SHA-256
`4fa0d38905f75ac06eb49a7951b426670021be3018265fd191d2125df9d682f1`.
The release does not publish a separate asset checksum; this is the hash of the official
HTTPS download, not an independently published signature. No weights are redistributed.

Check `nvidia-smi` and other projects' GPU jobs first. Start the server in another shell:

```powershell
python experiments/M3-retexturing/start_comfy.py `
  --runtime <comfyui-portable> `
  --cache "$cache\comfy-isolated"
```

This reuses ComfyUI 0.38.0 read-only, disables custom nodes, binds only to loopback:8189,
and keeps user/input/output/temp/caches in the WoT cache. No install or dependency update.
Existing shared model search paths supply FLUX.2 klein 4B, Qwen3-4B and the FLUX.2 VAE.
Their exact files match the external licence registry (Apache-2.0); see RESULTS.
Copy `$private\source.png` to `$cache\comfy-isolated\in\m3-source.png` locally.

```powershell
python experiments/M3-retexturing/workflow.py submit --method A --out $private
# Wait for /history/<prompt_id> status=success; collect refuses pending/failed jobs.
python experiments/M3-retexturing/workflow.py collect --method A --out $private --comfy-output "$cache\comfy-isolated\out"
python experiments/M3-retexturing/workflow.py submit --method B --out $private
python experiments/M3-retexturing/workflow.py collect --method B --out $private --comfy-output "$cache\comfy-isolated\out"
# B2 is the rejected native-2048 reference-edit experiment, reproducible via --method B2.
python experiments/M3-retexturing/workflow.py compare --out $private
python experiments/M3-retexturing/workflow.py refine --out $private
```

`compare` produces C, metrics, 2x2/4x4 repeats, offset views, reference comparisons and
detail crops. `refine` produces A2 by correcting broad drift while retaining A's high
frequencies. Do not overwrite an owner-reviewed candidate: use a new private run directory.
Stop the isolated server and release its GPU memory before game measurements.

```powershell
python native/build.py wotd3d11drv
python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json
python -m wotlab build experiments/packages/WoTModM3
python experiments/M3-retexturing/capture.py --out $private --methods original A A2 B B2 C `
  --origin -8328.1 8472 -1197.6 49600
python experiments/M3-retexturing/summarize.py --out $private --manifest "$private\captures-1920x1080-22s.json"
python experiments/M3-retexturing/capture.py --out $private --methods A2 --probe `
  --origin -8328.1 8472 -1197.6 49600
python experiments/M3-retexturing/capture.py --out $private --methods original A2 --width 2560 --height 1440 `
  --origin -8328.1 8472 -1197.6 49600
python experiments/M3-retexturing/capture.py --out $private --methods original A2 --seconds 60 `
  --origin -8328.1 8472 -1197.6 49600
python experiments/M3-retexturing/workflow.py verify --out $private
```

Omit B2 from `--methods` unless generated. Captures run sequentially through `wotlab.runner`,
on the invisible desktop. The tool refuses an existing target override, restores the INI,
and removes only its own unchanged override. Each run has a timestamped evidence directory
with screenshots, full game log and `run.json`; aggregate manifests are latest-run indexes.
The camera argument selects the actual cobbled strip near PlayerStart0; the first spawn's
balcony is a different material. No original packages are modified.

Diagnostics are process environment variables, never persistent renderer options:

- `WOT_HD_MIP_PROBE=<exact Package.Group.Name>`: override mips red/green/blue/yellow/etc.
  Probe screenshots are diagnostic only. Normal captures explicitly clear this variable.
- `WOT_GPU_TIMING=1`: D3D11 disjoint/timestamp queries, every 30 frames, nonblocking polling.
  Measures GPU render span before Present/frame cap, not CPU frame time or isolated copy cost.
- `WOT_HD_LOCATE=<exact name>`: at most 12 view-space polygon centers and lightmap/detail
  presence. View-space values are **not world positions**.

HD timing logs separate PNG decode plus mip generation from CPU D3D texture creation and
submission. GPU uploads are asynchronous; do not relabel the latter as GPU transfer latency.
The fps cap remains 120 throughout. Do not run a generation job during performance captures.
