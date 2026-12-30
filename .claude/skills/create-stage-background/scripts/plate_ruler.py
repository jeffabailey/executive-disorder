#!/usr/bin/env python3
"""Draw rulers on the band of the plate that holds the railing, enlarged twice.

    plate_ruler.py plate.png rail.png [--top 400] [--bottom 520]

The left half of the plate is above the right half. Red numbers are x, blue
numbers are y, both in page pixels: read rail_y and rail_steps from them.
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("plate", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--top", type=int, default=400)
    parser.add_argument("--bottom", type=int, default=520)
    args = parser.parse_args()
    if not args.plate.is_file():
        sys.exit(f"plate_ruler: no file {args.plate}")
    plate = Image.open(args.plate).convert("RGB")
    if not 0 <= args.top < args.bottom <= plate.height:
        sys.exit(f"plate_ruler: --top and --bottom must lie within 0-{plate.height}")
    half, high = plate.width // 2, (args.bottom - args.top) * 2
    page = Image.new("RGB", (half * 2, high * 2))
    draw = ImageDraw.Draw(page)
    for row in range(2):
        band = plate.crop((row * half, args.top, (row + 1) * half, args.bottom))
        page.paste(band.resize((half * 2, high), Image.Resampling.NEAREST), (0, row * high))
        for x in range(0, half, 50):
            draw.line((x * 2, row * high, x * 2, row * high + 14), fill="red")
            draw.text((x * 2 + 3, row * high), str(x + row * half), fill="red")
        for y in range(args.top, args.bottom, 10):
            level = row * high + (y - args.top) * 2
            draw.line((0, level, 14, level), fill="blue")
            draw.text((16, level - 5), str(y), fill="blue")
    page.save(args.out)
    print(f"{args.out}: y {args.top}-{args.bottom}")


if __name__ == "__main__":
    main()
