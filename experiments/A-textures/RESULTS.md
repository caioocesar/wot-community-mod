# A — Texture replacement, formats and limits — EXECUTED-PASS (with renderer limits) (2026-10-13)

Original test images: `scripts/make_test_texture.py` (checker + label + U/V arrows; 64–2048 px;
PNG, 8-bit BMP, 24-bit BMP) → `<cache>\assets\` (not in Git).

## A1 — world texture replacement (in place)

Tool: `tools/wotlab/texswap.py` (`swap_texture`) — parses the texture's mip records and its
palette and overwrites only those bytes with same-length data (quantized to 256 colours,
mips regenerated). Package layout, names and GUID unchanged; backup in
`<cache>\backup\A-texswap\MordethT.utx`; original install untouched.

- Swapped in the copy: the 11 `MordethT.SurfaceFloor.*` textures used by `Arena_05`
  (256×256, 9 mips each, 88,405 bytes written per texture, re-parse OK).
- In game (software renderer, B0 probe): floors show our checker with lightmaps applied;
  the same texture also appears on a facade (designers reused it) — **VERIFIED visually**.
- Finding: per-surface UV transforms (flips/rotation) show our label mirrored on some
  surfaces → replacement art must be orientation-agnostic/tileable.

## A2 — new textures via compile-time import (`#exec TEXTURE IMPORT` in UCC make)

| Source | Result in package (parsed) |
|---|---|
| 8-bit BMP 64 / 256 / 512 / 1024 | P8, 7 / 9 / 10 / 11 mips |
| 8-bit BMP **2048** | P8 2048×2048, 12 mips, 5.6 MB — accepted |
| **24-bit** BMP 256 | accepted but **converted to P8** (256 colours); visible quantization specks |

All loaded at runtime (`DynamicLoadObject` → `T2048 2048x2048`) and rendered as sprites.

## A3 — which resolution does each renderer really use (mip-probe test)

Each mip level of our textures was painted a distinct colour (mip0 red, mip1 green, mip2
blue, mip3 yellow, …); boards were then magnified far beyond screen size, where an uncapped
renderer must sample mip0.

| Renderer | 2048 magnified | 1024 magnified | Effective max |
|---|---|---|---|
| SoftDrv (software) | mip0 (2048) | mip0 (1024) | **≥ 2048** — VERIFIED |
| D3DDrv (UT-derived "Unreal Tournament Direct3D support", via GOG DX1-7 wrapper) | mip3 (**256**) | mip2 (**256**) | **256×256 cap** — VERIFIED, although the driver reports textures up to 2048×2048 |
| GlideDrv (nGlide) | boards not rendered at all in any stage (sprites missing; floor swap visible) | — | UNKNOWN (Glide API limit is 256 — LIKELY) |
| OpenGlDrv | process crashes at startup (exit `0xC0000005`) | — | BLOCKED (broken on this system) |

Also measured: D3D needs fullscreen (`D3D Device: Fullscreen only`); with the GOG wrapper set
to `display=windowed` (copy's `dxcfg.ini`) it runs in a window.

## Conclusions

- Texture **modification works** (in place and via new packages) and is fully scriptable.
- **Palette limit**: everything ends up 8-bit paletted (256 colours per texture); 24-bit
  sources are quantized by the importer.
- **Resolution limit is the renderer**: the hardware path the GOG build uses (D3DDrv) shows
  at most 256×256, so HD textures only pay off with a different renderer (Experiment F /
  a new render device). The software renderer proves the engine core handles 2048×2048.
