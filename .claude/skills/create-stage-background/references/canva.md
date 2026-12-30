# Canva reference

## Image prompts

Use `LANDSCAPE_16_9`. Ask for no text in any image: words are added later as native text.

**Plate**

> 16-bit arcade fighting game stage background, 1991 pixel art style, chunky visible pixels, limited palette, dithered gradients. [Place, time of day, landmark centred in the middle distance.] A low [railing] crosses the full width at two thirds of the height. Below it a wide empty [floor] in perspective, flat and empty at the bottom. Straight-on side view, level horizon. No people, no characters, no text, no signs, no flags, no user interface.

**Character sheet** (one per joke; all poses in one image keep the character consistent)

> 16-bit arcade fighting game background-character sprite sheet, 1991 pixel art, chunky visible pixels, dark outlines, limited palette. Exactly 4 full-body poses of the SAME character in one horizontal row, evenly spaced with wide gaps, same size, feet on the same baseline, on a perfectly flat solid pure green #00FF00 background with no shadows. Character: [...]. Pose 1: [...]. Pose 2: [...]. Pose 3: [...]. Pose 4: [...]. No text, no letters, no speech bubbles, no borders.

A slot can hold a prop, such as a cart or an easel. A runner sheet holds two poses each of two things that cross the screen facing right. Use #FF00FF when a character wears green.

**Crowd sheet**

> [Same opening.] Two horizontal rows [...]. Each row shows the same 8 different [spectators] standing side by side with clear gaps between them, full body, front view, in the same order, same positions and same clothes: [list 8]. Top row: arms down, smiling. Bottom row: the same 8 people cheering with one fist raised and mouths open.

A failed job with `CLIENT_UNSAFE_INPUT` was stopped by Canva's safety filter. Reword it once in plainer, friendlier terms. If it fails again, choose another joke.

## Build the two designs

`create-design` spends AI credits and can fail with `quota_exceeded`. Copying a design does not, so start from a pose-sheet design already in the project folder.

1. **Sheets:** `copy-design` on the pose-sheet design. Open a transaction with `read-design`, remove the old elements, set the background to the key colour, and place the sheets as a 3x2 grid of 640x362 images at tops 0 and 540. Commit. Export as PNG at 5760x3240.
2. **Stage:** `resize-design` the pose-sheet design to custom 1344x720, which makes a copy. Remove the old elements, set the plate with `set_background`, rename it with `update_title`, and `add_page` 8 crowd pages, one page per joke duration, and 2 runner pages of 2688x200. Commit, then export page 1 as `plate.png`.
3. Move both to the project folder with `move-item-to-folder`.

Commit is always a separate call from the edit. New page ids appear only after the commit: read them with `fields: ["page_metadata"]` and save them, in order, as a JSON list in `pages.json`.

## Upload and place the frames

`TRANSCRIPT` is this session's `.jsonl` under `~/.claude/projects/`. The script reads Canva's long signed URLs from it, so do not retype them.

1. Call `create-upload-url` once per frame, all in one turn. Each URL works once.
2. `canva_transfer.py upload TRANSCRIPT out/crowd_{1..8}.png out/gag_{1..8}.png out/runner_{1,2}.png > media.json`
3. `canva_code.py stage.json pages.json media.json` prints the edit code. It stops if a line of text is too wide for its box.
4. Open a transaction, send that code to `edit-design-v2` with `page_index` set to a runner page (a short reply), then commit with `commit_despite_warnings: true`. The text overlaps its bubble on purpose.
5. Export every page after the first as PNG with `transparent_background`, `lossless`, and `export_quality: "pro"`.
6. `canva_transfer.py download TRANSCRIPT DESIGN_ID content/stages/<stage_id> crowd_{1..8} gag_{1..8} runner_{1,2}`

Look at the exported frames before you go on: the edit call returns a preview of one page only.
