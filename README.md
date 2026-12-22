# Libretro Cores

Builds of [libretro](https://www.libretro.com/) emulator cores for four platforms, published as GitHub releases with a list that a
downloader can read.

| Platform      | Built with                              | Runs on                                   |
|---------------|-----------------------------------------|-------------------------------------------|
| `linux-x64`   | gcc, Ubuntu 22.04                       | x86-64 Linux with glibc 2.35 or newer     |
| `linux-arm64` | `aarch64-linux-gnu` gcc, Ubuntu 22.04   | 64-bit ARM Linux with glibc 2.35 or newer |
| `linux-arm32` | `arm-linux-gnueabihf` gcc, Ubuntu 22.04 | ARMv7 hard-float Linux, glibc 2.35 or newer |
| `windows-x64` | MinGW-w64, static libgcc and libstdc++  | 64-bit Windows, no runtime DLLs needed    |

## The cores

`cores.list` names them: Snes9x and bsnes, and every core in libretro-super's Linux x86-64 recipe (185 more, December 2026).
Each one's source is a git submodule under `cores/`, pinned to one upstream commit (cores from one source share its submodule).
`cores.args` holds the extra make or CMake arguments some cores need, per platform.

A release has every core that built for both ARM platforms, with whichever of its x86-64 and Windows builds worked; a core that
failed on either ARM platform is left out. The release's `build-report.md` lists every failed build and why. Each core keeps its upstream license, and a release's notes link the exact
source commit of every core in it.

To add a core: `git submodule add https://github.com/<owner>/<repo> cores/<folder>`, then a line in `cores.list` (and in
`cores.args` if it needs arguments). To move a core to a newer upstream commit: `git -C cores/<folder> pull origin HEAD` (or
check out the commit you want) and commit the submodule.

## Building

`.github/workflows/cores.yml` builds every core for every platform (one job per core, or per core and platform for the biggest).
A push or pull request only builds; the cores and `build-report.md` stay as the run's artifacts for a week. **Run workflow** on
the Actions tab builds and then publishes a release named after the date and run number; it can also build only some cores, or
skip the release.

The newest release is always at `https://github.com/mntorankusu/Libretro-Cores/releases/latest/download/<file>`.

On an x86-64 Ubuntu 22.04 machine (or container), `scripts/install-build-tools.sh` installs the compilers and libraries, then:

```
git submodule update --init --recursive cores/snes9x
scripts/build-core.sh snes9x linux-arm64 dist
```

`scripts/check-core.sh` runs after each build: the file must be the platform's kind, export the libretro functions, and need only
libraries a plain system has (on Linux that includes OpenGL and zlib; on Windows, no MinGW runtime DLLs).

## cores.txt

Every release has `cores.txt` beside the cores (`scripts/make-core-index.py` writes it). One core per line, fields separated by spaces,
`#` starts a comment line:

```
# id platform file bytes sha256 name
snes9x linux-arm64 snes9x_libretro-linux-arm64.so 2906968 1f4a31ef78dae2dec5415fd9493471969d16fb6833a9c8ef99339eae474da0df Snes9x
```

- **id**: the core; installed, it is `<id>_libretro.so` (`.dll` on Windows).
- **platform**: `linux-arm32`, `linux-arm64`, `linux-x64` or `windows-x64`.
- **file**: the release asset, `<id>_libretro-<platform>.<so|dll>`.
- **bytes** and **sha256**: the asset's size and SHA-256, to check a download against.
- **name**: the rest of the line, the name to show.
