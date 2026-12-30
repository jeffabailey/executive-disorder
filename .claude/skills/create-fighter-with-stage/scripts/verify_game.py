#!/usr/bin/env python3
"""Run every check of the game, and record what is new.

    verify_game.py GAME OUT [--fighter ID --opponent ID] [--match ID] [--stage ID]

Imports the art, then runs at the same time: the smoke test, the scene start, the
skill tests, and one recording per option. --fighter goes through all poses, --match
plays on that fighter's home stage, and --stage shows one stage.
OUT receives <option>.mp4, <option>_frames.png (frames from the whole recording) and
the logs. Prints one line per check, and exits 1 if one fails or logs an error.
"""
import argparse
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

SKILLS = Path(__file__).resolve().parents[2]
CAPTURE = {
    "fighter": SKILLS / "create-fighter/scripts/capture_fighter.gd",
    "match": SKILLS / "create-fighter-with-stage/scripts/capture_match.gd",
    "stage": SKILLS / "create-stage-background/scripts/capture_stage.gd",
}
# Match and stage frames leave out the score display, so that the jokes are large enough to read.
FRAMES = {
    "fighter": "fps=2,scale=400:-1,tile=6x8",
    "match": "fps=1.25,crop=1280:510:0:122,scale=560:-1,tile=4x11",
    "stage": "fps=1.5,crop=1280:510:0:122,scale=560:-1,tile=4x9",
}
LIMIT = 180  # seconds for one command
ERROR = re.compile(r"^.*(?:\bERROR:|^FAILED ).*$", re.M)


def run(name, command, game, out):
    """Return an error line, or None. Godot can exit 0 after an error, so the log counts too."""
    log = out / f"{name}.log"
    try:
        with log.open("w") as stream:
            code = subprocess.run(command, cwd=game, stdout=stream, stderr=subprocess.STDOUT, timeout=LIMIT).returncode
    except subprocess.TimeoutExpired:
        return f"stopped after {LIMIT} s ({log})"
    error = ERROR.search(log.read_text(errors="replace"))
    if code or error:
        return f"exit {code}: {error.group(0).strip()[:200] if error else 'no error line'} ({log})"
    return None


def trim(path):
    """Cut off the empty rows below the last frame."""
    page = Image.open(path).convert("RGB")
    box = page.getbbox()
    if box:
        page.crop((0, 0, page.width, box[3])).save(path)


def record(name, ids, game, out):
    movie = out / f"{name}.avi"
    godot = ["godot", "--path", ".", "--script", str(CAPTURE[name]), "--write-movie", str(movie), "--fixed-fps", "20", "--", *ids]
    problem = run(name, godot, game, out)
    if problem is None and not movie.exists():
        problem = "Godot wrote no movie"
    convert = ["ffmpeg", "-y", "-loglevel", "error", "-i", str(movie)]
    for suffix, options in ((".mp4", ["-c:v", "libx264", "-pix_fmt", "yuv420p"]), ("_frames.png", ["-vf", FRAMES[name], "-frames:v", "1"])):
        problem = problem or run(f"{name}_convert", [*convert, *options, str(out / f"{name}{suffix}")], game, out)
    movie.unlink(missing_ok=True)
    if problem is None:
        trim(out / f"{name}_frames.png")
    return problem


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("game", type=Path)
    parser.add_argument("out", type=Path)
    for option in ("--fighter", "--opponent", "--match", "--stage"):
        parser.add_argument(option)
    args = parser.parse_args()
    if bool(args.fighter) != bool(args.opponent):
        parser.error("--fighter and --opponent go together")
    game, out = args.game.resolve(), args.out.resolve()
    if not (game / "project.godot").is_file():
        sys.exit(f"verify_game: no project.godot in {game}")
    wanted = {"fighter": [args.fighter, args.opponent], "match": [args.match], "stage": [args.stage]}
    recordings = {name: ids for name, ids in wanted.items() if ids[0]}
    missing = [tool for tool in ("godot", *(["ffmpeg"] if recordings else [])) if not shutil.which(tool)]
    if missing:
        sys.exit(f"verify_game: not installed: {', '.join(missing)}")
    out.mkdir(parents=True, exist_ok=True)
    for name in recordings:
        # A failed recording must not leave an older video behind.
        for old in (f"{name}.avi", f"{name}.mp4", f"{name}_frames.png"):
            (out / old).unlink(missing_ok=True)

    headless = ["godot", "--headless", "--path", "."]
    problem = run("import", [*headless, "--import"], game, out)
    print(f"FAIL import: {problem}; nothing else was run" if problem else "ok   import")
    if problem:
        sys.exit(1)
    checks = {
        "smoke": [*headless, "--script", "res://tests/content_catalog_smoke.gd"],
        "scene": [*headless, "--quit-after", "5"],
    }
    if (game / "tests/skills").is_dir():
        checks["skill tests"] = [sys.executable, "-m", "pytest", "tests/skills", "-q"]
    with ThreadPoolExecutor() as pool:
        jobs = {name: pool.submit(run, name.replace(" ", "_"), command, game, out) for name, command in checks.items()}
        jobs |= {name: pool.submit(record, name, ids, game, out) for name, ids in recordings.items()}
    failed = False
    for name, job in jobs.items():
        problem = job.result()
        failed = failed or bool(problem)
        made = f": {out / name}.mp4, look at {out / name}_frames.png" if name in recordings else ""
        print(f"FAIL {name}: {problem}" if problem else f"ok   {name}{made}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
