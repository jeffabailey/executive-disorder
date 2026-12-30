"""verify_game.py: runs every check and recording, and fails when one of them does."""
import os
import subprocess
import sys
from pathlib import Path

import pytest
from PIL import Image

SKILLS = Path(__file__).resolve().parents[2] / ".claude/skills"
SCRIPT = SKILLS / "create-fighter-with-stage/scripts/verify_game.py"
GODOT = """#!/bin/sh
echo "$@" >> "$CALLS"
case "$*" in *"$BAD"*) [ -n "$BAD" ] && { echo "ERROR: broken thing"; exit $BAD_EXIT; };; esac
while [ $# -gt 0 ]; do [ "$1" = --write-movie ] && echo movie > "$2"; shift; done
exit 0
"""
FFMPEG = "#!/bin/sh\nfor last; do :; done\ncase \"$last\" in *.png) cp \"$PNG\" \"$last\";; *) echo made > \"$last\";; esac\n"


@pytest.fixture
def verify(tmp_path):
    tools, game = tmp_path / "bin", tmp_path / "game"
    tools.mkdir()
    game.mkdir()
    (game / "project.godot").write_text("")
    for name, text in (("godot", GODOT), ("ffmpeg", FFMPEG)):
        (tools / name).write_text(text)
        (tools / name).chmod(0o755)

    page = Image.new("RGB", (40, 90))
    page.paste("#c02030", (0, 0, 20, 30))  # one frame, then empty rows
    page.save(tmp_path / "page.png")

    def call(*args, bad="", bad_exit=0, path=None):
        env = {**os.environ, "PATH": path or f"{tools}:/usr/bin:/bin", "CALLS": str(tmp_path / "calls"), "PNG": str(tmp_path / "page.png"), "BAD": bad, "BAD_EXIT": str(bad_exit)}
        return subprocess.run([sys.executable, str(SCRIPT), str(game), str(tmp_path / "out"), *args],
                              capture_output=True, text=True, timeout=60, env=env)
    return call


def test_all_checks_and_recordings_run_after_the_import(verify, tmp_path):
    result = verify("--fighter", "teddy", "--opponent", "trump", "--match", "teddy", "--stage", "yosemite_valley")
    assert result.returncode == 0, result.stdout + result.stderr
    calls = (tmp_path / "calls").read_text().splitlines()
    assert "--import" in calls[0] and len(calls) == 6
    for name in ("fighter", "match", "stage"):
        assert (tmp_path / f"out/{name}.mp4").exists()
        assert Image.open(tmp_path / f"out/{name}_frames.png").size == (40, 30)
        assert not (tmp_path / f"out/{name}.avi").exists()
    assert any("capture_fighter.gd" in c and c.endswith("-- teddy trump") for c in calls)


@pytest.mark.parametrize("bad, bad_exit, name", [
    ("content_catalog_smoke", 1, "smoke"), ("--quit-after", 0, "scene"), ("capture_match", 1, "match"), ("--import", 0, "import")])
def test_one_failure_or_logged_error_fails_the_run_and_is_named(verify, bad, bad_exit, name):
    result = verify("--match", "teddy", bad=bad, bad_exit=bad_exit)
    assert result.returncode == 1
    failed = [line for line in result.stdout.splitlines() if line.startswith("FAIL")]
    assert len(failed) == 1 and name in failed[0] and "broken thing" in failed[0]


def test_a_failed_recording_leaves_no_older_video(verify, tmp_path):
    assert verify("--match", "teddy").returncode == 0
    assert verify("--match", "teddy", bad="capture_match", bad_exit=1).returncode == 1
    assert not (tmp_path / "out/match.mp4").exists()


def test_missing_tools_are_named_in_one_line(verify):
    result = verify("--match", "teddy", path="/nonexistent")
    assert result.returncode != 0 and "godot" in result.stderr and "Traceback" not in result.stderr


def test_every_skill_points_to_the_script():
    for skill in ("create-fighter", "create-stage-background"):
        assert "${CLAUDE_SKILL_DIR}/../create-fighter-with-stage/scripts/verify_game.py" in (SKILLS / skill / "SKILL.md").read_text()
