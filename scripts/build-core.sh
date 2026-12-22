#!/usr/bin/env bash
# Builds one core from cores.list for one platform and copies it to OUTDIR as <id>_libretro-<platform>.<so|dll>.
#
#   scripts/build-core.sh ID PLATFORM OUTDIR
#
# PLATFORM is linux-x64, linux-arm64, linux-arm32 or windows-x64. Every platform is built on an x86-64 Linux machine:
# linux-x64 with the machine's own gcc, the others with the cross compilers named below (Debian/Ubuntu packages
# g++-aarch64-linux-gnu, g++-arm-linux-gnueabihf and g++-mingw-w64-x86-64; Windows uses MinGW's posix-thread compilers).
# A core whose make-folder is "cmake" is built with CMake (package cmake) from the top of its source.
# Extra make or CMake arguments for a core come from cores.args. JOBS sets the build's -j (default: all CPUs).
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
mkdir -p "$outdir"
outdir=$(cd "$outdir" && pwd)

line=$(awk -v id="$id" '$1 == id && $1 !~ /^#/ { print; exit }' "$root/cores.list")
if [ -z "$line" ]; then
    echo "$id is not in cores.list" >&2
    exit 1
fi
read -r _ folder make_spec _ <<< "$line"
top="$root/cores/$folder"
if [ -z "$(ls -A "$top" 2>/dev/null)" ]; then
    echo "cores/$folder is empty (git submodule update --init --recursive cores/$folder?)" >&2
    exit 1
fi

case "$target" in
    linux-x64)   prefix="";                    cc=gcc;                         cxx=g++;                         make_platform=unix; ext=so ;;
    linux-arm64) prefix=aarch64-linux-gnu-;    cc=${prefix}gcc;                cxx=${prefix}g++;                make_platform=unix; ext=so ;;
    linux-arm32) prefix=arm-linux-gnueabihf-;  cc=${prefix}gcc;                cxx=${prefix}g++;                make_platform=unix; ext=so ;;
    windows-x64) prefix=x86_64-w64-mingw32-;   cc=${prefix}gcc-posix;          cxx=${prefix}g++-posix;          make_platform=win;  ext=dll ;;
    *) echo "unknown platform $target" >&2; exit 1 ;;
esac
# Windows cores carry their own C and C++ runtime and winpthreads, so no MinGW DLL has to sit beside them. libretro's own
# Windows builds run in MSYS2's MINGW64 shell, and many libretro Makefiles look at MSYSTEM for their 64-bit Windows settings.
if [ "$target" = windows-x64 ]; then
    export LDFLAGS="${LDFLAGS:-} -static-libgcc -static-libstdc++ -static"
    export MSYSTEM=MINGW64
fi

# The core's extra arguments for this platform: every cores.args line for the id whose platform field is * or names it.
# In one, @CXX@ stands for this platform's C++ compiler, @PREFIX@ for its tools' prefix (aarch64-linux-gnu-) and @SP@ for a space.
# Two are not passed on: GCC_VERSION=<n> builds the core with GCC <n> (Linux platforms only) instead of the default, and
# TOOLS_IN_ENV=1 gives make the compilers in the environment instead of on its command line, for Makefiles that build a
# tool for the build machine with a compiler of their own (a command-line CC would reach that build too).
args=()
gcc_version=
tools_in_env=
while read -r a; do
    case "$a" in
        GCC_VERSION=*) gcc_version=${a#GCC_VERSION=} ;;
        TOOLS_IN_ENV=1) tools_in_env=1 ;;
        ?*)            args+=("$a") ;;
    esac
done < <(awk -v id="$id" -v t="$target" '
    $1 == id && $1 !~ /^#/ {
        n = split($2, p, ",")
        for (i = 1; i <= n; i++) if (p[i] == "*" || p[i] == t) { for (j = 3; j <= NF; j++) print $j; break }
    }' "$root/cores.args")

if [ -n "$gcc_version" ] && [ "$target" != windows-x64 ]; then
    cc=${prefix}gcc-$gcc_version
    cxx=${prefix}g++-$gcc_version
fi
args=("${args[@]//@CXX@/$cxx}")
args=("${args[@]//@PREFIX@/$prefix}")
args=("${args[@]//@SP@/ }")

stamp=$(mktemp)
fake=$(mktemp -d)
trap 'rm -rf "$stamp" "$fake"' EXIT
sleep 1

# Many libretro Makefiles pick their CPU code from "uname -m" (x86 dynarecs, -msse, x86 assembly). For an ARM build,
# uname on the build machine answers with the ARM machine instead, so they pick the ARM code.
case "$target" in
    linux-arm64) machine=aarch64 ;;
    linux-arm32) machine=armv7l ;;
    *)           machine= ;;
esac
if [ -n "$machine" ]; then
    real_uname=$(command -v uname)
    cat > "$fake/uname" << EOF
#!/bin/sh
case "\$1" in
    -m|-p|-i) echo $machine ;;
    -a)       "$real_uname" -a | sed 's/x86_64/$machine/g' ;;
    *)        exec "$real_uname" "\$@" ;;
esac
EOF
    chmod +x "$fake/uname"
    export PATH="$fake:$PATH"
fi

if [ "$make_spec" = cmake ]; then
    build="$top/build-$target"
    rm -rf "$build"
    cmake_args=(-S "$top" -B "$build" -G "Unix Makefiles" -DCMAKE_BUILD_TYPE=Release
                -DCMAKE_C_COMPILER="$cc" -DCMAKE_CXX_COMPILER="$cxx")
    case "$target" in
        linux-arm64|linux-arm32)
            triple=${prefix%-}
            proc=$([ "$target" = linux-arm64 ] && echo aarch64 || echo armv7l)
            cmake_args+=(-DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR="$proc" -DCMAKE_LIBRARY_ARCHITECTURE="$triple"
                         -DCMAKE_FIND_ROOT_PATH="/usr/$triple" -DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER)
            export PKG_CONFIG_LIBDIR="/usr/lib/$triple/pkgconfig:/usr/share/pkgconfig"
            ;;
        windows-x64)
            cmake_args+=(-DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=AMD64 -DCMAKE_RC_COMPILER="${prefix}windres"
                         -DCMAKE_FIND_ROOT_PATH=/usr/x86_64-w64-mingw32 -DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER
                         -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
                         -DCMAKE_SHARED_LINKER_FLAGS="$LDFLAGS" -DCMAKE_MODULE_LINKER_FLAGS="$LDFLAGS")
            ;;
    esac
    cmake "${cmake_args[@]}" ${args[@]+"${args[@]}"}
    cmake --build "$build" -j"$jobs"
    search="$build"
else
    make_dir=${make_spec%%:*}
    makefile=
    [ "$make_spec" != "$make_dir" ] && makefile=${make_spec#*:}
    src="$top/$make_dir"
    make_cmd=(make -C "$src")
    [ -n "$makefile" ] && make_cmd+=(-f "$makefile")
    if [ -z "$makefile" ] && [ ! -f "$src/Makefile" ] && [ ! -f "$src/makefile" ] && [ ! -f "$src/GNUmakefile" ]; then
        echo "no Makefile in cores/$folder/$make_dir" >&2
        exit 1
    fi
    "${make_cmd[@]}" platform="$make_platform" clean > /dev/null 2>&1 || true
    # -fcommon in CC: old C sources often define one global in several files, which GCC 10 and newer reject without it.
    tools=(CC="$cc -fcommon" CXX="$cxx" AR="${prefix}ar" STRIP="${prefix}strip")
    if [ -n "$tools_in_env" ]; then
        env "${tools[@]}" "${make_cmd[@]}" -j"$jobs" platform="$make_platform" ${args[@]+"${args[@]}"}
    else
        "${make_cmd[@]}" -j"$jobs" platform="$make_platform" "${tools[@]}" ${args[@]+"${args[@]}"}
    fi
    search="$top"
fi

# The core the build made: <id>_libretro.<ext> (CMake may put "lib" in front), else the one *_libretro.<ext> it made.
built=$(find "$search" -type f \( -name "${id}_libretro.$ext" -o -name "lib${id}_libretro.$ext" \) -newer "$stamp" | head -1)
if [ -z "$built" ]; then
    made=$(find "$search" -type f -name "*_libretro.$ext" -newer "$stamp")
    if [ "$(grep -c . <<< "$made")" = 1 ]; then
        built=$made
    else
        echo "the build did not make ${id}_libretro.$ext in cores/$folder${made:+ (it made: $(echo $made))}" >&2
        exit 1
    fi
fi
out="$outdir/${id}_libretro-$target.$ext"
cp "$built" "$out"
"${prefix}strip" --strip-unneeded "$out"
if [ "$make_spec" != cmake ]; then
    "${make_cmd[@]}" platform="$make_platform" clean > /dev/null 2>&1 || true
fi

"$root/scripts/check-core.sh" "$out" "$target"
