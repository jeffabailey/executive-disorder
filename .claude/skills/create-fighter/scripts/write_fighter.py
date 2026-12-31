#!/usr/bin/env python3
"""Install a built fighter in the game: art, move resource, and fighter resource.

    write_fighter.py fighter.json OUT GAME

Refuses when the game's pose list or cell layout no longer matches build_fighter.py.
"""
import argparse
import json
import re
import shutil
import sys
from pathlib import Path

from PIL import Image

sys.dont_write_bytecode = True
from build_fighter import CELL_H, CELL_W, COLUMNS, FEET_X, FEET_Y, POSES  # noqa: E402

ATTACK_KINDS = ("projectile", "sweep")
COLOURS = ("suit_color", "accent_color", "skin_color", "hair_color", "tie_color", "headwear_color")


def layout_error(source):
    """Compare fighter.gd with this skill's layout; return a message or None."""
    enum = re.search(r"enum Pose \{(.*?)\}", source, re.S)
    poses = re.findall(r"\w+", re.sub(r"#.*", "", enum.group(1))) if enum else []
    if poses != [row[0] for row in POSES]:
        return f"Pose order differs: the game has {len(poses)} poses, this skill builds {len(POSES)}"
    compact = source.replace(" ", "")
    for wanted in (f"SHEET_COLUMNS:={COLUMNS}\n", f"CELL_SIZE:=Vector2({CELL_W},{CELL_H})", f"CELL_FEET:=Vector2({FEET_X},{FEET_Y})"):
        if wanted not in compact:
            return f"the game no longer has {wanted.strip()}"
    return None


def value(field, item):
    if field in COLOURS or field == "effect_color":
        red, green, blue = (int(item.lstrip("#")[i : i + 2], 16) / 255 for i in (0, 2, 4))
        return f"Color({red:.3f}, {green:.3f}, {blue:.3f}, 1)"
    if field.endswith("_id"):
        return f"&{json.dumps(item)}"
    return json.dumps(item, ensure_ascii=False)


def resource(script_class, externals, fields):
    lines = [f'[gd_resource type="Resource" script_class="{script_class}" load_steps={len(externals) + 1} format=3]', ""]
    lines += [f'[ext_resource type="{kind}" path="res://{path}" id="{n}"]' for n, (kind, path) in enumerate(externals, 1)]
    lines += ["", "[resource]", 'script = ExtResource("1")']
    return "\n".join([*lines, *(f"{name} = {text}" for name, text in fields), ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("spec", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("game", type=Path)
    args = parser.parse_args()
    spec = json.loads(args.spec.read_text())
    fighter, move = dict(spec["fighter"]), dict(spec["move"])
    fighter_id, move_id, stage_id = fighter["fighter_id"], move["move_id"], fighter.pop("home_stage")
    problems = [f"{name!r} is not a lower_snake_case id" for name in (fighter_id, move_id, stage_id) if not re.fullmatch(r"[a-z][a-z0-9_]*", name)]
    if move["attack_kind"] not in ATTACK_KINDS:
        problems.append(f"attack_kind must be one of {', '.join(ATTACK_KINDS)}")
    if not problems and not (args.game / f"content/stages/{stage_id}.tres").exists():
        problems.append(f"no stage content/stages/{stage_id}.tres")
    source = args.game / "src/actors/fighter.gd"
    problem = layout_error(source.read_text()) if source.exists() else f"{source} not found"
    if problem:
        problems.append(problem)
    sheet = args.out / "sheet.png"
    wanted = (CELL_W * COLUMNS, CELL_H * (len(POSES) // COLUMNS))
    if not sheet.exists() or Image.open(sheet).size != wanted or not (args.out / "portrait.png").exists():
        problems.append("run build_fighter.py first: sheet.png or portrait.png is missing or has the wrong size")
    if problems:
        sys.exit("write_fighter: " + "; ".join(problems))

    art = args.game / "content/fighters" / fighter_id
    art.mkdir(parents=True, exist_ok=True)
    for name in ("sheet.png", "portrait.png"):
        shutil.copyfile(args.out / name, art / name)
    move_path, fighter_path = f"content/moves/{move_id}.tres", f"content/fighters/{fighter_id}.tres"
    (args.game / move_path).write_text(resource(
        "SpecialMoveDefinition", [("Script", "src/data/special_move_definition.gd")], [(k, value(k, v)) for k, v in move.items()]))
    externals = [
        ("Script", "src/data/fighter_definition.gd"), ("Resource", move_path),
    ]
    # The art and the stage go in by name, so the catalog can list hundreds of fighters without loading them.
    fields = [(k, value(k, v)) for k, v in fighter.items()] + [
        ("special_move", 'ExtResource("2")'),
        ("home_stage_id", f'&"{stage_id}"'),
        ("sprite_sheet_path", f'"res://content/fighters/{fighter_id}/sheet.png"'),
        ("portrait_path", f'"res://content/fighters/{fighter_id}/portrait.png"'),
    ]
    (args.game / fighter_path).write_text(resource("FighterDefinition", externals, fields))
    print(f"wrote {fighter_path}, {move_path}, content/fighters/{fighter_id}/sheet.png and portrait.png")


if __name__ == "__main__":
    main()
