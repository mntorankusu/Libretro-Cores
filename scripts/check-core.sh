#!/usr/bin/env bash
# Checks that a built core loads on a plain system of its platform: it must be the right kind of file, and it may only
# need libraries that such a system always has (on Windows, no MinGW runtime DLLs beside it). On Linux the OpenGL
# libraries (libGL, libEGL, libGLESv2, libOpenGL) count as always there, since a system that shows a picture has them,
# and so do zlib (libz), which every Linux system has, glibc's own libmvec, and GCC's OpenMP runtime (libgomp), which
# ships with its C++ runtime on most systems; a core that needs libgomp says so in this check's output.
#
#   scripts/check-core.sh FILE PLATFORM
set -euo pipefail

file=$1
target=$2
kind=$(file -b "$file")

case "$target" in
    linux-x64)   want="ELF 64-bit LSB shared object, x86-64" ;;
    linux-arm64) want="ELF 64-bit LSB shared object, ARM aarch64" ;;
    linux-arm32) want="ELF 32-bit LSB shared object, ARM, EABI5" ;;
    windows-x64) want="PE32+ executable (DLL)" ;;
    *) echo "unknown platform $target" >&2; exit 1 ;;
esac
if [[ "$kind" != "$want"* ]]; then
    echo "$file: is \"$kind\", not \"$want\"" >&2
    exit 1
fi

if [ "$target" = windows-x64 ]; then
    info=$(x86_64-w64-mingw32-objdump -p "$file")
    needs=$(awk '/DLL Name:/ { print $3 }' <<< "$info" | sort -u)
    if ! grep -qw "retro_run" <<< "$info"; then
        echo "$file: does not export retro_run" >&2
        exit 1
    fi
    bad=$(grep -iE '^(libstdc\+\+|libgcc|libwinpthread)' <<< "$needs" || true)
else
    needs=$(readelf -d "$file" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | sort -u)
    symbols=$(readelf --dyn-syms -W "$file")
    if ! grep -qw "retro_run" <<< "$symbols"; then
        echo "$file: does not export retro_run" >&2
        exit 1
    fi
    bad=$(grep -vE '^(libc|libm|libdl|libpthread|librt|libstdc\+\+|libgcc_s|ld-linux[^ ]*|libmvec|libgomp|libGL|libEGL|libGLESv2|libOpenGL|libz)\.so' <<< "$needs" || true)
    glibc=$(readelf -V -W "$file" | grep -oE 'GLIBC_[0-9.]+' | sort -t. -k2,2n -k3,3n -u | tail -1)
fi

echo "$file: $(stat -c %s "$file") bytes, needs: $(echo $needs)${glibc:+, newest glibc symbol: $glibc}"
if [ -n "$bad" ]; then
    echo "$file: needs libraries a plain system may not have: $(echo $bad)" >&2
    exit 1
fi
