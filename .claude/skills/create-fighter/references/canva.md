# Canva reference

## Image prompts

Keep one description of the character, `[LOOK]`, and paste it unchanged into every prompt. Use a magenta #FF00FF background when the character wears green.

A call that fails with `data must have required property 'jobId'` hit the rate limit: wait 10 minutes and send it again. `CLIENT_UNSAFE_INPUT` is the safety filter: reword once in plainer, friendlier terms, or describe the look without the name.

**Reference** (`SQUARE_1_1`)

> 16-bit arcade fighting game character sprite, 1991 pixel art, chunky visible pixels, thick dark outlines, limited palette, strong cel shading, heroic exaggerated proportions with big fists. One full-body figure in a side-on three-quarter fighting stance facing right, knees bent, fists up. Friendly cartoon caricature of [name] as a playable fighter: [LOOK: build, face shape, hair, expression, then each garment with its colour, then small details]. On a perfectly flat solid pure green #00FF00 background with no shadow. No text, no letters, no borders.

**Pose sheets** (`LANDSCAPE_16_9`, with the reference in `imageReferences` as `{"type": "MEDIA", "id": ...}`)

Opening, the same for all three:

> 16-bit arcade fighting game sprite sheet, 1991 pixel art, chunky pixels, thick dark outlines, of EXACTLY the same character as the reference image: [LOOK, short], same size and proportions. Always side-on facing RIGHT. Exactly 8 full-body poses in two horizontal rows of 4, wide clear gaps between all figures, no overlap, same scale. Every pose has a strong, different facial expression.

Closing, the same for all three:

> Flat solid pure green #00FF00 background, no shadows, no text, no borders, no effects.

The order of the poses is fixed: the build script reads them by number.

*move*

> Top row: 1 fighting stance, fists up. 2 the same stance, body slightly lower, breathing. 3 walking forward, front leg stepping out, fists up. 4 walking forward, legs passing close together, fists up. Bottom row: 5 walking forward, the other leg stepping out, fists up. 6 jumping, both knees tucked up, [loose garment] flying up. 7 crouching low, fists up. 8 crouching low and blocking, both forearms crossed in front of the face.

*action*, with the special and victory poses written for this fighter

> Top row: 1 kick wind-up, front knee raised high, gritted teeth. 2 powerful side kick, front leg fully stretched out horizontally to the right, mouth open shouting. 3 [special wind-up]. 4 [special release]. Bottom row: 5 stumbling backwards off balance, eyes squeezed shut, mouth open in surprise. 6 lying flat on the back on the floor, head to the left, dizzy, eyes closed. 7 victory, standing tall, [gesture]. 8 victory, [the same gesture's second frame].

- Projectile: "charging, both hands pulled back at the hip, cheeks puffed" then "both open palms thrust forward to the right, shouting".
- Sweep: "crouching with one arm swung back, preparing a low sweep" then "low spinning leg sweep, one hand on the floor, leg stretched out along the ground to the right".

The game draws the projectile and the effects, so ask for the body only.

*extra*, with the entrance written for this fighter

> Top row: 1 pulling back one fist to punch, angry gritted teeth. 2 powerful straight punch, arm fully stretched out to the right, mouth open shouting. 3 bent forward holding the stomach, cheeks puffed, eyes bulging, legs still standing. 4 falling backwards through the air towards the left, feet off the ground on the right, arms flung up, mouth open. Bottom row: 5 tired fighting stance, shoulders slumped, sweating, panting with mouth open. 6 the same tired stance, body slightly lower, mouth closed, wincing. 7 [entrance: standing upright, a signature gesture]. 8 standing with head hanging down, arms limp, disappointed frown.

## Lay out and export

Give each fighter its own design. `create-design` spends AI credits and can fail with `quota_exceeded`; copying does not, so start from "Executive Disorder - Fighter sprites (source)" in the project folder.

1. `copy-design` with page 1 only (1920x1080). Open a transaction with `read-design`, remove the old elements, set the background to the key colour, rename the design with `update_title`, and `add_page` two empty pages for the finished art, 1920x2520 and 320x320.
2. Place the images: *move* at left 0, top 0; *action* at 960, 0; *extra* at 0, 540, each 960x540; the reference at 1170, 540, 540x540. Commit in a separate call.
3. Export page 1 only as PNG at 3840x2160 with `lossless` and `export_quality: "pro"`, and download it as `sheets.png`.
4. Move the design to the project folder with `move-item-to-folder`.

## Move files

`scripts/canva_transfer.py` reads Canva's long signed URLs from this session's transcript (`TRANSCRIPT`, the `.jsonl` under `~/.claude/projects/`), so do not retype them.

- **Export:** after `export-design`, run `canva_transfer.py download TRANSCRIPT DESIGN_ID . sheets`.
- **Upload the finished art:** call `create-upload-url` once per file, all in one turn. Then `canva_transfer.py upload TRANSCRIPT out/sheet.png out/portrait.png` prints the media ids. Open one transaction with `read-design` and `fields: ["page_metadata"]`, which also gives the page ids. `add_image` on pages 2 and 3 in one edit, then commit.
