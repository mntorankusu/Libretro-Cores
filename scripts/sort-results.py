#!/usr/bin/env python3
"""Sorts a build's results: which cores built for every platform, and why the others did not.

    sort-results.py DIST RESULTS [--names NAMES.txt] [--report REPORT.md]

DIST holds the built cores (<id>_libretro-<platform>.<so|dll>), RESULTS one file per core and platform the build tried,
<id>_<platform>.txt: its first line "ok", or "failed: <the first error line of the log>".

A core is published only when it built for all four platforms: the files of every other core are deleted from DIST, so
a downloader never offers a core on one platform that the others lack. Then cores.txt is written (make-core-index.py)
and the report: how many cores were published, and every core that was left out, with what failed on which platform.
"""
import argparse
import os
import re
import subprocess
import sys

PLATFORMS = ("linux-x64", "linux-arm64", "linux-arm32", "windows-x64")
EXT = {"windows-x64": "dll"}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dist")
    ap.add_argument("results")
    ap.add_argument("--names")
    ap.add_argument("--report", default="build-report.md")
    ap.add_argument("--cores-list", default="cores.list")
    args = ap.parse_args()

    ids = []
    with open(args.cores_list, encoding="utf-8") as f:
        for line in f:
            p = line.split()
            if len(p) >= 3 and not p[0].startswith("#"):
                ids.append(p[0])

    published, left_out, not_tried = [], [], []
    for core_id in ids:
        tried = [plat for plat in PLATFORMS
                 if os.path.exists(os.path.join(args.results, f"{core_id}_{plat}.txt"))
                 or os.path.exists(os.path.join(args.dist, f"{core_id}_libretro-{plat}.{EXT.get(plat, 'so')}"))]
        if not tried:
            not_tried.append(core_id)
            continue
        reasons = {}
        for plat in PLATFORMS:
            asset = os.path.join(args.dist, f"{core_id}_libretro-{plat}.{EXT.get(plat, 'so')}")
            result = os.path.join(args.results, f"{core_id}_{plat}.txt")
            if os.path.exists(asset):
                continue
            if os.path.exists(result):
                with open(result, encoding="utf-8", errors="replace") as f:
                    first = f.readline().strip()
                reasons[plat] = re.sub(r"^failed:\s*", "", first) or "failed"
            else:
                reasons[plat] = "not built (the job did not finish)"
        if reasons:
            left_out.append((core_id, reasons))
            for plat in PLATFORMS:
                asset = os.path.join(args.dist, f"{core_id}_libretro-{plat}.{EXT.get(plat, 'so')}")
                if os.path.exists(asset):
                    os.remove(asset)
        else:
            published.append(core_id)

    index = [sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "make-core-index.py"), args.dist]
    if args.names:
        index += ["--names", args.names]
    subprocess.run(index, check=True)

    with open(args.report, "w", encoding="utf-8", newline="\n") as f:
        f.write(f"{len(published)} of {len(ids) - len(not_tried)} cores built for all four platforms and are published.\n\n")
        if not_tried:
            f.write(f"{len(not_tried)} cores in cores.list were not built by this run: {', '.join(not_tried)}.\n\n")
        if left_out:
            f.write(f"## Left out ({len(left_out)})\n\n")
            f.write("A core is left out when any platform failed; the first error line of each failed build is below.\n\n")
            for core_id, reasons in left_out:
                f.write(f"- **{core_id}**\n")
                for plat, why in reasons.items():
                    f.write(f"  - {plat}: `{why[:300].replace('`', chr(39))}`\n")
            f.write("\n")
        f.write("## Published\n\n" + (", ".join(published) or "none") + "\n")
    print(f"{len(published)} published, {len(left_out)} left out, {len(not_tried)} not built; report in {args.report}")


if __name__ == "__main__":
    main()
