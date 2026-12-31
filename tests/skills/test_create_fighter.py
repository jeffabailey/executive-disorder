"""create-fighter: sprite sheet, retouching, portrait, and .tres files from one fighter.json."""
import json
import re
import subprocess
import sys
from pathlib import Path

import pytest
from PIL import Image, ImageDraw

SKILL = Path(__file__).resolve().parents[2] / ".claude/skills/create-fighter"
STAGE_SCRIPTS = SKILL.parent / "create-stage-background/scripts"
EXAMPLE = json.loads((SKILL / "references/trump.fighter.json").read_text())
CELL_W, CELL_H, FEET_Y = 480, 420, 412
POSES = """IDLE_1 IDLE_2 WALK_1 WALK_2 WALK_3 JUMP CROUCH BLOCK KICK_1 KICK_2 SPECIAL_1 SPECIAL_2 HURT KNOCKED_OUT
WIN_1 WIN_2 PUNCH_1 PUNCH_2 GUT_HIT FALLING TIRED_1 TIRED_2 INTRO DEFEATED""".split()


def run(script, *args):
    command = [sys.executable, str(SKILL / "scripts" / script), *map(str, args)]
    return subprocess.run(command, capture_output=True, text=True, timeout=60)


@pytest.mark.parametrize("ours, theirs", [("cut_sheets.py", "cut_poses.py"), ("canva_transfer.py", "canva_transfer.py")])
def test_scripts_shared_with_the_stage_skill_are_the_same_file(ours, theirs):
    # Each skill installs alone, so each carries a copy. Change both together.
    assert (SKILL / "scripts" / ours).read_bytes() == (STAGE_SCRIPTS / theirs).read_bytes()


def spec(tmp_path, **changes):
    data = {**EXAMPLE, "fixes": {}, "poses": {}, "portrait": [0, 0, 60], **changes}
    data.pop("scale")
    path = tmp_path / "fighter.json"
    path.write_text(json.dumps(data))
    return path


@pytest.fixture(scope="module")
def cut(tmp_path_factory):
    """Sprites cut from a page laid out as references/canva.md describes."""
    root = tmp_path_factory.mktemp("fighter")
    page = Image.new("RGB", (1920, 1080), "#00ff00")
    draw = ImageDraw.Draw(page)
    for sheet in range(3):
        for n in range(8):
            left, top = sheet % 2 * 960 + 60 + n % 4 * 220, sheet // 2 * 540 + 30 + n // 4 * 260
            draw.rectangle((left, top, left + 80, top + 200), fill="#c02030", outline="#101010")
            draw.rectangle((left + 40, top + 20, left + 80, top + 60), fill="#2030c0")
    draw.rectangle((1300, 580, 1500, 1040), fill="#c02030", outline="#101010")
    page.save(root / "sheets.png")
    made = run("cut_sheets.py", root / "sheets.png", root / "cut", "--grid", "2x2",
               "--cell", "960x540", "--names", "move:2,action:2,extra:2,ref")
    assert made.returncode == 0, made.stderr
    assert len(list((root / "cut").glob("*.png"))) == 25
    return root / "cut"


@pytest.fixture(scope="module")
def built(cut, tmp_path_factory):
    root = tmp_path_factory.mktemp("built")
    result = run("build_fighter.py", spec(root), cut, root / "out")
    assert result.returncode == 0, result.stderr
    return root / "out"


@pytest.fixture
def game(tmp_path):
    root = tmp_path / "game"
    for folder in ("content/stages", "content/moves", "content/fighters", "src/actors"):
        (root / folder).mkdir(parents=True)
    (root / "content/stages/mar_a_lago.tres").write_text("")
    (root / "src/actors/fighter.gd").write_text(
        "enum Pose {\n\t" + ", ".join(POSES) + ",  # comment\n}\nconst SHEET_COLUMNS := 4\n"
        "const CELL_SIZE := Vector2(480, 420)\nconst CELL_FEET := Vector2(215, 412)\n")
    return root


def cell(sheet, pose):
    index = POSES.index(pose)
    x, y = index % 4 * CELL_W, index // 4 * CELL_H
    return sheet.crop((x, y, x + CELL_W, y + CELL_H))


def test_every_pose_stands_on_the_floor_line_and_airborne_poses_above_it(built):
    sheet = Image.open(built / "sheet.png")
    assert sheet.size == (CELL_W * 4, CELL_H * 6)
    for pose in POSES:
        bottom = cell(sheet, pose).getchannel("A").getbbox()[3]
        assert bottom < FEET_Y - 20 if pose in ("JUMP", "FALLING") else bottom == FEET_Y, pose
    assert Image.open(built / "portrait.png").size == (320, 320)


def test_erase_and_flip_change_only_the_named_sprite(cut, built, tmp_path):
    fixes = {"action_1": {"erase": [[[0, 0], [100, 0], [100, 80], [0, 80]]]}, "extra_1": {"flip": True}}
    result = run("build_fighter.py", spec(tmp_path, fixes=fixes), cut, tmp_path / "fixed")
    assert result.returncode == 0, result.stderr
    before, after = (Image.open(out / "sheet.png") for out in (built, tmp_path / "fixed"))
    changed = {p for p in POSES if cell(before, p).tobytes() != cell(after, p).tobytes()}
    assert changed == {"KICK_1", "PUNCH_1"}
    assert cell(after, "KICK_1").getchannel("A").getbbox()[1] > cell(before, "KICK_1").getchannel("A").getbbox()[1]


def test_match_moves_one_colour_to_the_move_sheet_and_leaves_the_rest(cut, tmp_path):
    drawn = tmp_path / "cut"
    drawn.mkdir()
    for path in cut.glob("*.png"):
        image = Image.new("RGBA", (100, 200), "#2030c0")
        image.paste("#b08020" if path.stem.startswith("move") else "#8c7a20", (0, 0, 100, 150))
        image.save(drawn / path.name)
    result = run("build_fighter.py", spec(tmp_path, match={"hue": [0.09, 0.17]}), drawn, tmp_path / "out")
    assert result.returncode == 0, result.stderr
    kick = cell(Image.open(tmp_path / "out/sheet.png"), "KICK_1")
    left, top, right, bottom = kick.getchannel("A").getbbox()
    cloth, boots = kick.getpixel(((left + right) // 2, top + 40)), kick.getpixel(((left + right) // 2, bottom - 20))
    assert all(abs(a - b) <= 2 for a, b in zip(cloth, (0xB0, 0x80, 0x20, 255), strict=True))
    assert all(abs(a - b) <= 2 for a, b in zip(boots, (0x20, 0x30, 0xC0, 255), strict=True))
    none = run("build_fighter.py", spec(tmp_path, match={"hue": [0.4, 0.45]}), drawn, tmp_path / "none")
    assert none.returncode != 0 and "match" in none.stderr and "Traceback" not in none.stderr


def test_build_refuses_a_pose_outside_its_cell_and_unknown_or_missing_sprites(cut, tmp_path):
    outside = run("build_fighter.py", spec(tmp_path, poses={"PUNCH_2": {"anchor": 3}}), cut, tmp_path / "a")
    assert outside.returncode != 0 and "PUNCH_2" in outside.stderr and not (tmp_path / "a/sheet.png").exists()
    unknown = run("build_fighter.py", spec(tmp_path, fixes={"kick_9": {}}), cut, tmp_path / "b")
    assert unknown.returncode != 0 and "kick_9" in unknown.stderr
    (tmp_path / "empty").mkdir()
    missing = run("build_fighter.py", spec(tmp_path), tmp_path / "empty", tmp_path / "c")
    assert missing.returncode != 0 and "extra_8" in missing.stderr


@pytest.mark.parametrize("bad", [{"poses": {"PUNCH_2": {"anchor": 3}}}, {"fixes": {"kick_9": {}}}])
def test_a_refused_build_leaves_no_older_sheet_to_install(cut, tmp_path, bad):
    out = tmp_path / "out"
    out.mkdir()
    for name in ("sheet.png", "portrait.png"):
        (out / name).write_bytes(b"older build")
    assert run("build_fighter.py", spec(tmp_path, **bad), cut, out).returncode != 0
    assert not (out / "sheet.png").exists() and not (out / "portrait.png").exists()


def test_write_makes_consistent_resources_with_typed_values(built, game, tmp_path):
    path = spec(tmp_path)
    result = run("write_fighter.py", path, built, game)
    assert result.returncode == 0, result.stderr
    fighter = (game / "content/fighters/trump.tres").read_text()
    declared = re.findall(r'^\[ext_resource .* path="res://(.*)" id="(\d+)"', fighter, re.M)
    assert set(re.findall(r'ExtResource\("(\d+)"\)', fighter)) == {number for _, number in declared}
    assert f"load_steps={len(declared) + 1} " in fighter
    assert all((game / name).exists() for name, _ in declared if name.startswith("content/"))
    assert "Texture2D" not in fighter and "content/stages/" not in fighter, "linked art would load with the whole roster"
    assert 'home_stage_id = &"mar_a_lago"' in fighter
    for name, art in (("sprite_sheet_path", "sheet"), ("portrait_path", "portrait")):
        assert f'{name} = "res://content/fighters/trump/{art}.png"' in fighter
        assert (game / f"content/fighters/trump/{art}.png").exists()
    assert 'fighter_id = &"trump"' in fighter and "walk_speed = 235.0" in fighter
    assert re.search(r"suit_color = Color\(0\.059, 0\.102, 0\.200, 1\)", fighter)
    assert 'attack_kind = "projectile"' in (game / "content/moves/maga_attack.tres").read_text()


@pytest.mark.parametrize("change, message", [("pose", "Pose order"), ("cell", "CELL_SIZE"), ("stage", "no stage"), ("kind", "attack_kind")])
def test_write_refuses_before_it_changes_the_game(built, game, tmp_path, change, message):
    path = spec(tmp_path, move={**EXAMPLE["move"], "attack_kind": "laser"}) if change == "kind" else spec(tmp_path)
    source = game / "src/actors/fighter.gd"
    if change == "pose":
        source.write_text(source.read_text().replace("INTRO, DEFEATED", "INTRO, TAUNT, DEFEATED"))
    elif change == "cell":
        source.write_text(source.read_text().replace("480, 420", "512, 420"))
    elif change == "stage":
        (game / "content/stages/mar_a_lago.tres").unlink()
    result = run("write_fighter.py", path, built, game)
    assert result.returncode != 0 and message in result.stderr
    assert not list((game / "content/fighters").iterdir()) and not list((game / "content/moves").iterdir())
