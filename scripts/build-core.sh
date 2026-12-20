#!/usr/bin/env bash
# Builds one core from cores.list for one platform and copies it to OUTDIR as <id>_libretro-<platform>.<so|dll>.
#
#   scripts/build-core.sh ID PLATFORM OUTDIR
#
# PLATFORM is linux-x64, linux-arm64, linux-arm32 or windows-x64. Every platform is built on an x86-64 Linux machine:
# linux-x64 with the machine's own gcc, the others with the cross compilers named below (Debian/Ubuntu packages
# g++-aarch64-linux-gnu, g++-arm-linux-gnueabihf and g++-mingw-w64-x86-64). JOBS sets make's -j (default: all CPUs).
set -euo pipefail

if [ $# -ne 3 ]; then
    echo "usage: $0 ID PLATFORM OUTDIR" >&2
    exit 2
fi
id=$1
target=$2
outdir=$3
root=$(cd "$(dirname "$0")/.." && pwd)
jobs=${JOBS:-$(nproc)}

line=$(awk -v id="$id" '$1 == id && $1 !~ /^#/ { print; exit }' "$root/cores.list")
if [ -z "$line" ]; then
    echo "$id is not in cores.list" >&2
    exit 1
fi
read -r _ folder make_folder _ <<< "$line"
src="$root/cores/$folder/$make_folder"
if [ ! -f "$src/Makefile" ]; then
    echo "no Makefile in cores/$folder/$make_folder (git submodule update --init?)" >&2
    exit 1
fi

case "$target" in
    linux-x64)   prefix="";                    make_platform=unix; ext=so ;;
    linux-arm64) prefix=aarch64-linux-gnu-;    make_platform=unix; ext=so ;;
    linux-arm32) prefix=arm-linux-gnueabihf-;  make_platform=unix; ext=so ;;
    windows-x64) prefix=x86_64-w64-mingw32-;   make_platform=win;  ext=dll ;;
    *) echo "unknown platform $target" >&2; exit 1 ;;
esac

# A clean tree first, so objects from another platform never end up in this one.
make -C "$src" platform="$make_platform" clean > /dev/null 2>&1 || true
make -C "$src" -j"$jobs" \
    platform="$make_platform" \
    CC="${prefix}gcc" CXX="${prefix}g++" AR="${prefix}ar" \
    STRIP="${prefix}strip"

built="$src/${id}_libretro.$ext"
if [ ! -f "$built" ]; then
    echo "the build did not make ${id}_libretro.$ext in cores/$folder/$make_folder" >&2
    exit 1
fi
mkdir -p "$outdir"
out="$outdir/${id}_libretro-$target.$ext"
cp "$built" "$out"
"${prefix}strip" --strip-unneeded "$out"
make -C "$src" platform="$make_platform" clean > /dev/null 2>&1 || true

"$root/scripts/check-core.sh" "$out" "$target"
