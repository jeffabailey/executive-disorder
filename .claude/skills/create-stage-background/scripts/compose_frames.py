#!/usr/bin/env python3
"""Build a stage's animation frames from cut sprites, as described by stage.json.

    compose_frames.py stage.json CUT_DIR OUT_DIR [--plate plate.png]

Writes OUT_DIR/crowd_N.png, gag_N.png and runner_N.png (transparent). With
--plate it also writes OUT_DIR/preview.png, a contact sheet of four moments
that includes stand-ins for the Canva text.
"""
import argparse
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

CROWD_FRAMES = 8


def load(cut, sheet, number, scale):
    """Shrink one sprite and give it a hard edge, like real sprite art."""
    image = Image.open(cut / f"{sheet}_{number}.png").convert("RGBa")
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


def crowd_frames(spec, cut, size):
    people, scale, rail = spec["people"], spec["scale"], spec["rail_y"]
    calm = [load(cut, spec["sheet"], n + 1, scale) for n in range(people)]
    loud = [load(cut, spec["sheet"], n + 1 + people, scale) for n in range(people)]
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


def gag_frames(spec, cut, size):
    total = len(spec["durations"])
    for actor in spec["actors"]:
        if len(actor["poses"]) != total:
            raise SystemExit(f"stage.json: {actor['name']}: needs {total} poses, one per duration")
    for frame in range(total):
        canvas = Image.new("RGBA", size)
        for actor in spec["actors"]:
            pose = actor["poses"][frame]
            dx, dy = actor.get("nudge", {}).get(str(frame + 1), [0, 0])
            anchor = "centre" if pose in actor.get("centre_poses", []) else "feet"
            sprite = load(cut, actor["sheet"], pose, actor["scale"])
            place(canvas, sprite, actor["x"] + dx, spec["feet_y"] + dy, anchor, actor.get("flip", False))
        yield canvas


def runner_frames(spec, cut):
    for frame in range(2):
        canvas = Image.new("RGBA", tuple(spec["strip"]))
        for actor in spec["actors"]:
            sprite = load(cut, actor["sheet"], actor["poses"][frame], actor["scale"])
            place(canvas, sprite, actor["x"], spec["feet_y"] - frame * actor.get("bounce", 0), actor.get("anchor", "centre"))
        yield canvas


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
    args.out.mkdir(parents=True, exist_ok=True)
    frames = {
        "crowd": list(crowd_frames(stage["crowd"], args.cut, size)),
        "gag": list(gag_frames(stage["gags"], args.cut, size)),
        "runner": list(runner_frames(stage["runner"], args.cut)),
    }
    for name, images in frames.items():
        for number, image in enumerate(images, 1):
            image.save(args.out / f"{name}_{number}.png")
        print(f"{name}: {len(images)} frames {images[0].size}")
    if args.plate:
        plate = Image.open(args.plate).convert("RGBA").resize(size)
        sheet = Image.new("RGB", (size[0] * 2, size[1] * 2))
        total = len(frames["gag"])
        for i, frame in enumerate((1, total // 3 + 1, total * 2 // 3 + 1, total)):
            shot = plate.copy()
            shot.alpha_composite(frames["crowd"][frame % CROWD_FRAMES])
            shot.alpha_composite(frames["gag"][frame - 1])
            strip = frames["runner"][i % 2]
            shot.alpha_composite(strip.crop((0, 0, size[0], strip.height)), (0, stage["runner"]["top"]))
            draw_labels(shot, stage["crowd"].get("signs", []), frame)
            draw_labels(shot, stage["gags"]["labels"], frame)
            sheet.paste(shot.convert("RGB"), (i % 2 * size[0], i // 2 * size[1]))
        sheet.save(args.out / "preview.png")


if __name__ == "__main__":
    main()
