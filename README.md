# Executive Disorder

Executive Disorder is a 2D political brawler made with Godot 4.8. The opening match is Obama versus Trump, with solo CPU and local two-player modes. Fighters, signature moves, and stages are data resources; the shared actor and match code discovers content from folders.

![The opening: Obama and Trump trade kicks, the camera climbs a tower, and the Executive Disorder logo lands](docs/images/title.gif)

![Trump fights Washington at the Delaware Crossing while a ferryman, a dollar bill, and a courtier react](docs/images/delaware-crossing.gif)

![Obama fights Lincoln at the Lincoln Memorial while a cheering crowd holds up signs](docs/images/lincoln-memorial.gif)

## Run

Open this folder in Godot 4.8 or run:

```sh
godot --path .
```

## Controls

| Action | Player 1 | Player 2 |
| --- | --- | --- |
| Move | A / D | Left / Right |
| Jump | W | Up |
| Duck / block | S; hold away from opponent to block | Down; hold away from opponent to block |
| Strike | F | K |
| Signature move | G | L |
| Character select | C, then Q / E | C, then U / O |
| Lock in (local versus) | F | K |
| CPU / local versus | C, then V | C, then V |

The game opens with an arcade-style sequence: a street face-off, a camera climb, and the title screen. It repeats until you start. Press Enter (or Start) to skip to the title, and again to open character select. Character select previews the home stage of the fighter on the right. Hold a choose button to move fast through a large roster. Enter confirms the fighters and shows the versus screen; press it again to skip that. In local versus, each player locks in a fighter and the match starts when both are ready; Enter starts it at once, and Escape unlocks. Escape goes back to the title, or to the match if you opened character select during one. The match uses the home stage of the fighter on the right; F1 changes the scene.

The game starts in solo mode, against the CPU. Press V in character select to switch to local two-player mode.

### Solo run

In solo mode you fight every other fighter, each on their home stage. The opponent that you pick is first, and the others follow in random order. After a win, Enter goes to the next fighter. After a loss, Enter uses a continue to try the same fighter again. You start with 3 continues, plus 1 for each 10 opponents; a loss with none left ends the run. When you beat the last fighter, a congratulations screen shows everyone you beat. A long list scrolls by itself, and Up / Down (or the D-pad or stick) also scrolls it.

The game saves the run at the start, after each win, and after each loss that uses a continue. When you open the game again, it offers to continue after the title. If you close the game during a match, you fight that match again. There is one saved run: when you confirm fighters for a new run, it replaces the old one. Local versus does not change it. The file is `gauntlet.json` in the Godot user data folder of the game.

### Rounds

Matches are best of three rounds. Enter starts the next round. In local versus, Enter after the match starts a rematch, and R starts one at any time; the timer awards the round to the fighter with more health, or a draw when health is tied.

### Game controllers

Connect a controller before or during play; there is nothing to set up. Controller 0 is Player 1 and controller 1 is Player 2. The keyboard stays active, so one controller and the keyboard can play local versus. The prompts show controller buttons for each player who has one connected. Button names follow the Xbox layout.

| Action | Controller |
| --- | --- |
| Move | Left stick or D-pad |
| Jump | A, or stick / D-pad up |
| Duck / block | B, or stick / D-pad down; hold away from opponent to block |
| Strike | X |
| Signature move | Y |
| Start, confirm fighters, skip | A or Start; in local versus, each player locks in |
| Next round, next fighter, continue, rematch | Start |
| Choose fighter | D-pad, stick, or shoulder buttons, left / right |
| Choose the CPU opponent | Player 1: D-pad or stick, up / down |
| Change scene | Right shoulder button (RB) during a match |
| Character select | Back at any time, or B after a round |
| Return from character select | B; the first press unlocks locked-in fighters |
| CPU / local versus | Player 1: right stick click in character select |

R (rematch during a local versus match) is keyboard only.

## Add content

1. Duplicate a fighter resource under `content/fighters/` and set a unique `fighter_id` (it must be the file name), display details, palette, hair, eyewear, facial hair, headwear, body width, movement values, a `special_move`, and a `home_stage_id` (the name of a file in `content/stages/`, without `.tres`). For pixel art, set `sprite_sheet_path` to a 4x6 sheet of 480x420 cells (facing right, feet at 215, 412, in the order of `ExecutiveFighter.Pose`) and `portrait_path` to a square image. Use paths, not linked textures: the game lists all fighters at startup and loads art only for the current screen. Without a sheet, the game draws the fighter from the palette.
2. Duplicate a move resource under `content/moves/`. Change its `move_id`, `display_name`, damage, speed, cooldown, attack kind (`projectile` or `sweep`), and effect color. Assign an `AudioStream` to `sound` to replace the generated cue.
3. Duplicate a stage resource under `content/stages/` and give it a unique `stage_id` (it must be the file name). Without layers, the built-in backdrop draws a procedural Capitol. For new scenery, add `StageLayerDefinition` resources to `background_layers`; each texture layer can scroll at its own rate, and `parallax_shift` slides it against the fighters. Use an `AnimatedTexture` for looping frames. Set `draw_procedural_foreground` to `false` when the art includes its own crowd and floor. `capital_plaza.tres` is an example.
4. No roster list entry is needed. The character select screen reads every `.tres` file in `content/fighters/`; arena cycling reads every `.tres` file in `content/stages/`.

The game starts with fighter IDs `obama` and `trump`. Keep these IDs if you want the starter matchup to remain available.

### Claude Code skills

Three project skills in `.claude/skills/` do this work with Canva art. Claude Code finds them when you open this folder.

- `/create-fighter` draws a fighter's 24 poses and portrait and adds the fighter to the roster.
- `/create-stage-background` draws an animated stage and adds it to the stage list.
- `/create-fighter-with-stage` does both as one job, for a new fighter with its own home stage.

Their scripts need Python 3.10 or later with `numpy` and `Pillow`.

## Font

Character select uses Press Start 2P, under the SIL Open Font License (`content/fonts/OFL.txt`).

## Checks

Import the textures (needed once, and after you change art), then run the resource smoke test and a short headless scene launch:

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/content_catalog_smoke.gd
godot --headless --path . --quit-after 5
```

After a change in `.claude/skills/`, run the tests of the skill scripts (they also need `pytest`):

```sh
python3 -m pytest tests/skills -q
```
