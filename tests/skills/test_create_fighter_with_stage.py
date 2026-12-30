"""create-fighter-with-stage: the steps it borrows from the two other skills must exist."""
import re
from pathlib import Path

import pytest

SKILLS = Path(__file__).resolve().parents[2] / ".claude/skills"
TEXT = (SKILLS / "create-fighter-with-stage/SKILL.md").read_text()


@pytest.mark.parametrize("skill, first", [
    ("create-stage-background", "Export the plate and sheets"),
    ("create-stage-background", "Wire it into the game"),
    ("create-fighter", "Export and cut"),
])
def test_steps_named_in_the_text_are_headings_of_the_other_skill(skill, first):
    assert f'"{first}"' in TEXT
    assert re.search(rf"^### \d+\. {re.escape(first)}$", (SKILLS / skill / "SKILL.md").read_text(), re.M)


def test_the_recording_script_in_the_text_exists():
    for name in re.findall(r"CLAUDE_SKILL_DIR}/([\w/.]+)", TEXT):
        assert (SKILLS / "create-fighter-with-stage" / name).is_file()
