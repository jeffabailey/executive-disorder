#!/usr/bin/env python3
"""Move files to and from Canva without retyping its long signed URLs.

The URLs are read from this session's own transcript (a .jsonl file).

    canva_transfer.py upload TRANSCRIPT FILE...        one create-upload-url call per file first
    canva_transfer.py download TRANSCRIPT DESIGN_ID OUT_DIR NAME...   after one export-design call

upload uses the newest unused upload URLs, in order, and prints {name: mediaId}.
download uses the newest export of DESIGN_ID, in page order, one NAME per page.
URLs never appear in the output.
"""
import json
import re
import subprocess
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

UPLOAD = re.compile(r"https://www\.canva\.com/_blob/upload/ingress/upload/file/agent-tool\?_sat=[\w.-]{200,}")
EXPORT = re.compile(r"https://export-download\.canva\.com/[^\"\\ ]*")


def urls(transcript, pattern):
    text = Path(transcript).read_text(errors="replace").replace("\\u0026", "&")
    return list(dict.fromkeys(pattern.findall(text)))


def upload(transcript, files):
    found = urls(transcript, UPLOAD)[-len(files):]
    if len(found) < len(files):
        sys.exit(f"canva_transfer: {len(files)} files but only {len(found)} upload URLs in the transcript")

    def send(pair):
        path, url = Path(pair[0]), pair[1]
        # The upload endpoint answers urllib with 403. The URL goes in on stdin,
        # so it does not show in the process list.
        reply = subprocess.run(
            ["curl", "-sS", "--fail", "--max-time", "60", "-K", "-", "-H", "Content-Type: application/octet-stream",
             "--data-binary", f"@{path}"],
            input=f'url = "{url}"', capture_output=True, text=True,
        )
        if reply.returncode:
            sys.exit(f"canva_transfer: {path.name}: {reply.stderr.strip()}")
        return path.stem, json.loads(reply.stdout)["mediaId"]

    with ThreadPoolExecutor(6) as pool:
        print(json.dumps(dict(pool.map(send, zip(files, found, strict=True)))))


def download(transcript, design, out, names):
    found = [u for u in urls(transcript, EXPORT) if f"/{design}/" in u]
    if not found:
        sys.exit(f"canva_transfer: no export of {design} in the transcript")
    page = re.compile(r"/(\d{4})-([0-9a-f]+)\.\w+\?")
    newest = page.search(found[-1]).group(2)
    pages = sorted((page.search(u).group(1), u) for u in found if page.search(u).group(2) == newest)
    if len(pages) != len(names):
        sys.exit(f"canva_transfer: the export has {len(pages)} pages but you gave {len(names)} names")
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)

    def fetch(pair):
        (_, url), name = pair
        with urllib.request.urlopen(url, timeout=90) as response:
            (out / f"{name}.png").write_bytes(response.read())

    with ThreadPoolExecutor(6) as pool:
        list(pool.map(fetch, zip(pages, names, strict=True)))
    print(f"{len(names)} files in {out}")


if __name__ == "__main__":
    if len(sys.argv) > 3 and sys.argv[1] == "upload":
        upload(sys.argv[2], sys.argv[3:])
    elif len(sys.argv) > 5 and sys.argv[1] == "download":
        download(*sys.argv[2:5], sys.argv[5:])
    else:
        sys.exit(__doc__)
