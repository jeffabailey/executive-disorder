---
name: create-fighter
description: Creates a playable fighter for the Godot game Executive Disorder, with a Street Fighter II style caricature drawn in Canva (24 poses with matching facial expressions, plus a portrait), a signature move, and the resource files that put it on the roster. Use when the user wants a new fighter or character, or wants to redraw or add detail to an existing fighter's poses, face, or costume.
metadata:
  version: "1.0.1"
---

# Create Fighter

The model picks the persona and writes the image prompts. Scripts do the rest from one file, `fighter.json`: clean the drawings, lay out the sprite sheet and portrait, and write the Godot resources.

Needs the Canva connector, `numpy`, and `Pillow`.

## Inputs

- The game's checkout. Read its `AGENTS.md` first: it names the Canva folder and where checks may run.
- A public figure or an invented character, and any traits the user wants. Choose the rest yourself:
  - **Costume:** one exaggerated signature item readable at 150 px tall, such as a tan suit or gold cuffs, plus two or three smaller details.
  - **Signature move:** a pun on a well-known public moment. It is a `projectile` or a `sweep`, the two kinds the game has.
  - **Victory pose and entrance:** a famous gesture for each.

  Mock public conduct; leave out family and tragedy. Draw private people only as invented characters.
- A home stage in `content/stages/`. If the fighter needs a new one, finish it first with `create-stage-background`.

Work in the scratch directory. `references/trump.fighter.json` is a complete, shipped example; copy it and change it.

## Workflow

### 1. Draw the reference

Generate one figure with the reference prompt in `references/canva.md`, and look at it at full size. Every later drawing copies its face and clothes, so fix it now. **Done when** the persona is recognisable without a name, and each costume detail you chose is visible.

### 2. Draw the three pose sheets

Use the sheet prompts in `references/canva.md`, with the reference attached. Canva accepts about one image every 10 minutes, so tell the user the drawing takes about 40 minutes and write `fighter.json` while you wait. **Done when** each sheet shows 8 separate figures in the listed order, all facing right, each face matching its action.

### 3. Export and cut

Follow "Lay out and export" in `references/canva.md`, then:

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/cut_sheets.py" sheets.png cut --grid 2x2 --cell 1920x1080 --names move:2,action:2,extra:2,ref
```

**Done when** it reports 8, 8, 8, and 1 sprites.

### 4. Build and retouch

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/build_fighter.py" fighter.json cut out
```

Look at `out/preview.png` and `out/portrait.png` at full size, cell by cell. Drawings usually have a few faults: an extra hand, a stray blob, a figure falling the wrong way. Correct them in `fighter.json` and build again:

| Field | Effect |
|---|---|
| `fixes.<sprite>.erase` | Clears polygons. Read the coordinates from the rulers in `out/cuts_<sheet>.png` |
| `fixes.<sprite>.paint` | Covers a polygon (`area`) with texture from the same sprite, copied from the 30 px square at `from` |
| `fixes.<sprite>.flip` | Mirrors a figure drawn facing left |
| `poses.<POSE>` | `anchor` (0 to 1 across the figure) sits on the red line; `lift` raises it off the floor |
| `scale`, `sheet_scale.<sheet>` | Size of everything, or of one sheet drawn at a different size |
| `portrait` | `[left, top, size]` of a square on the reference figure |
| `key` | `green` or `magenta`, the background colour used |

Redraw a sheet when a pose is wrong rather than flawed. **Done when** the script exits 0 and in every cell the feet are on the white line, the body is on the red line, the head keeps one size between standing poses, and no fault is left.

### 5. Put it in the game

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/write_fighter.py" fighter.json out <game checkout>
```

`fighter` and `move` take any exported field of `src/data/fighter_definition.gd` and `src/data/special_move_definition.gd`. Keep the numbers near the existing fighters' numbers, and trade one strength for one weakness. The palette fields must match the art: menus and effects use them.

If the script says the pose list or cell layout differs, the game has changed. Update `POSES` and the cell constants in `build_fighter.py` and the prompts to match, then build again.

Add a `_check_fighter_art` call for the new fighter in `tests/content_catalog_smoke.gd`. No roster list needs an entry.

### 6. Verify in the game

Run the import, smoke, and scene checks from the game's `AGENTS.md`. Then record the fighter going through its poses:

```bash
godot --path . --script "${CLAUDE_SKILL_DIR}/scripts/capture_fighter.gd" --write-movie OUT/fighter.avi --fixed-fps 20 -- <fighter_id> <opponent_id>
```

It stops by itself after 21 seconds. Convert it with `ffmpeg -i OUT/fighter.avi -c:v libx264 -pix_fmt yuv420p fighter.mp4`. **Done when** the checks exit 0 with no errors, you have looked at frames from the whole recording (walk, jump, block, kick, punch, special, both hits, tired, win, knockout, defeat), and the user has the video.

### 7. Save the source in Canva

Add `out/sheet.png` as a 1920x2520 page and `out/portrait.png` as a 320x320 page to the fighter's design, as described in `references/canva.md`. **Done when** the design is in the project's Canva folder with both pages.

## Change an existing fighter

- **Numbers or move:** edit the `.tres` files directly.
- **Poses or faces:** find the fighter's design in the Canva folder, redraw only the sheet that holds the pose, using the same reference image, and restart from step 3.

Report the Canva design link, the new files, the checks you ran, and any fault still visible in the art.
