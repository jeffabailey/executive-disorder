#!/usr/bin/env python3
"""Print the edit-design-v2 code that puts the frames and their text on the pages.

    canva_code.py stage.json PAGES.json MEDIA.json

PAGES.json is the list of page ids in page order: plate, crowd 1-8, gag 1-N,
runner 1-2. MEDIA.json is what "canva_transfer.py upload" printed.
Text stays native in Canva, so the user can edit a joke there.
"""
import json
import sys
from pathlib import Path

CROWD_FRAMES = 8


def check(label):
    """Press Start 2P is one em wide per character, so the fit is arithmetic."""
    _, _, width, height = label["box"]
    longest = max(len(line) for line in label["lines"]) * label["size"]
    tall = len(label["lines"]) * label["size"] * 1.4
    if longest > width - 12 or tall > height - 8:
        sys.exit(f"stage.json: {label['lines']} needs {longest + 12}x{round(tall + 8)}, box is {width}x{height}")


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    stage, pages, media = (json.loads(Path(p).read_text()) for p in sys.argv[1:])
    signs, labels = stage["crowd"].get("signs", []), stage["gags"]["labels"]
    for label in signs + labels:
        check(label)
    gag_count = len(stage["gags"]["durations"])
    names = [f"crowd_{n + 1}" for n in range(CROWD_FRAMES)]
    names += [f"gag_{n + 1}" for n in range(gag_count)] + ["runner_1", "runner_2"]
    if len(pages) != len(names) + 1:
        sys.exit(f"canva_code: {len(names) + 1} pages needed, {len(pages)} given")
    missing = [n for n in names if n not in media]
    if missing:
        sys.exit(f"canva_code: no media id for {', '.join(missing)}")
    placed = []
    for name, page in zip(names, pages[1:], strict=True):
        kind, number = name.split("_")
        size = stage["runner"]["strip"] if kind == "runner" else stage["size"]
        texts = []
        if kind == "crowd":
            lift = 4 * ((int(number) - 1) // 2 % 2)
            texts = [{**s, "box": [s["box"][0], s["box"][1] - lift, *s["box"][2:]]} for s in signs]
        elif kind == "gag":
            texts = [t for t in labels if int(number) in t.get("frames", [int(number)])]
        rows = [[*t["box"], "\n".join(t["lines"]), t["size"], t["fill"], t["ink"]] for t in texts]
        placed.append([page, media[name], *size, rows])
    print(f"""const ops = [];
const font = search_fonts("press start 2p")?.fontRef;
for (const [page_id, media_id, width, height, texts] of {json.dumps(placed, separators=(",", ":"))}) {{
  ops.push(add_image({{ page_id, media_id, top: 0, left: 0, width, height }}));
  for (const [x, y, w, h, text, size, fill, ink] of texts) {{
    ops.push(add_shape({{ page_id, shape: "rectangle", left: x, top: y, width: w, height: h, color: fill, stroke_color: "#1a1030", stroke_weight: 4 }}));
    const lines = text.split("\\n").length;
    ops.push(add_text({{ page_id, text, left: x + 4, top: y + (h - lines * size * 1.4) / 2, width: w - 8, font_size: size, color: ink, font_ref: font, text_align: "center", line_height: 1.4 }}));
  }}
}}
return ops;""")


if __name__ == "__main__":
    main()
