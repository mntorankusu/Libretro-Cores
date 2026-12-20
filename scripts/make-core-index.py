#!/usr/bin/env python3
"""Writes cores.txt, the list of a release's cores that a downloader reads (format: README.md).

    make-core-index.py FOLDER [--names NAMES.txt]

FOLDER holds the release assets, each named <id>_libretro-<platform>.<so|dll>, for example
snes9x_libretro-linux-arm64.so. cores.txt is written into FOLDER, one line per asset, sorted by id then platform.
NAMES.txt (optional, default FOLDER/names.txt) gives the name the menu shows: one "<id> <Name...>" per line.
A core with no name there is listed by its id.

The release job runs it after the builds.
"""
import argparse
import hashlib
import os
import re
import sys

PLATFORMS = ("linux-arm32", "linux-arm64", "linux-x64", "windows-x64")
ASSET = re.compile(r"^([A-Za-z0-9_+-]+)_libretro-(" + "|".join(PLATFORMS) + r")\.(so|dll)$")


def read_names(path):
    names = {}
    if not os.path.exists(path):
        return names
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split(None, 1)
            if len(parts) == 2:
                names[parts[0]] = parts[1]
    return names


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 16), b""):
            h.update(block)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder")
    ap.add_argument("--names")
    args = ap.parse_args()
    names = read_names(args.names or os.path.join(args.folder, "names.txt"))

    lines = []
    for file in sorted(os.listdir(args.folder)):
        m = ASSET.match(file)
        if not m:
            continue
        core_id, platform, ext = m.groups()
        if (ext == "dll") != platform.startswith("windows"):
            print(f"left out {file}: a .{ext} is not a {platform} core", file=sys.stderr)
            continue
        path = os.path.join(args.folder, file)
        name = names.get(core_id, core_id)
        lines.append((core_id, platform, f"{core_id} {platform} {file} {os.path.getsize(path)} {sha256_of(path)} {name}"))

    lines.sort()
    out = os.path.join(args.folder, "cores.txt")
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("# id platform file bytes sha256 name\n")
        for _, _, line in lines:
            f.write(line + "\n")
    print(f"{out}: {len(lines)} core(s)")


if __name__ == "__main__":
    main()
