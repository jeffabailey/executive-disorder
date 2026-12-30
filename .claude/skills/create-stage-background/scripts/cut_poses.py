#!/usr/bin/env python3
"""Cut pose sheets drawn on a flat green or magenta background into sprites.

The input is one image holding a grid of sheets. Each sheet becomes
OUT/<name>_1.png, <name>_2.png ... numbered left to right. A sheet named
"<name>:2" has two rows; the second row's numbers continue from the first.
OUT_contact.png, beside the folder, shows every sprite on grey.

    cut_poses.py sheets.png OUT --grid 3x2 --names fan,map,golf,crowd:2 --cell 1920x1084
"""
import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

GRID = 4  # sprites are found on a mask reduced by this factor


def components(mask):
    """Label a small boolean array; return a list of (rows, cols) index arrays."""
    seen = np.zeros_like(mask)
    height, width = mask.shape
    found = []
    for start in zip(*np.nonzero(mask), strict=True):
        if seen[start]:
            continue
        seen[start] = True
        stack, cells = [start], []
        while stack:
            y, x = stack.pop()
            cells.append((y, x))
            for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= ny < height and 0 <= nx < width and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    stack.append((ny, nx))
        found.append(np.array(cells))
    return found


def key_out(sheet):
    """Return RGBA pixels with the flat background and its colour fringe removed."""
    rgb = np.asarray(sheet.convert("RGB")).astype(int)
    border = np.concatenate([rgb[:8].reshape(-1, 3), rgb[-8:].reshape(-1, 3)])
    background = np.median(border, axis=0)
    solid = np.sqrt(((rgb - background) ** 2).sum(axis=2)) >= 90
    mask = Image.fromarray((solid * 255).astype("uint8"))
    mask = mask.filter(ImageFilter.MedianFilter(3)).filter(ImageFilter.MinFilter(3))
    red, green, blue = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    inner = np.asarray(mask.filter(ImageFilter.MinFilter(7))) > 0
    edge = (np.asarray(mask) > 0) & ~inner
    if background[1] > background[0]:
        spill = np.where(edge, np.clip(green - np.maximum(red, blue), 0, None), 0)
        rgb[..., 1] = green - spill
    else:
        spill = np.where(edge, np.clip(np.minimum(red, blue) - green, 0, None), 0)
        rgb[..., 0], rgb[..., 2] = red - spill * 4 // 5, blue - spill * 4 // 5
    return np.dstack([rgb.clip(0, 255), np.asarray(mask)]).astype("uint8"), background


def drop_floor_shadow(sprite, background):
    """Clear a drawn shadow: the background colour made darker, at the feet only."""
    pixels = np.asarray(sprite).copy()
    feet = pixels[int(len(pixels) * 0.93) :]
    rgb = feet[..., :3].astype(float)
    length = np.sqrt((rgb**2).sum(axis=2))
    same_hue = (rgb @ background) >= 0.96 * np.linalg.norm(background) * np.maximum(length, 1)
    feet[same_hue & (length > 60)] = 0
    image = Image.fromarray(pixels)
    return image.crop(image.getchannel("A").getbbox())


def part_figures(parts, small):
    """Split parts that hold several figures whose drawings do not touch.

    Growing the mask keeps a broken outline in one part, but it also joins two
    figures drawn close together. Each large solid shape is a figure of its own;
    smaller shapes go with the nearest one.
    """
    largest = max(len(p) for p in parts)
    result = []
    for part in parts:
        mask = np.zeros_like(small)
        mask[part[:, 0], part[:, 1]] = True
        shapes = components(mask & small)
        figures = [[s] for s in shapes if len(s) >= largest * 0.25]
        if len(figures) < 2:
            result.append(part)
            continue
        for shape in (s for s in shapes if len(s) < largest * 0.25):
            nearest_figure(shape, figures).append(shape)
        result.extend(np.concatenate(f) for f in figures)
    return result


def nearest_figure(piece, figures):
    """Return the figure whose main shape comes closest to any cell of the piece."""
    def gap(figure):
        return min(np.abs(figure[0] - cell).sum(axis=1).min() for cell in piece)

    return min(figures, key=gap)


def split_row(pixels, background, top, bottom):
    """Return the sprites between two rows, left to right."""
    alpha = pixels[top:bottom, :, 3] > 0
    height, width = (alpha.shape[0] // GRID) * GRID, (alpha.shape[1] // GRID) * GRID
    small = alpha[:height, :width].reshape(height // GRID, GRID, width // GRID, GRID).any(axis=(1, 3))
    grown = np.asarray(Image.fromarray(small).convert("L").filter(ImageFilter.MaxFilter(5))) > 0
    parts = components(grown)
    if not parts:
        return []
    parts = part_figures(parts, small)
    largest = max(len(p) for p in parts)
    parts = [p for p in parts if len(p) > largest * 0.004]
    # Loose pieces (a thrown cookie, dizzy stars) belong to the nearest figure.
    figures = [[p] for p in parts if len(p) >= largest * 0.2]
    for piece in (p for p in parts if len(p) < largest * 0.2):
        centre = piece.mean(axis=0)
        near = min(figures, key=lambda f: np.abs(f[0] - centre).sum(axis=1).min())
        near.append(piece)
    sprites = []
    for figure in figures:
        cells = np.concatenate(figure)
        keep = np.zeros_like(grown)
        keep[cells[:, 0], cells[:, 1]] = True
        full = np.zeros_like(alpha)
        full[:height, :width] = keep.repeat(GRID, 0).repeat(GRID, 1)
        part = pixels[top:bottom].copy()
        part[~full] = 0
        image = Image.fromarray(part)
        box = image.getchannel("A").getbbox()
        if box:
            sprites.append((box[0], drop_floor_shadow(image.crop(box), background)))
    return [image for _, image in sorted(sprites, key=lambda item: item[0])]


def row_bounds(pixels, rows):
    """Split a sheet at the emptiest line near each expected row boundary."""
    filled = (pixels[..., 3] > 0).sum(axis=1)
    height, cuts = len(filled), [0]
    for row in range(1, rows):
        middle, reach = height * row // rows, height // (rows * 5)
        cuts.append(middle - reach + int(np.argmin(filled[middle - reach : middle + reach])))
    return list(zip(cuts, [*cuts[1:], height], strict=True))


def contact_sheet(sprites):
    """Show (name, image) pairs on grey, eight in a row, to look for holes and fringes."""
    page = Image.new("RGB", (1800, 300 * -(-len(sprites) // 8)), (128, 128, 128))
    draw = ImageDraw.Draw(page)
    for index, (name, image) in enumerate(sprites):
        x, y = index % 8 * 225 + 5, index // 8 * 300 + 5
        shown = image.copy()
        shown.thumbnail((215, 275))
        page.paste(shown, (x, y), shown)
        draw.text((x, y + 279), name, fill="white")
    return page


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("image", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--grid", default="3x2", help="columns x rows of sheets")
    parser.add_argument("--cell", default="1920x1084", help="pixel size of one sheet inside its grid cell")
    parser.add_argument("--names", required=True, help="comma-separated sheet names, row by row")
    args = parser.parse_args()
    columns, rows = map(int, args.grid.split("x"))
    cell_w, cell_h = map(int, args.cell.split("x"))
    image = Image.open(args.image)
    step_x, step_y = image.width // columns, image.height // rows
    args.out.mkdir(parents=True, exist_ok=True)
    empty, cut = [], []
    for index, entry in enumerate(args.names.split(",")):
        name, _, count = entry.partition(":")
        x, y = (index % columns) * step_x + 4, (index // columns) * step_y + 4
        pixels, background = key_out(image.crop((x, y, x + cell_w - 8, y + cell_h - 8)))
        bounds = row_bounds(pixels, int(count or 1))
        sprites = [s for top, bottom in bounds for s in split_row(pixels, background, top, bottom)]
        for number, sprite in enumerate(sprites, 1):
            sprite.save(args.out / f"{name}_{number}.png")
            cut.append((f"{name}_{number}", sprite))
        print(f"{name}: {len(sprites)} sprites {[s.size for s in sprites]}")
        if not sprites:
            empty.append(name)
    if cut:
        contact = args.out.with_name(f"{args.out.name}_contact.png")
        contact_sheet(cut).save(contact)
        print(f"look at {contact}")
    if empty:
        sys.exit(f"cut_poses: no sprites found in: {', '.join(empty)}")


if __name__ == "__main__":
    main()
