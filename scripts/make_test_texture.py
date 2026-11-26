"""Generate the project's original test textures (no game data involved).

A checkerboard with grid lines, a label, the pixel size and U/V direction arrows, so that
scale, orientation, mip selection and palette quantization are easy to judge in game.

    python scripts/make_test_texture.py --out <cache>\\assets --sizes 256 512 1024 2048
"""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def make(size: int, label: str = "WOTMOD TEST") -> Image.Image:
    img = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(img)
    cells = 8
    step = size // cells
    for y in range(cells):
        for x in range(cells):
            colour = (0, 150, 160) if (x + y) % 2 == 0 else (230, 120, 20)
            d.rectangle([x * step, y * step, (x + 1) * step - 1, (y + 1) * step - 1], fill=colour)
    for i in range(0, size + 1, step):
        d.line([(i, 0), (i, size)], fill=(255, 255, 255), width=max(1, size // 256))
        d.line([(0, i), (size, i)], fill=(255, 255, 255), width=max(1, size // 256))
    try:
        font = ImageFont.truetype("arial.ttf", max(10, size // 10))
        small = ImageFont.truetype("arial.ttf", max(8, size // 16))
    except OSError:
        font = small = ImageFont.load_default()
    d.rectangle([step // 2, size // 2 - step // 2, size - step // 2, size // 2 + step // 2], fill=(20, 20, 60))
    d.text((step, size // 2 - step // 3), f"{label}", fill=(255, 255, 0), font=font)
    d.text((step, size // 2 + step // 8), f"{size}x{size}", fill=(255, 255, 255), font=small)
    w = max(2, size // 64)
    d.line([(step // 4, step // 4), (step * 2, step // 4)], fill=(255, 0, 0), width=w)   # +U
    d.text((step * 2 + w, 0), "U", fill=(255, 0, 0), font=small)
    d.line([(step // 4, step // 4), (step // 4, step * 2)], fill=(0, 255, 0), width=w)   # +V
    d.text((w * 2, step * 2), "V", fill=(0, 255, 0), font=small)
    return img


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--sizes", type=int, nargs="+", default=[256])
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    for s in a.sizes:
        img = make(s)
        img.save(a.out / f"wotmod_test_{s}.png")
        # 8-bit palettized BMP: the classic UE1 import format.
        img.quantize(colors=256, method=Image.Quantize.MEDIANCUT).save(a.out / f"wotmod_test_{s}_p8.bmp")
        img.save(a.out / f"wotmod_test_{s}_rgb24.bmp")
        print(f"wrote wotmod_test_{s} (.png, _p8.bmp, _rgb24.bmp)")


if __name__ == "__main__":
    main()
