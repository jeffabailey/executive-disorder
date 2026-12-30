---
name: create-fighter-with-stage
description: Creates a new fighter together with its own home stage for the Godot game Executive Disorder, from one idea to a tested match, by running create-stage-background and create-fighter as one job. Use when the user wants a new fighter or character and also a new stage, arena, or background for them, or asks for a "complete" or "full" fighter. For only a fighter use create-fighter; for only a stage use create-stage-background.
metadata:
  version: "1.0.0"
---

# Create Fighter With Stage

This skill leads two others: `create-stage-background` and `create-fighter`, in the folders beside this one. Read both `SKILL.md` files and both `references/canva.md` files now. They hold the prompts, scripts, and limits; this file holds only the order and what the pair must share.

Use a separate scratch folder for each, `stage/` and `fighter/`: both skills write `sheets.png`, `cut/`, and `out/`.

## 1. Write the brief

Decide these together, so that the two halves look and joke like one set:

| Item | Rule |
|---|---|
| Ids | `fighter_id`, `move_id`, and `stage_id`, none of them already in `content/` |
| Look | The costume stands out against the stage: compare its main colour with the floor and railing |
| Place | One landmark tied to the fighter's public life, not used by another stage |
| Jokes | Five for the stage. The signature move, victory pose, and entrance use other moments, so no joke is told twice |

Show the user the brief in a few lines and continue; they can redirect you while the art is drawn. **Done when** every item in the table has a value.

## 2. Draw everything

1. In one turn, start the fighter's reference figure and all the stage images (plate, crowd, character sheets).
2. When the reference is right, start the three pose sheets in one turn.

Some Canva accounts accept all of these at once and others about one every 10 minutes, so use the error, not a fixed wait: `data must have required property 'jobId'` means wait 10 minutes and send that image again. **Done when** both skills' own tests for their drawings are met.

## 3. Finish the stage

Follow `create-stage-background` from "Export the plate and sheets" through "Wire it into the game". Leave the fighter's `home_stage` for the next step, because the fighter has no file yet. **Done when** `content/stages/<stage_id>.tres` exists and the import and smoke checks pass.

## 4. Finish the fighter

Follow `create-fighter` from "Export and cut" to its end, with `"home_stage": "<stage_id>"` in `fighter.json`. The stage must be in the game first: the fighter's file points to it. In `tests/content_catalog_smoke.gd`, also check that the fighter's `home_stage` has the new `stage_id`. **Done when** that skill's last step is done.

## 5. Verify the pair

Run the import, smoke, and scene checks from the game's `AGENTS.md`. Then record a match on the new stage:

```bash
godot --path . --script "${CLAUDE_SKILL_DIR}/scripts/capture_match.gd" --write-movie OUT/match.avi --fixed-fps 20 -- <fighter_id>
```

It picks the fighter as the opponent on the real select screen, stops with an error if the match opens on another stage, and records one full loop of the jokes at real speed, usually 20 to 30 seconds. It replaces the `capture_stage.gd` recording. Convert it with `ffmpeg -i OUT/match.avi -c:v libx264 -pix_fmt yuv420p match.mp4`.

**Done when** the checks and the recording exit 0 with no errors, you have looked at frames from the whole recording and seen every joke, the fighter is easy to see against the stage, and the user has this video and the one of the poses.

Report the brief, the Canva design links, the new files, the checks you ran, and any fault or dropped joke.
