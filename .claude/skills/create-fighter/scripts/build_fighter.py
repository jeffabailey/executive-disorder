#!/usr/bin/env python3
"""Retouch cut poses and lay them out as a fighter's sprite sheet and portrait.

    build_fighter.py fighter.json CUT OUT

CUT holds move_1..8.png, action_1..8.png, extra_1..8.png and ref_1.png, as cut
by cut_sheets.py. OUT receives sheet.png, portrait.png,
preview.png (every cell with its floor and anchor lines) and cuts_<sheet>.png
(the cut sprites with pixel rulers, for writing "fixes").
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
from cut_sheets import components  # noqa: E402
from match_colour import median_shade, shift  # noqa: E402

COLUMNS = 4
CELL_W, CELL_H = 480, 420
FEET_X, FEET_Y = 215, 412
IDLE_HEIGHT = 370
PORTRAIT = 320
SHEETS = ("move", "action", "extra")
# ExecutiveFighter.Pose order: (pose, sprite, anchor as a fraction of the width, lift above the floor)
POSES = [
    ("IDLE_1", "move_1", 0.5, 0), ("IDLE_2", None, 0.5, 0), ("WALK_1", "move_3", 0.5, 0), ("WALK_2", "move_4", 0.5, 0),
    ("WALK_3", "move_5", 0.5, 0), ("JUMP", "move_6", 0.45, 34), ("CROUCH", "move_7", 0.5, 0), ("BLOCK", "move_8", 0.5, 0),
    ("KICK_1", "action_1", 0.5, 0), ("KICK_2", "action_2", 0.36, 0), ("SPECIAL_1", "action_3", 0.5, 0),
    ("SPECIAL_2", "action_4", 0.42, 0), ("HURT", "action_5", 0.5, 0), ("KNOCKED_OUT", "action_6", 0.5, 0),
    ("WIN_1", "action_7", 0.5, 0), ("WIN_2", "action_8", 0.5, 0), ("PUNCH_1", "extra_1", 0.5, 0),
    ("PUNCH_2", "extra_2", 0.4, 0), ("GUT_HIT", "extra_3", 0.45, 0), ("FALLING", "extra_4", 0.5, 40),
    ("TIRED_1", "extra_5", 0.5, 0), ("TIRED_2", "extra_6", 0.5, 0), ("INTRO", "extra_7", 0.5, 0), ("DEFEATED", "extra_8", 0.5, 0),
]


def polygon(shape, points):
    mask = Image.new("L", (shape[1], shape[0]))
    ImageDraw.Draw(mask).polygon([tuple(p) for p in points], fill=1)
    return np.asarray(mask) > 0


def retouch(image, fix, key):
    """Apply one sprite's fixes, then clear leftover key colour and loose specks."""
    pixels = np.asarray(image.convert("RGBA")).copy()
    for points in fix.get("erase", []):
        pixels[polygon(pixels.shape, points)] = 0
    for patch in fix.get("paint", []):
        # Cover the area with a 30 px texture copied from elsewhere on the sprite.
        area = polygon(pixels.shape, patch["area"]) & (pixels[..., 0] > 60)
        rows, columns = np.nonzero(area)
        if len(rows):
            left, top = patch["from"]
            source = pixels[top + (rows - rows.min()) % 30, left + (columns - columns.min()) % 30, :3]
            pixels[rows, columns, :3] = source
    red, green, blue = (pixels[..., i].astype(int) for i in range(3))
    if key == "green":
        pixels[green - np.maximum(red, blue) > 10] = 0
        pixels[..., 1] = np.minimum(pixels[..., 1], np.maximum(pixels[..., 0], pixels[..., 2]))
    else:
        pixels[np.minimum(red, blue) - green > 60] = 0
    parts = components(pixels[..., 3] > 100)
    largest = max(map(len, parts), default=0)
    for part in parts:
        if len(part) < largest * 0.012:
            pixels[part[:, 0], part[:, 1]] = 0
    result = Image.fromarray(pixels)
    return result.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if fix.get("flip") else result


def match_sheets(raw, span):
    """Bring one colour of the action and extra sheets to its shade on the move sheet."""
    shades = {sheet: median_shade([i for n, i in raw.items() if n.startswith(sheet)], span) for sheet in SHEETS}
    absent = [sheet for sheet, shade in shades.items() if shade is None]
    if absent:
        sys.exit(f"build_fighter: match: no strong colour with hue {span[0]}-{span[1]} on: {', '.join(absent)}")
    for name, image in raw.items():
        sheet = name.split("_")[0]
        if sheet != "move":
            raw[name] = Image.fromarray(shift(image, span, shades[sheet], shades["move"]))


def trim(image):
    return image.crop(image.getchannel("A").point(lambda v: 255 * (v > 100)).getbbox())


def place(image, scale, anchor, lift):
    """Return (cell, overflow), with the anchor column on the cell's feet."""
    image = trim(image)
    image = image.resize((round(image.width * scale), round(image.height * scale)), Image.Resampling.LANCZOS)
    x, y = round(FEET_X - anchor * image.width), FEET_Y - image.height - lift
    cell = Image.new("RGBA", (CELL_W, CELL_H))
    if -image.width < x < CELL_W and -image.height < y < CELL_H:
        cell.alpha_composite(image, (max(0, x), max(0, y)), (max(0, -x), max(0, -y)))
    return cell, max(0, -x, -y, x + image.width - CELL_W)


def breathe(cell):
    """The second idle frame: the first, slightly lower."""
    height = round(FEET_Y * 0.975)
    body = cell.crop((0, 0, CELL_W, FEET_Y)).resize((CELL_W, height), Image.Resampling.LANCZOS)
    result = Image.new("RGBA", cell.size)
    result.paste(body, (0, FEET_Y - height))
    return result


def rulers(sprites):
    """A contact sheet of cut sprites with their pixel coordinates."""
    page = Image.new("RGB", (4 * 600, 2 * 640), (68, 68, 102))
    draw = ImageDraw.Draw(page)
    for index, (name, image) in enumerate(sprites):
        zoom = min(560 / image.width, 590 / image.height)
        x, y = index % 4 * 600, index // 4 * 640
        shown = image.resize((int(image.width * zoom), int(image.height * zoom)), Image.Resampling.NEAREST)
        page.paste(shown, (x, y), shown)
        for step in range(0, image.width, 50):
            draw.text((x + step * zoom, y + 600), str(step), fill="white")
        for step in range(0, image.height, 50):
            draw.text((x + 568, y + step * zoom), str(step), fill="yellow")
        draw.text((x + 4, y + 618), name, fill="cyan")
    return page


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("spec", type=Path)
    parser.add_argument("cut", type=Path)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    # A refused build must not leave an older one behind for write_fighter.py to install.
    for name in ("sheet.png", "portrait.png"):
        (args.out / name).unlink(missing_ok=True)
    spec = json.loads(args.spec.read_text())
    names = [f"{sheet}_{n}" for sheet in SHEETS for n in range(1, 9)]
    missing = [n for n in [*names, "ref_1"] if not (args.cut / f"{n}.png").exists()]
    if missing:
        sys.exit(f"build_fighter: missing cut sprites: {', '.join(missing)}")
    fixes, tuning = spec.get("fixes", {}), spec.get("poses", {})
    unknown = [n for n in fixes if n not in names] + [p for p in tuning if p not in {row[0] for row in POSES}]
    if unknown:
        sys.exit(f"build_fighter: unknown names in fixes or poses: {', '.join(unknown)}")
    args.out.mkdir(parents=True, exist_ok=True)
    raw = {name: Image.open(args.cut / f"{name}.png").convert("RGBA") for name in names}
    if "match" in spec:
        match_sheets(raw, spec["match"]["hue"])
    for sheet in SHEETS:
        rulers([(n, raw[n]) for n in names if n.startswith(sheet)]).save(args.out / f"cuts_{sheet}.png")

    key = spec.get("key", "green")
    used = {row[1] for row in POSES if row[1]}
    sprites = {name: retouch(raw[name], fixes.get(name, {}), key) for name in used}
    scale = spec.get("scale") or IDLE_HEIGHT / trim(sprites["move_1"]).height
    sheet = Image.new("RGBA", (CELL_W * COLUMNS, CELL_H * (len(POSES) // COLUMNS)))
    overflows, idle = [], None
    for index, (pose, name, anchor, lift) in enumerate(POSES):
        if name is None:
            cell = breathe(idle)
        else:
            tuned = tuning.get(pose, {})
            size = scale * spec.get("sheet_scale", {}).get(name.split("_")[0], 1.0)
            cell, over = place(sprites[name], size, tuned.get("anchor", anchor), tuned.get("lift", lift))
            if over:
                overflows.append(f"{pose} by {over} px")
            idle = idle or cell
        sheet.paste(cell, (index % COLUMNS * CELL_W, index // COLUMNS * CELL_H))

    preview = Image.new("RGBA", sheet.size, (68, 68, 102, 255))
    preview.alpha_composite(sheet)
    draw = ImageDraw.Draw(preview)
    for index, row in enumerate(POSES):
        x, y = index % COLUMNS * CELL_W, index // COLUMNS * CELL_H
        draw.rectangle((x, y, x + CELL_W, y + CELL_H), outline=(120, 120, 150))
        draw.line((x, y + FEET_Y, x + CELL_W, y + FEET_Y), fill="white")
        draw.line((x + FEET_X, y, x + FEET_X, y + CELL_H), fill=(255, 60, 60))
        draw.text((x + 6, y + 4), row[0], fill="white", font_size=22)
    preview.convert("RGB").resize((1344, 1764)).save(args.out / "preview.png")
    if overflows:
        sys.exit(f"build_fighter: outside the cell: {', '.join(overflows)}. Change the pose's anchor.")
    sheet.save(args.out / "sheet.png", optimize=True)

    reference = trim(retouch(Image.open(args.cut / "ref_1.png"), {}, key))
    left, top, size = spec["portrait"]
    face = Image.new("RGBA", (size, size))
    face.alpha_composite(reference, (max(0, -left), max(0, -top)), (max(0, left), max(0, top)))
    face.resize((PORTRAIT, PORTRAIT), Image.Resampling.LANCZOS).save(args.out / "portrait.png", optimize=True)
    print(f"sheet.png {sheet.size}, scale {scale:.3f}; reference {reference.size}; look at preview.png and portrait.png")


if __name__ == "__main__":
    main()
