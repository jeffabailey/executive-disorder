# Architecture brief: solo run

**Status:** Accepted (2026-12-30). Decisions and reasons: [ADR-001](../product/architecture/adr-001-load-fighter-art-on-demand.md) (art on demand) and [ADR-002](../product/architecture/adr-002-solo-run.md) (run rules). Checked model: [`gauntlet_run.qnt`](gauntlet_run.qnt).

## Result

In solo mode the player fights every other fighter, each on their home stage. Limited continues allow another try after a loss. After the last win, a congratulations screen shows every beaten fighter. The game must work the same way with 6 fighters and with hundreds.

## Flow

```text
TITLE ──no save──────────────► SELECT ──► VERSUS ──► MATCH
  │                              ▲          ▲          │
  └─save─► RESUME ──new run──────┤          ├──win, opponents remain
              └────continue──────┼──────────┤          │
                                 │          └──loss, continue used
                                 ├──────────loss, no continues (GAME OVER)
                                 └── CONGRATULATIONS ◄──last win
```

- "Win" and "loss" are results of the match (best of three), not of one round. A drawn round does not end a match.
- After a match, Enter or Start moves on. The result banner shows the progress (`3 OF 299 BEATEN`) or the continues that remain.
- A continue goes back to the versus screen with the same opponent.
- RESUME appears only when a usable save exists. Its default is to continue, so a run is not lost by accident. When a save is already complete, the congratulations screen opens.
- Character select can open during a match, as now. Cancel goes back to the match. Confirm starts a new run, and the footer says so.
- F1 still changes the scene. The next fight goes back to the opponent's home stage.
- In solo mode the opponent cursor skips the player's own fighter.
- Local versus does not change, and it does not touch the save.

## Parts

| Part | Decision | Responsibility |
| --- | --- | --- |
| `src/game/gauntlet_run.gd` `GauntletRun` | CREATE_NEW: no module holds state across matches | Run rules. Receives roster IDs and a `RandomNumberGenerator` |
| `src/game/gauntlet_save.gd` `GauntletSave` | CREATE_NEW: the game stores nothing today | Reads, writes, and deletes one save file. The path is a parameter |
| `src/game/congratulations_screen.gd` `CongratulationsScreen` | CREATE_NEW: each screen has its own file | Scrolling grid of the beaten fighters |
| `src/game/resume_screen.gd` `ResumeScreen` | CREATE_NEW: as above | Continue or new run |
| `src/data/art_loader.gd` `ArtLoader` | CREATE_NEW: the catalog finds content and does not own its lifetime | Loads art on a thread; releases art that no screen needs |
| `src/data/content_catalog.gd` | EXTEND | Light definitions, stage IDs, one stage on request, ID checks |
| `src/data/fighter_definition.gd` | EXTEND | Paths and a stage ID, not textures |
| `src/game/match_controller.gd` | EXTEND | Moves between screens and reports match results to the run |
| `src/game/select_screen.gd` | EXTEND | Roster strip that scrolls |
| `src/game/match_hud.gd`, `src/actors/fighter.gd`, `src/game/title_sequence.gd` | EXTEND | Get art from the loader |
| `src/game/pixel_ui.gd`, `src/world/stage_backdrop.gd` | REUSE | |

Dependencies go one way: screens → controller data → run rules. `GauntletRun` must not use nodes, `Input`, files, or `ContentCatalog`. The code stays object-oriented GDScript, as it is now.

No file needs a split first: each file that changes holds one type, and the new rules go into new files.

## Run rules

State: `player`, `beaten`, `remaining` (the first is the current opponent), `continues`.

| Operation | Result |
| --- | --- |
| `start(player, first, roster, rng)` | `remaining` is `first`, then the others in random order. `continues = 3 + opponents / 10` (whole number) |
| `record_win()` | The current opponent moves to the end of `beaten` |
| `record_loss()` | Uses a continue and returns true. With none left, returns false, and the run is over |
| `reconcile(roster, rng)` | Removes unknown fighters and adds new ones at the end |
| `is_complete()` | True when `remaining` is empty |

These laws must always be true:

1. **Partition:** each fighter in the roster is the player, beaten, or remaining, and only one of these.
2. **Complete means all:** the congratulations screen appears only when every other fighter is beaten.
3. **No free continue:** closing the game never gives back a continue.
4. **The save is current:** an active run is never ahead of its save.
5. **A fight has an opponent.**

## Save file

`user://gauntlet.json`: `version`, `player`, `beaten`, `remaining`, `continues`. The game writes a temporary file and then renames it, so a crash leaves the old save or the new one.

- Saved at the start, after each win, and after each loss that uses a continue.
- Deleted at game over and when the player leaves the congratulations screen.
- A save that is damaged or has another version is ignored with a warning. The game then behaves as if there is no save.
- If a write fails, the run continues, and the screen shows `RUN NOT SAVED`.
- Tests must use their own path, so they never change a real save.

## Scale limits

| Screen | Art in memory | Limit |
| --- | --- | --- |
| Match | This fight, plus the next opponent and stage | About 190 MB, for any roster size |
| Character select | Two sheets, the previewed stage, visible portraits | About 110 MB |
| Congratulations | The player's sheet and home stage, portraits of the visible rows and one row on each side | About 110 MB |

These limits are for fighter and stage art only. Measured after slice 1 with the real renderer: all textures together use 169 to 175 MB on the title, character select, versus, and match screens (6 fighters). Slice 2 adds about 85 MB for the next fight.

- **Next fight:** the loader starts to load the next opponent when a match starts. The versus screen stays until the art is ready.
- **Character select:** the strip shows 6 fighters and scrolls with the cursor that moved last; an arrow points to the other cursor when it is out of view. Each player sees a position (`42 / 300`). A held button repeats, slowly at first and then fast. While a stage loads, the previous stage stays on screen.
- **Congratulations:** 3 to 8 portraits in each row, with names: as large as fits without scrolling. A longer list scrolls by itself and starts again at the end. Up and down also scroll it.
- **Missing art:** the game draws the fighter from the palette and shows `portrait_tag`, as it does now.

## Impact

| Path | Change |
| --- | --- |
| `content/fighters/*.tres` (6) | MIGRATED to paths and a stage ID |
| `content/stages/*.tres`, `content/moves/*.tres` | UNCHANGED_COMPATIBLE |
| `.claude/skills/create-fighter/scripts/write_fighter.py` | MIGRATED: writes the new fields |
| `.claude/skills/create-fighter/scripts/capture_fighter.gd` | MIGRATED: uses `_load_home_stage` and the roster |
| `.claude/skills/create-stage-background/scripts/capture_stage.gd` | MIGRATED: reads `main.stages` |
| `.claude/skills/create-fighter-with-stage/scripts/capture_match.gd` | MIGRATED: reads `definition.home_stage` |
| `.claude/skills/create-stage-background/SKILL.md` | MIGRATED: names the `home_stage` field |
| `.claude/skills/create-fighter/references/trump.fighter.json` | UNCHANGED_COMPATIBLE: it already gives a stage ID |
| `tests/content_catalog_smoke.gd`, `tests/skills/test_create_fighter.py` | MIGRATED |
| `README.md` | CHANGED: solo mode, controls, content fields |

The consumers come from a text search. `code-fact` has no GDScript provider here and also used a text search (`confidence: noisy`).

## Delivery slices

Each slice ends in a game that works.

1. **Art on demand.** No visible change. *Check:* startup loads no sheet, portrait, or stage except those of the title and first match; a generated catalog of 300 fighters loads.
2. **The run.** Win, advance, continue, game over. *Check:* with a fixed random seed, a player who wins each match meets every other fighter once, each on their home stage. The fourth loss ends the run.
3. **Congratulations.** *Check:* after the last win, the screen lists exactly the beaten fighters. With 300 entries, only the portraits near the visible rows are loaded.
4. **Save and resume.** *Check:* close and reopen after a win and after a loss; the opponent and the continues are the same. Damaged file, removed fighter, and new fighter each behave as this brief says.
5. **Character select for a large roster.** *Check:* with 300 entries, all tiles keep their size and both cursors can reach every fighter.

## Tests

Use the present method: headless Godot scripts that drive `MatchController` with input events. The run laws are tested on `GauntletRun` directly, with seeded random sequences of wins, losses, reloads, and roster changes (2 to 300 fighters). A failure prints its seed.

The smoke test takes about 2 seconds now. Keep all Godot tests together below 30 seconds, and each run-law test below 1 second. There is no CI in this repository. One structure test checks that `gauntlet_run.gd` uses no node, input, file, or catalog API.

There is no contract test: all producers and consumers are in this repository and change together. The save file is the exception; slice 4 tests a version 1 file kept as a fixture.

## What was checked

| Claim | Evidence | Result |
| --- | --- | --- |
| Laws 1 to 5, with crashes and roster changes | Quint 0.33.1 with the TLC backend, all 9,810 states, up to 4 fighters | No violation |
| Each law can fail | One changed model for each law | 5 of 5 found |
| A run can be completed | `neverComplete` | Violated, as intended |
| Memory and load times | Godot 4.8 probes (ADR-001) | Measured |

Model names map to code: `startRun` → `start`, `winMatch` → `record_win`, `loseMatch` → `record_loss`, `resume` → `reconcile`. `losses` and `allowed` exist only in the model.

The model does not cover drawing, load times, file system faults, or more than 4 fighters. It treats a state change and its save as one step; the temporary file and rename must provide that. There is no claim that every player finishes a run, because a player can stop or lose. The limits in "Scale limits" are calculated from the measured sizes, and slices 1, 3, and 5 must confirm them.

Check the model again (Java is necessary):

```sh
quint verify docs/architecture/gauntlet_run.qnt --backend=tlc \
  --invariants partition completeMeansAll noFreeContinue savedIsCurrent fightHasOpponent
```

Run it from a copy outside the repository, because the checker writes output folders.
