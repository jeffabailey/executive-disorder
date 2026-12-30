"""create-stage-background: cut, compose, Canva code, and .tres from one stage.json."""
import json
import re
import subprocess
import sys
from pathlib import Path

import pytest
from PIL import Image, ImageDraw

SKILL = Path(__file__).resolve().parents[2] / ".claude/skills/create-stage-background"
EXAMPLE = SKILL / "references/mar_a_lago.stage.json"
SHEETS = {"fan": 4, "weather": 4, "eclipse": 4, "covfefe": 4, "golf": 4, "crowd": 16}


def run(script, *args):
    command = [sys.executable, str(SKILL / "scripts" / script), *map(str, args)]
    return subprocess.run(command, capture_output=True, text=True, timeout=60)


@pytest.fixture(scope="module")
def built(tmp_path_factory):
    """Cut and compose the example stage from plain drawn stand-in sprites."""
    root = tmp_path_factory.mktemp("stage")
    sheets = Image.new("RGB", (1920, 1080), "#00ff00")
    draw = ImageDraw.Draw(sheets)
    for index, (name, count) in enumerate(SHEETS.items()):
        x, y = index % 3 * 640, index // 3 * 540
        rows, columns = (2, 8) if name == "crowd" else (1, 4)
        for n in range(count):
            left, top = x + 28 + n % columns * (600 // columns), y + 28 + n // columns * 170
            draw.rectangle((left, top, left + 36, top + 240 // rows), fill="#c02030", outline="#101010")
    sheets.save(root / "sheets.png")
    cut = run("cut_poses.py", root / "sheets.png", root / "cut", "--cell", "640x362",
              "--names", "fan,weather,eclipse,covfefe,golf,crowd:2")
    assert cut.returncode == 0, cut.stderr
    made = run("compose_frames.py", EXAMPLE, root / "cut", root / "out")
    assert made.returncode == 0, made.stderr
    return root


def test_cut_finds_every_pose_and_removes_the_background(built):
    for name, count in SHEETS.items():
        assert len(list((built / "cut").glob(f"{name}_*.png"))) == count
    colours = Image.open(built / "cut/fan_1.png").convert("RGBA").getcolors()
    assert not [c for _, c in colours if c[3] and c[1] > 150]


def test_figures_drawn_close_together_are_cut_apart_and_keep_their_loose_pieces(tmp_path):
    sheet = Image.new("RGB", (640, 362), "#00ff00")
    draw = ImageDraw.Draw(sheet)
    # The second figure starts 12 px after the first; a small hat floats 12 px above it.
    for box in ((40, 80, 140, 300), (152, 80, 252, 300), (190, 48, 220, 68), (400, 80, 500, 300)):
        draw.rectangle(box, fill="#c02030", outline="#101010")
    sheet.save(tmp_path / "sheets.png")
    result = run("cut_poses.py", tmp_path / "sheets.png", tmp_path / "cut", "--grid", "1x1", "--cell", "640x362", "--names", "pair")
    assert result.returncode == 0, result.stderr
    sizes = [Image.open(tmp_path / f"cut/pair_{n}.png").size for n in (1, 2, 3)]
    assert len(list((tmp_path / "cut").iterdir())) == 3
    assert all(90 <= width <= 101 for width, _ in sizes)
    assert sizes[1][1] > 245 and sizes[0][1] < 225 and sizes[2][1] < 225


def test_frames_have_stage_sizes_and_the_crowd_stops_at_the_rail(built):
    stage = json.loads(EXAMPLE.read_text())
    assert len(list((built / "out").glob("*.png"))) == 8 + len(stage["gags"]["durations"]) + 2
    crowd = Image.open(built / "out/crowd_1.png")
    assert crowd.size == tuple(stage["size"])
    lowest = max([stage["crowd"]["rail_y"]] + [step[2] for step in stage["crowd"]["rail_steps"]])
    assert crowd.getchannel("A").getbbox()[3] <= lowest
    assert Image.open(built / "out/runner_1.png").size == tuple(stage["runner"]["strip"])


def canva_inputs(tmp_path, stage):
    names = [f"crowd_{n}" for n in range(1, 9)] + [f"gag_{n}" for n in range(1, 9)] + ["runner_1", "runner_2"]
    (tmp_path / "stage.json").write_text(json.dumps(stage))
    (tmp_path / "pages.json").write_text(json.dumps([f"P{n}" for n in range(19)]))
    (tmp_path / "media.json").write_text(json.dumps({name: f"M_{name}" for name in names}))
    return [tmp_path / f"{name}.json" for name in ("stage", "pages", "media")]


def test_canva_code_places_each_frame_on_its_page(tmp_path):
    result = run("canva_code.py", *canva_inputs(tmp_path, json.loads(EXAMPLE.read_text())))
    assert result.returncode == 0, result.stderr
    pairs = re.findall(r'\["(P\d+)", ?"(M_\w+)"', result.stdout)
    assert pairs[0] == ("P1", "M_crowd_1") and pairs[8] == ("P9", "M_gag_1") and pairs[-1] == ("P18", "M_runner_2")


def test_canva_code_refuses_text_wider_than_its_box(tmp_path):
    stage = json.loads(EXAMPLE.read_text())
    stage["gags"]["labels"][0]["lines"] = ["FAR TOO LONG FOR THIS BOX"]
    result = run("canva_code.py", *canva_inputs(tmp_path, stage))
    assert result.returncode != 0 and "FAR TOO LONG" in result.stderr


def test_write_stage_references_every_frame_and_names_missing_ones(built, tmp_path):
    frames = tmp_path / "content/stages/mar_a_lago"
    frames.mkdir(parents=True)
    refused = run("write_stage.py", EXAMPLE, tmp_path)
    assert refused.returncode != 0 and "plate" in refused.stderr
    for png in (built / "out").glob("*.png"):
        (frames / png.name).write_bytes(png.read_bytes())
    Image.new("RGB", (1344, 720)).save(frames / "plate.png")
    assert run("write_stage.py", EXAMPLE, tmp_path).returncode == 0
    text = (tmp_path / "content/stages/mar_a_lago.tres").read_text()
    declared = set(re.findall(r'^\[ext_resource .* id="(\d+)"', text, re.M))
    assert set(re.findall(r'ExtResource\("(\d+)"\)', text)) == declared
    assert int(re.search(r"load_steps=(\d+)", text).group(1)) == len(re.findall(r"^\[(?:ext|sub)_resource", text, re.M)) + 1
    assert len(re.findall(r'^\[ext_resource type="Texture2D"', text, re.M)) == 19


TRANSFER = "canva_transfer.py"


def test_transfer_reports_a_missing_export_without_printing_urls(tmp_path):
    log = tmp_path / "log.jsonl"
    log.write_text('{"x":"https://export-download.canva.com/a/DOTHER/0001-ab.png?X-Amz-Signature=secret"}')
    result = run(TRANSFER, "download", log, "DWANTED", tmp_path / "out", "plate")
    assert result.returncode != 0
    assert "DWANTED" in result.stderr and "secret" not in result.stdout + result.stderr
