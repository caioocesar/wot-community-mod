"""Classify mip-probe screenshots: which mip level did the renderer sample?

Our probe textures paint every mip level a solid colour (see texswap.MIP_PROBE_COLOURS):
mip0 red, mip1 green, mip2 blue, mip3 yellow, mip4 magenta, mip5 cyan. Lighting scales the
brightness, so pixels are classified by hue (saturated pixels only). The dominant mip of a
shot where the board is magnified far beyond screen size is the largest mip the renderer uses.
"""

from __future__ import annotations

import colorsys
from pathlib import Path

# hue (degrees) of each probe colour -> mip level
HUES = {0: 0, 1: 120, 2: 240, 3: 60, 4: 300, 5: 180}


def classify(png: Path, min_sat: float = 0.6, min_val: float = 0.12, step: int = 2) -> dict:
    from PIL import Image  # Pillow is a dev dependency of the lab tools only

    img = Image.open(png).convert("RGB")
    w, h = img.size
    px = img.load()
    counts = {m: 0 for m in HUES}
    total = 0
    for y in range(0, h, step):
        for x in range(0, w, step):
            r, g, b = px[x, y]
            hh, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            total += 1
            if s < min_sat or v < min_val:
                continue
            deg = hh * 360
            mip = min(HUES, key=lambda m: min(abs(deg - HUES[m]), 360 - abs(deg - HUES[m])))
            if min(abs(deg - HUES[mip]), 360 - abs(deg - HUES[mip])) <= 20:
                counts[mip] += 1
    frac = {m: round(c / total, 4) for m, c in counts.items() if c}
    dominant = max(frac, key=frac.get) if frac else None
    return {"file": Path(png).name, "size": [w, h], "dominant_mip": dominant, "fractions": frac}
