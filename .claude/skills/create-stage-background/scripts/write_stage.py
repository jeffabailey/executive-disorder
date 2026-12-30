#!/usr/bin/env python3
"""Write the Godot StageDefinition .tres for a stage built from stage.json.

    write_stage.py stage.json PROJECT_ROOT

The PNG frames must already be in content/stages/<stage_id>/.
"""
import json
import sys
from pathlib import Path


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    stage, root = json.loads(Path(sys.argv[1]).read_text()), Path(sys.argv[2])
    stage_id, gags, runner = stage["stage_id"], stage["gags"], stage["runner"]
    durations = {"crowd": [0.15] * 8, "gag": gags["durations"], "runner": [runner["frame_time"]] * 2}
    names = ["plate"] + [f"{kind}_{n + 1}" for kind, times in durations.items() for n in range(len(times))]
    missing = [n for n in names if not (root / f"content/stages/{stage_id}/{n}.png").is_file()]
    if missing:
        sys.exit(f"write_stage: missing frames: {', '.join(missing)}")
    ids = {name: number for number, name in enumerate(names, 3)}
    out = [
        f'[gd_resource type="Resource" script_class="StageDefinition" load_steps={len(names) + 10} format=3]\n',
        '[ext_resource type="Script" path="res://src/data/stage_definition.gd" id="1"]',
        '[ext_resource type="Script" path="res://src/data/stage_layer_definition.gd" id="2"]',
    ]
    for name, number in ids.items():
        out.append(f'[ext_resource type="Texture2D" path="res://content/stages/{stage_id}/{name}.png" id="{number}"]')
    for kind, times in durations.items():
        out.append(f'\n[sub_resource type="AnimatedTexture" id="anim_{kind}"]\nframes = {len(times)}')
        for n, seconds in enumerate(times):
            out.append(f'frame_{n}/texture = ExtResource("{ids[f"{kind}_{n + 1}"]}")\nframe_{n}/duration = {seconds}')
    still = "repeat_horizontally = false"
    layers = {
        "plate": (f'ExtResource("{ids["plate"]}")', (-32, 0), 6.0, still),
        "crowd": ('SubResource("anim_crowd")', (-32, 0), 12.0, still),
        "gag": ('SubResource("anim_gag")', (-32, 0), 24.0, still),
        "runner": (
            'SubResource("anim_runner")', (-1300, runner["top"]), 28.0,
            f'scroll_speed = Vector2({-runner["speed"]}, 0)',
        ),
    }
    for kind, (texture, (x, y), shift, extra) in layers.items():
        out.append(
            f'\n[sub_resource type="Resource" id="layer_{kind}"]\nscript = ExtResource("2")\ntexture = {texture}\n'
            f"position = Vector2({x}, {y})\n{extra}\nparallax_shift = {shift}"
        )
    out.append(f'\n[resource]\nscript = ExtResource("1")\nstage_id = &"{stage_id}"')
    out += [f"{key} = {json.dumps(stage[key])}" for key in ("display_name", "subtitle")]
    for key, value in stage["colors"].items():
        red, green, blue = (round(int(value[i : i + 2], 16) / 255, 3) for i in (1, 3, 5))
        out.append(f"{key} = Color({red}, {green}, {blue}, 1)")
    out.append(f'skyline_style = {json.dumps(stage["skyline_style"])}')
    refs = ", ".join(f'SubResource("layer_{kind}")' for kind in layers)
    out.append(f'background_layers = Array[ExtResource("2")]([{refs}])\ndraw_procedural_foreground = false\n')
    target = root / f"content/stages/{stage_id}.tres"
    target.write_text("\n".join(out))
    print(target)


if __name__ == "__main__":
    main()
