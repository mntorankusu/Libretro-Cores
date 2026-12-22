#!/usr/bin/env bash
# Installs what scripts/build-core.sh needs on Ubuntu 22.04 (x86-64), as root: the compilers for the four platforms
# (GCC 11, and GCC 12 for the Linux cores that need it),
# CMake and the usual build tools, and the OpenGL and zlib headers and libraries for x86-64, arm64 and armhf (the ARM
# ones from Ubuntu's ports archive). The cores workflow runs it in an ubuntu:22.04 container.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# The ARM packages come from ports.ubuntu.com; the main archive only has x86 ones.
dpkg --add-architecture arm64
dpkg --add-architecture armhf
sed -i -E 's/^deb (http|https):/deb [arch=amd64,i386] \1:/' /etc/apt/sources.list
cat > /etc/apt/sources.list.d/ports.list << 'EOF'
deb [arch=arm64,armhf] http://ports.ubuntu.com/ubuntu-ports jammy main universe
deb [arch=arm64,armhf] http://ports.ubuntu.com/ubuntu-ports jammy-updates main universe
deb [arch=arm64,armhf] http://ports.ubuntu.com/ubuntu-ports jammy-security main universe
EOF

for try in 1 2 3; do
    apt-get update -qq && break
    sleep 10
done

dev="libgl-dev libegl-dev libgles-dev libglu1-mesa-dev libvulkan-dev zlib1g-dev"
pkgs="ca-certificates git make file bc python3 curl wget xz-utils zip unzip xxd bsdextrautils patch
      python3-pip ninja-build pkg-config nasm yasm autoconf automake libtool gettext glslang-tools
      gcc g++ gcc-12 g++-12
      gcc-aarch64-linux-gnu g++-aarch64-linux-gnu gcc-12-aarch64-linux-gnu g++-12-aarch64-linux-gnu
      gcc-arm-linux-gnueabihf g++-arm-linux-gnueabihf gcc-12-arm-linux-gnueabihf g++-12-arm-linux-gnueabihf
      gcc-mingw-w64-x86-64 g++-mingw-w64-x86-64 binutils-mingw-w64-x86-64"
for p in $dev; do
    pkgs="$pkgs $p $p:arm64 $p:armhf"
done
for try in 1 2 3; do
    # shellcheck disable=SC2086
    apt-get install -y -qq --no-install-recommends $pkgs && break
    sleep 10
    apt-get update -qq || true
done
# Ubuntu 22.04's CMake (3.22) is too old for some cores; CMake 4 drops what older CMakeLists still use, so the newest 3.x.
python3 -m pip install -q 'cmake>=3.31,<4'
hash -r

# zlib for MinGW, which Ubuntu does not package: built from source and installed as a static library.
zv=1.3.1
work=$(mktemp -d)
curl -fsSL "https://github.com/madler/zlib/releases/download/v$zv/zlib-$zv.tar.gz" | tar -xz -C "$work"
make -s -C "$work/zlib-$zv" -f win32/Makefile.gcc PREFIX=x86_64-w64-mingw32- libz.a
install -m 644 "$work/zlib-$zv/libz.a" /usr/x86_64-w64-mingw32/lib/
install -m 644 "$work/zlib-$zv/zlib.h" "$work/zlib-$zv/zconf.h" /usr/x86_64-w64-mingw32/include/
rm -rf "$work"

git config --global --add safe.directory '*'
