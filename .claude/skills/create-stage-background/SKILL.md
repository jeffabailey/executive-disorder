---
name: create-stage-background
description: Creates an animated, looping, Street Fighter style stage background in Canva (backdrop, cheering crowd, joke characters with speech bubbles, a runner crossing) and wires it into the Godot game Executive Disorder as a playable stage. Use when the user wants a new stage, arena, or background for a fighter, or wants to change the jokes, crowd, or scenery of an existing one.
metadata:
  version: "1.1.0"
---

# Create Stage Background

The model picks the place and the jokes and writes the image prompts. Scripts do the rest from one file, `stage.json`: cut the art, compose the frames, write the Canva edit code, and write the Godot resource.

Canva pages are the animation frames, because the Canva connector cannot author motion. Godot plays the exported pages as `AnimatedTexture`. The look comes from the 1991 techniques: few held poses, short independent loops, parallax, and a hard pixel edge.

## Inputs

- The game's checkout. Read its `AGENTS.md` first: it names the Canva folder and where checks may run.
- A place, a fighter it belongs to, and any lines the user wants said. Pick the jokes yourself from well-known public moments, one visual idea each. Mock public conduct; leave out appearance, family, and tragedy.

Work in the scratch directory. `references/mar_a_lago.stage.json` is a complete, shipped example; copy it and change it.

## Workflow

### 1. Generate the art

List the Canva folder and reuse what fits. Then start every `generate-image` job in one turn, using the patterns in `references/canva.md`: one plate, one crowd sheet, and four or five character sheets, one of them a runner. **Done when** every job is `SUCCESS` and its preview shows the poses you asked for, in order.

### 2. Export the plate and sheets

Follow "Build the two designs" in `references/canva.md`. **Done when** `plate.png` (1344x720) and `sheets.png` (5760x3240) are on disk and both designs are in the project's Canva folder.

### 3. Cut the sheets

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/cut_poses.py" sheets.png cut --grid 3x2 --names fan,weather,eclipse,covfefe,golf,crowd:2
```

`crowd:2` means two rows. **Done when** each character sheet reports 4 sprites and the crowd 16, and `cut_contact.png` shows no holes, no green fringe, and no missing pieces. Note each sheet with a thin line or green patch under the feet, for `clean` in the next step.

### 4. Compose and look

Fill in `stage.json`, reading the railing from the rulers in `rail.png`, then compose:

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/plate_ruler.py" plate.png rail.png
python3 "${CLAUDE_SKILL_DIR}/scripts/compose_frames.py" stage.json cut out --plate plate.png
```

| Field | Effect |
|---|---|
| `crowd.rail_y`, `crowd.rail_steps` | Where the top of the railing hides the crowd; posts that stand higher or gates that sit lower, as `[left, right, top]` |
| `at` in a sign or label | `[centre x, top]`. The script sizes the box to the text; `box` sets it by hand |
| `clean.<sheet>`, or `clean.<sheet>_<number>` for one sprite | Clears floor shadows: below `band` (0.95 is the lowest 5%), shapes thinner than `size` px (odd, 5 for the crowd, 9 to 15 for others) go. `"green": true` also clears green patches |

Keep these screen limits (page pixels):

| Area | Limit |
|---|---|
| Score display and lower panel | cover y 0-122 and y 632-720; put no joke there |
| Side bleed | 32 px each side is off screen; keep text inside x 40-1304 |
| Fighters | about 150 px tall, feet at y 594, starting near x 450 and 890 |
| Joke characters | feet at y 572, 130-160 px tall, slightly smaller than the fighters |

Each `check:` line names a label that is off limits, too small for its text, over another, or touching a character. **Done when** no `check:` line is left that you did not intend, and `out/preview.png`, which has every moment, shows the jokes readable and the crowd standing behind the railing.

### 5. Put the frames in Canva

Follow "Upload and place the frames" in `references/canva.md`. Text goes in as native Canva text, so the user can edit a joke later. **Done when** the edit is committed and the transparent export is in `content/stages/<stage_id>/`, with `plate.png` beside it.

### 6. Wire it into the game

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/write_stage.py" stage.json <game checkout>
```

Set the fighter's `home_stage_id` to the stage ID in `content/fighters/<fighter>.tres`, and add the stage to `_check_art_stage` in `tests/content_catalog_smoke.gd`. No other list needs an entry.

### 7. Verify in the game

```bash
python3 "${CLAUDE_SKILL_DIR}/../create-fighter-with-stage/scripts/verify_game.py" <game checkout> OUT --stage <stage_id>
```

It runs the game's checks and records one full loop of the jokes. **Done when** it exits 0, you have seen every joke in `OUT/stage_frames.png`, and the user has `OUT/stage.mp4`.

## Change an existing stage

- **Words only:** edit the text in Canva, export the changed pages, replace those PNGs, then do step 7.
- **Poses, timing, or layout:** edit that stage's `stage.json` and restart from step 4. Timing alone needs only steps 6 and 7.

Report the Canva design links, the new files, the checks you ran, and any joke you had to drop.
