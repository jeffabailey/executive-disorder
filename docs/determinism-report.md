# Determinism Report

**Skills:** create-fighter-with-stage, create-fighter, create-stage-background  ·  **Window:** 30 days, all projects  ·  **Baseline:** 2026-12-30T19:33:49Z, `docs/determinism-baseline.json`

## Baseline

| Skill | Description | Body | References | Runs | API calls per run | Tool-result tok per run | Cost-eq per run | Total cost-eq |
|---|---|---|---|---|---|---|---|---|
| create-fighter-with-stage | 106 | 803 | 0 | 2 | 13 | 53,771 | 584,873 | 1,169,746 |
| create-fighter | 97 | 1,336 | 1,593 | 1 | 11 | 11,220 | 332,871 | 332,871 |
| create-stage-background | 93 | 1,072 | 1,879 | 2 | 0.5 | 1,955 | 29,290 | 58,581 |

- All runs come from one session on one project, over one day. The rate per 30 days is therefore weak.
- The per-run counts are too low. They hold about 38 API calls, but the session made 366, and other work in the session cannot be separated. Do not read 0.5 calls per stage run as the real cost.
- Canva `read-design` returned 1,175,622 characters (about 294k tokens) in 44 calls. Most of that is an editing guide, sent again each time a transaction opens.
- The scratch folders of the three stage builds (Lincoln, Washington, Roosevelt) each hold programs written during the run. The inline-code column reads 0, so the script did not count them.

**Price used below:** 45,000 cost-eq per API call (584,873 / 13). The session as a whole gives about 40,300, so the figure is reasonable. "Turns" are halved where commands may have run in parallel. The rate is 3 builds per 30 days, one for each build seen.

## Candidates

| # | Skill | Step → change | Evidence | Est. savings / 30 days | Effort | Confidence |
|---|---|---|---|---|---|---|
| 1 | create-fighter | Add the two art pages in the first Canva edit (wording only, no script) | an extra open, edit and commit seen in the Roosevelt run | ~270k cost-eq | S | 6/10 |
| 2 | create-stage-background | Review sheets → extend `cut_poses.py` and `compose_frames.py` | the same two programs in 3 of 3 builds | ~135k cost-eq | S | 9/10 |
| 3 | create-stage-background | Remove floor shadows → `clean` field in `stage.json` | a program in 3 of 3 builds | ~68k cost-eq | M | 8/10 |
| 4 | create-stage-background | Size and check the speech bubbles → extend `compose_frames.py` | a sizing helper in 2 of 3 builds; one redo | ~68k cost-eq | M | 7/10 |
| 5 | all three | Checks, recording, video → one `verify_game.py` | typed by hand, twice in the Roosevelt run | ~68k cost-eq | M | 6/10 |
| 6 | create-fighter | Match one colour between pose sheets → `match` field in `fighter.json` | two programs in 1 of 3 builds | ~45k cost-eq | M | 5/10 |

### 1. create-fighter: Canva pages
- **Now:** (`references/canva.md:46` and `:56`) the design is edited in "Lay out and export". Later, "Move files" opens it to add two empty pages, commits, and opens it again to place the art.
- **Change:** add the 1920x2520 and 320x320 pages in the first edit. The later step then opens the design once. No script can do this, because only the model can call the Canva connector.
- **Stays with the model:** the look at the finished pages.
- **Savings estimate:** 2 turns × 45,000 × 3 runs = 270,000.
- **Verify:** `read-design` calls per fighter fall by one; `compare` shows fewer tool-result tokens.

### 2. create-stage-background: review sheets
- **Now:** (`SKILL.md:37` and `:41`) step 3 asks for a contact sheet and step 4 asks for a measurement of the railing, but no script makes either picture. `preview.png` shows 4 of the 8 moments, so a second program drew all 8. That program is byte-identical in the three builds. The contact-sheet program differs only in the sheet names.
- **Script:** `cut_poses.py` also writes `contact.png`. `compose_frames.py` shows all 8 moments in `preview.png`, and a `--rail` option writes the railing with a ruler. Each prints one more line.
- **Stays with the model:** whether a cut has a hole, and where the railing is.
- **Savings estimate:** 2 programs × 0.5 turn × 45,000 × 3 = 135,000. This includes about 420 output tokens per run.
- **Verify:** tests for the picture sizes and the 8 moments; no `contact.py` or `all.py` in the next build.

### 3. create-stage-background: floor shadows
- **Now:** (between `SKILL.md:37` and `:41`; the text does not mention it) thin shadow lines stay under some characters after the cut. Each build had its own `clean.py`, with the same method and different numbers.
- **Script:** `compose_frames.py` reads `"clean": {"bear": {"band": 0.95, "size": 9}}` from `stage.json` and removes thin or green pieces in that band.
- **Stays with the model:** which characters need it, and the numbers.
- **Savings estimate:** 0.5 turn × 45,000 × 3 = 67,500.
- **Verify:** a test with a figure on a thin line: the line goes and the feet stay.

### 4. create-stage-background: speech bubbles
- **Now:** (`SKILL.md:41`, `:56`) the model works out each box from the text length. `canva_code.py` finds text that is too wide, but only after the upload. Nothing finds a bubble that touches a character; this caused a redo in the Roosevelt build.
- **Script:** a label can give a centre and a top instead of a box, and the script works out the size. It then prints one line for each bubble that leaves the safe area, covers another bubble, or touches a character.
- **Stays with the model:** the jokes, and whether an overlap is acceptable.
- **Savings estimate:** 0.5 turn × 45,000 × 3 = 67,500. The larger gain is that faults show before the upload.
- **Verify:** tests with one good label and one of each fault.

### 5. All three: verification
- **Now:** (`create-fighter-with-stage/SKILL.md:44`, `create-fighter/SKILL.md:81`, `create-stage-background/SKILL.md:72`) the model types the import, smoke, scene and skill-test commands, one or two recordings, the video conversion, and a sheet of frames to look at.
- **Script:** `verify_game.py <fighter_id|stage_id> OUT` runs the import, then the rest in parallel with a time limit. It searches the logs for errors, writes the videos and frame sheets, prints one line for each check, and exits 1 on a failure.
- **Stays with the model:** the look at the frames.
- **Savings estimate:** 0.5 turn × 45,000 × 3 = 67,500. In the Roosevelt run each pass was already one turn, so the real saving can be smaller. The gain is that no check is missed.
- **Verify:** run it on Roosevelt, and on a copy with a broken resource, which must exit 1.

### 6. create-fighter: colour match
- **Now:** (`SKILL.md:53`; the text does not mention it) the action sheet came back with a more olive uniform, and two programs corrected it.
- **Script:** `build_fighter.py` reads `"match": {"hue": [0.09, 0.17]}` and moves that colour on the other sheets to the median of the move sheet.
- **Stays with the model:** whether the sheets differ, and which colour to match.
- **Savings estimate:** 1 turn × 45,000 × 1 run = 45,000.
- **Verify:** a test with two sheets in different shades; colours outside the range do not change.

## Not candidates

- **Smoke-test lines for a new fighter or stage:** a fixed edit, but about 250 output tokens per run, below the 5,000 threshold.
- **Image jobs and upload URLs (103 calls each):** these are Canva connector calls, and a script cannot make them.
- **Splitting Washington's joined figures by hand:** already fixed in the cutting scripts (`ca7b1da`).
- **Identical copies of the cutting and transfer scripts:** no token cost, and a test keeps them the same.
- **Brief, jokes, image prompts, retouch choices, looking at art:** judgment.
- **create-fighter-with-stage:** its text is order and judgment; only candidate 5 applies.

## After

All six candidates are applied. Load cost is measured; `compare` ran at 2026-12-30T20:04:32Z.

| Skill | Version | Body tokens | Reference tokens | Scripts |
|---|---|---|---|---|
| create-fighter | 1.0.2 → 1.1.0 | 1,336 → 1,348 (+12) | 1,593 → 1,623 (+30) | 5 → 6 |
| create-fighter-with-stage | 1.0.0 → 1.1.0 | 803 → 752 (-51) | 0 | 1 → 2 |
| create-stage-background | 1.0.3 → 1.1.0 | 1,072 → 1,193 (+121) | 1,879 | 6 → 7 |

Use cost per run: **not measured yet** for all three skills. No run has started since the baseline.

| Item | Measured now | Estimated per run | Estimated per 30 days |
|---|---|---|---|
| 1. Canva pages in the first edit | reference +30 tokens | 2 turns fewer | ~270k cost-eq |
| 2. Review sheets → `cut_poses.py`, `compose_frames.py`, `plate_ruler.py` | about 20 tokens more output; body +121 for items 2, 3 and 4 together | 1 turn fewer | ~135k cost-eq |
| 3. Floor shadows → `clean` in `stage.json` | no output; Lincoln and Roosevelt frames identical to the hand-made ones | 0.5 turn fewer | ~68k cost-eq |
| 4. Speech bubbles → `at` and `check:` lines | no output without a fault, about 15 tokens for each fault | 0.5 turn fewer | ~68k cost-eq |
| 5. Verification → `verify_game.py` | about 130 tokens of output for two recordings | 0.5 turn fewer | ~68k cost-eq |
| 6. Colour match → `match` in `fighter.json` | no output; Roosevelt sheet within 1 colour step of the hand-made one | 1 turn fewer, when needed | ~45k cost-eq |

- `plate_ruler.py` is its own script, not a `--rail` option, because the railing is measured before `stage.json` is complete.
- One Washington boat sprite also needed a patch erased by hand. The `clean` setting does not do that.

To replace the estimates with measurements after the skills have run again:

```bash
python3 ~/Projects/skills/src/the-deterministic-maker/scripts/measure_skills.py compare docs/determinism-baseline.json
```
