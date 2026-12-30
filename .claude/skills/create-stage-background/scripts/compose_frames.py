#!/usr/bin/env python3
"""Build a stage's animation frames from cut sprites, as described by stage.json.

    compose_frames.py stage.json CUT_DIR OUT_DIR [--plate plate.png]

Writes OUT_DIR/crowd_N.png, gag_N.png and runner_N.png (transparent). With
--plate it also writes OUT_DIR/preview.png, a contact sheet of every joke moment
that includes stand-ins for the Canva text. A "check:" line names a label that is
outside the safe area, does not fit its box, covers another label, or touches a
character.
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

CROWD_FRAMES = 8
SAFE = (40, 122, 1304, 632)  # clear of the side bleed, the score display and the lower panel


def clean_feet(image, band, size, green=False):
    """Clear drawn floor shadows below band (a fraction of the height).

    Shapes thinner than size pixels go; with green, so do green patches.
    """
    pixels = np.asarray(image.convert("RGBA")).copy()
    top = int(image.height * band)
    if green:
        r, g, b = (pixels[top:, :, i].astype(int) for i in range(3))
        pixels[top:][(g > r + 15) & (g > b + 15)] = 0
    mask = Image.fromarray(np.where(pixels[..., 3] > 110, 255, 0).astype("uint8"))
    solid = np.asarray(mask.filter(ImageFilter.MinFilter(size)).filter(ImageFilter.MaxFilter(size + 2))) > 0
    pixels[top:][~solid[top:]] = 0
    image = Image.fromarray(pixels)
    return image.crop(image.getchannel("A").getbbox())


def load(cut, sheet, number, scale, clean):
    """Shrink one sprite and give it a hard edge, like real sprite art."""
    name = f"{sheet}_{number}"
    image = Image.open(cut / f"{name}.png")
    rule = clean.get(name, clean.get(sheet))  # one sprite's own rule wins
    if rule:
        image = clean_feet(image, **rule)
    image = image.convert("RGBa")
    size = (max(1, round(image.width * scale)), max(1, round(image.height * scale)))
    pixels = np.asarray(image.resize(size, Image.Resampling.BOX).convert("RGBA")).copy()
    pixels[..., 3] = np.where(pixels[..., 3] > 110, 255, 0)
    return Image.fromarray(pixels)


def feet_x(image):
    """The middle of the feet, so poses of different widths stand on one spot."""
    low = (np.asarray(image)[..., 3] > 0)[int(image.height * 0.88) :]
    columns = np.flatnonzero(low.any(axis=0))
    return (columns[0] + columns[-1]) / 2 if len(columns) else image.width / 2


def place(canvas, image, x, ground, anchor="feet", flip=False):
    if flip:
        image = image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    offset = {"centre": image.width / 2, "right": image.width}.get(anchor, feet_x(image))
    canvas.alpha_composite(image, (max(0, round(x - offset)), max(0, round(ground - image.height))))


def us_flag(frame):
    pixels = np.zeros((30, 48, 4), "uint8")
    phase = frame * 2 * math.pi / CROWD_FRAMES
    for x in range(48):
        lift = round(2.2 * math.sin(x / 7 - phase) * min(1, x / 12))
        shade = 1 + 0.16 * math.cos(x / 7 - phase)
        for y in range(24):
            canton = x < 20 and y < 12
            star = canton and y % 4 in (1, 3) and x % 4 == 1 + (y // 2) % 2 * 2
            blue_or_red = (38, 56, 120) if canton else (190, 40, 52)
            colour = (238, 232, 222) if star or (not canton and (y // 2) % 2) else blue_or_red
            pixels[y + 3 + lift, x] = [min(255, int(c * shade)) for c in colour] + [255]
    return Image.fromarray(pixels).resize((96, 60), Image.Resampling.NEAREST)


def crowd_frames(spec, cut, size, clean):
    people, scale, rail = spec["people"], spec["scale"], spec["rail_y"]
    calm = [load(cut, spec["sheet"], n + 1, scale, clean) for n in range(people)]
    loud = [load(cut, spec["sheet"], n + 1 + people, scale, clean) for n in range(people)]
    rng = random.Random(spec.get("seed", 1))
    count = size[0] // spec["spacing"] + 1
    order = []
    while len(order) < count:
        batch = list(range(people))
        rng.shuffle(batch)
        if order and batch[0] == order[-1]:
            batch.reverse()
        order += batch
    crowd = [
        (who, rng.randrange(CROWD_FRAMES), rng.random() < 0.5, rng.randrange(-7, 8), rng.randrange(14))
        for who in order[:count]
    ]
    for frame in range(CROWD_FRAMES):
        canvas = Image.new("RGBA", size)
        sticks = ImageDraw.Draw(canvas)
        for sign in spec.get("signs", []):
            x, y, w, h = sign["box"]
            sticks.rectangle((x + w // 2 - 2, y + h // 2, x + w // 2 + 2, rail - 1), fill=(226, 196, 150, 255))
        for i, (who, phase, flip, jitter, depth) in enumerate(crowd):
            beat = (frame + phase) % CROWD_FRAMES
            cheering = beat < 4 and i % 4 != 3
            bob = (0, -1, -3, -4)[beat] if cheering else beat // 2 % 2
            ground = rail + spec.get("sink", 52) + depth + bob
            place(canvas, (loud if cheering else calm)[who], 14 + i * spec["spacing"] + jitter, ground, flip=flip)
        pixels = np.asarray(canvas).copy()
        cut_at = np.full(size[0], rail)
        for left, right, top in spec.get("rail_steps", []):
            cut_at[left:right] = top  # posts stand higher than the rail, gates lower
        pixels[np.arange(size[1])[:, None] >= cut_at] = 0
        pixels[..., :3] = (pixels[..., :3] * np.array(spec.get("tint", [1, 1, 1]))).clip(0, 255).astype("uint8")
        canvas = Image.fromarray(pixels)
        draw = ImageDraw.Draw(canvas)
        for x in spec.get("flags", []):
            draw.rectangle((x, rail - 160, x + 4, rail - 1), fill=(120, 112, 140, 255))
            draw.rectangle((x, rail - 160, x + 2, rail - 1), fill=(196, 190, 205, 255))
            canvas.alpha_composite(us_flag(frame), (x + 5, rail - 160))
        yield canvas


def gag_frames(spec, cut, size, clean):
    """Yield each moment as {character name: its own canvas}, back to front."""
    total = len(spec["durations"])
    for actor in spec["actors"]:
        if len(actor["poses"]) != total:
            raise SystemExit(f"stage.json: {actor['name']}: needs {total} poses, one per duration")
    for frame in range(total):
        layers = {}
        for actor in spec["actors"]:
            canvas = layers.setdefault(actor["name"], Image.new("RGBA", size))
            pose = actor["poses"][frame]
            dx, dy = actor.get("nudge", {}).get(str(frame + 1), [0, 0])
            anchor = "centre" if pose in actor.get("centre_poses", []) else "feet"
            sprite = load(cut, actor["sheet"], pose, actor["scale"], clean)
            place(canvas, sprite, actor["x"] + dx, spec["feet_y"] + dy, anchor, actor.get("flip", False))
        yield layers


def runner_frames(spec, cut, clean):
    for frame in range(2):
        canvas = Image.new("RGBA", tuple(spec["strip"]))
        for actor in spec["actors"]:
            sprite = load(cut, actor["sheet"], actor["poses"][frame], actor["scale"], clean)
            place(canvas, sprite, actor["x"], spec["feet_y"] - frame * actor.get("bounce", 0), actor.get("anchor", "centre"))
        yield canvas


def stack(layers, size):
    canvas = Image.new("RGBA", size)
    for layer in layers:
        canvas.alpha_composite(layer)
    return canvas


def text_size(label):
    """Press Start 2P is one em wide per character, so the fit is arithmetic."""
    size = label["size"]
    return max(map(len, label["lines"])) * size + 12, round(len(label["lines"]) * size * 1.4) + 8


def with_boxes(labels):
    """Give each label that has "at" ([centre x, top]) a box that fits its text."""
    boxed = []
    for label in labels:
        if label.get("at"):
            width, height = text_size(label)
            x = max(SAFE[0] + 2, min(SAFE[2] - 2 - width, label["at"][0] - width // 2))
            label = {**label, "box": [x, label["at"][1], width, height + 8]}
        boxed.append(label)
    return boxed


def fit_error(label):
    needed, box = text_size(label), label["box"]
    if needed[0] > box[2] or needed[1] > box[3]:
        return f"{label['lines']} does not fit: it needs {needed[0]}x{needed[1]}, its box is {box[2]}x{box[3]}"
    return None


def label_faults(signs, labels, moments):
    """Return one line per fault, with the moments that show it."""
    faults = {}
    for number, layers in enumerate(moments, 1):
        shown = [item for item in signs + labels if number in item.get("frames", [number])]
        for index, label in enumerate(shown):
            x, y, w, h = label["box"]
            name, found = " ".join(label["lines"]), []
            if x < SAFE[0] or y < SAFE[1] or x + w > SAFE[2] or y + h > SAFE[3]:
                found.append(f"{name!r} is outside the safe area")
            if fit_error(label):
                found.append(fit_error(label))
            for other in shown[:index]:
                left, top, wide, high = other["box"]
                if x < left + wide and left < x + w and y < top + high and top < y + h:
                    found.append(f"{name!r} covers {' '.join(other['lines'])!r}")
            found += [
                f"{name!r} touches {actor}" for actor, layer in layers.items()
                if layer.getchannel("A").crop((x, y, x + w, y + h)).getbbox()
            ]
            for fault in found:
                faults.setdefault(fault, []).append(number)
    return [f"{fault} (moment {', '.join(map(str, numbers))})" for fault, numbers in faults.items()]


def draw_labels(canvas, labels, frame):
    draw = ImageDraw.Draw(canvas)
    for label in labels:
        if frame in label.get("frames", [frame]):
            x, y, w, h = label["box"]
            draw.rectangle((x, y, x + w, y + h), fill=label["fill"], outline="#1a1030", width=4)
            draw.multiline_text(
                (x + w / 2, y + h / 2), "\n".join(label["lines"]), fill=label["ink"],
                anchor="mm", align="center", font_size=label["size"],
            )


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("stage", type=Path)
    parser.add_argument("cut", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--plate", type=Path)
    args = parser.parse_args()
    stage = json.loads(args.stage.read_text())
    size = tuple(stage["size"])
    clean, actors = stage.get("clean", {}), stage["gags"]["actors"] + stage["runner"]["actors"]
    sheets = {stage["crowd"]["sheet"], *(actor["sheet"] for actor in actors)}
    unknown = {name for name in clean if name not in sheets and name.rpartition("_")[0] not in sheets}
    if unknown:
        sys.exit(f"stage.json: clean names sheets that nothing uses: {', '.join(sorted(unknown))}")
    signs, labels = with_boxes(stage["crowd"].get("signs", [])), with_boxes(stage["gags"]["labels"])
    args.out.mkdir(parents=True, exist_ok=True)
    moments = list(gag_frames(stage["gags"], args.cut, size, clean))
    frames = {
        "crowd": list(crowd_frames(stage["crowd"], args.cut, size, clean)),
        "gag": [stack(layers.values(), size) for layers in moments],
        "runner": list(runner_frames(stage["runner"], args.cut, clean)),
    }
    for name, images in frames.items():
        for number, image in enumerate(images, 1):
            image.save(args.out / f"{name}_{number}.png")
        print(f"{name}: {len(images)} frames {images[0].size}")
    for fault in label_faults(signs, labels, moments):
        print(f"check: {fault}")
    if args.plate:
        plate = Image.open(args.plate).convert("RGBA").resize(size)
        total = len(moments)
        top, bottom = SAFE[1], SAFE[3]
        sheet = Image.new("RGB", (size[0] * 2, (bottom - top) * -(-total // 2)))
        for i in range(total):
            shot = plate.copy()
            shot.alpha_composite(frames["crowd"][i % CROWD_FRAMES])
            shot.alpha_composite(frames["gag"][i])
            if i in (total // 4, total * 3 // 4):
                strip = frames["runner"][i // (total // 2 or 1) % 2]
                shot.alpha_composite(strip.crop((150, 0, 150 + size[0], strip.height)), (0, stage["runner"]["top"]))
            draw_labels(shot, signs + labels, i + 1)
            sheet.paste(shot.convert("RGB").crop((0, top, size[0], bottom)), (i % 2 * size[0], i // 2 * (bottom - top)))
        sheet.save(args.out / "preview.png")


if __name__ == "__main__":
    main()
