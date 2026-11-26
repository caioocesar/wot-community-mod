# M3.1 — artistic reconstruction of one Shadar Logoth floor (private, local)

Results, verdicts and limitations: [RESULTS.md](RESULTS.md). Same rules as
[M3](../M3-retexturing/README.md): only original code/docs live here; the source texture,
masks, derived PNGs, model files, ComfyUI histories and game captures stay in
`<cache>\private\m3_1\` and `...\evidence\`. **Never open extracted
textures or derived images in an AI agent's context** — review happens through engine
captures (unlit panels and lightmapped floor), which is this repository's policy.

## Pipeline

| Stage | Code | What it does |
|---|---|---|
| A structure | `tools/wotlab/material_structure.py` | joint polarity, periodic basin watershed (stones), measured mortar mask, persistent-edge border-strip detection, stone interior/edge distance, low/high frequency split |
| B detail | `pipeline.py base`, `diffuse`; `material_detail.procedural_layers` | periodic Real-ESRGAN base (wrap-padded), region-masked FLUX.2 klein img2img at native 2048 (DifferentialDiffusion per-pixel strength), structure-aware grain/pits/cracks/wear/grime |
| C integration | `material_detail.integrate`, `pipeline.py build` | AI detail only inside stones (frequency-limited), joints/strip only fine grain, source lock of coarse frequencies per region |
| D colour | `material_detail.match_colour` | per-stone / joint / strip mean colour to the source, contrast floor (never flattened) |
| E seams | `pipeline.quadrant_weights`, `material_detail.seam_report` | four half-period diffusion passes blended by a partition of unity; periodic filters everywhere; wrap-jump report |

## Reproduce

PowerShell, repository root. Check `nvidia-smi` for other projects' GPU jobs first.

```powershell
$env:PYTHONPATH = 'tools'
$cache = '<cache>'; $p = "$cache\private\m3_1"
python experiments/M3-retexturing/workflow.py verify  --out $p      # original install unchanged
python experiments/M3-retexturing/workflow.py prepare --out $p      # source.png from the working copy
python experiments/M3-retexturing/start_comfy.py --runtime <comfyui-portable> --cache "$cache\comfy-isolated"   # other shell
cd experiments/M3.1-retexturing
python pipeline.py structure --out $p
python pipeline.py base      --out $p --comfy "$cache\comfy-isolated"
python pipeline.py diffuse   --out $p --comfy "$cache\comfy-isolated" --candidate C2 C3
python pipeline.py build     --out $p                     # C1 C2 C3 + tiling sheets + metrics
python pipeline.py maps      --out $p --candidate C2      # optional height/normal/roughness/AO
# stop ComfyUI before any game run that measures performance
cd ../..
python native/build.py wotd3d11drv
python -m wotlab profile apply experiments/M2-renderer/profiles/d3d11.json
python -m wotlab build experiments/packages/WoTModM31 --assets <dir with wotmod_m31_slot.bmp>
cd experiments/M3.1-retexturing
python review.py matrix  --out $p                                  # 1920x1080, six materials
python review.py matrix  --out $p --names original C2 C3 --width 2560 --height 1440
python review.py matrix  --out $p --names C2 --probe               # false-colour mip proof
python review.py sheets  --out $p --manifest $p\ingame-1920x1080.json
python perf.py loader    --out $p --baseline-dll <pre-M3.1 loader DLL> --texture $p\C2.png
python perf.py steady    --out $p --names original C2 --seconds 60
python review.py gallery --out $p                                  # $p\review\index.html
```

`wotmod_m31_slot.bmp` is our own flat-grey 256x256 8-bit placeholder (`capture.make_slot_bmp(dir)`);
the slots only carry HD overrides for side-by-side engine panels.

## Engine scene and diagnostics

`experiments/packages/WoTModM31` (`M31Game`) reads a step list from the working copy's
`[WoTModM31.M31Game]` INI section (written and restored byte-for-byte by `capture.py`):
a world camera pose per step, optional unlit panels of a named texture, one screenshot.
The pose is re-applied every frame (no physics drift) with the base eye height.
`rig.py` holds the floor poses, derived from the world-space locator survey: the material
covers a sunken street patch at Z ≈ -1285 near (-8328, 8472), partly under rubble.

Process-only renderer diagnostics (never INI options): `WOT_HD_LOCATE=<texture>` logs each
distinct facet once in **world space** (centre, normal, texture axes, texel range, camera);
`WOT_HD_MIP_PROBE`, `WOT_GPU_TIMING` as in M3; `WOT_HD_MIP_VERIFY=1` rebuilds the mip
chain with the M2 reference filter and logs the number of differing bytes.
