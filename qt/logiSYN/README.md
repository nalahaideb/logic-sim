# logiSYN (Qt 6 frontend)

Needs Qt ≥ 6.7 (Core, Widgets, Qml, Quick, QuickControls2), CMake ≥ 3.25 and Ninja.
Every command below is run from `qt/logiSYN/`. Build output goes to `build/`, which git ignores.

## Build and run

| Preset    | What it builds                           | Folder          |
|-----------|------------------------------------------|-----------------|
| `dev`     | Debug app, for day-to-day work           | `build/dev`     |
| `tests`   | Debug app + the logiSYN tests            | `build/tests`   |
| `release` | Optimized, portable app (for packaging)  | `build/release` |

```bash
cmake --preset dev && cmake --build --preset dev
./build/dev/logiSYN

cmake --preset tests && cmake --build --preset tests
ctest --preset tests          # runs offscreen, no display needed
```

The window title shows the version, taken from `git describe --tags --always --dirty`
(e.g. `v0.3.0-4-gabc1234-dirty`). It is re-read each time CMake configures.

## Releases (Linux AppImage)

The script compiles logiSYN from source on your machine and packs it, with every library it
needs, into one `.AppImage` file. Nothing pre-built is kept in the repo, so rebuild after changing
the code.

- **To build (your machine only):** Qt 6, CMake, Ninja, curl, git, and patchelf 0.18 or newer
  (`sudo dnf install patchelf`; the script checks for it). linuxdeploy's own patchelf 0.15
  corrupts Fedora 42's libraries, and the AppImage then segfaults on start. linuxdeploy itself
  is downloaded by the script on its first run.
- **To run (testers):** nothing to install. They need the `.AppImage` file and Fedora 40 or newer
  (see "For testers" below).

1. Tag the commit you want to ship: `git tag v0.3.0`
2. Run `packaging/make-appimage.sh v0.3.0`
3. Send testers `build/dist/logiSYN-v0.3.0-x86_64.AppImage`

With a tag, the script exports exactly that commit (`git archive`) into
`build/snapshot/<tag>/` and builds from there, so uncommitted work never ends up in a release.
It runs the tests first and stops if any fail. The tests aren't tracked in git, so for a tag
it uses the working tree's current `tests/`. Use `--skip-tests` to skip them. With no tag,
the script packages the working tree as it is, for quick test builds.

The first run downloads pinned versions of `linuxdeploy` and `linuxdeploy-plugin-qt` into
`build/tools/`. The versions are set at the top of the script.

The script prints one line per step. Each step's full output goes to
`build/package/<version>/make-appimage.log`, and if a step fails the script prints the last
lines of that log. Add `--verbose` to also stream everything to the terminal. As a last step
the script starts the packaged app without a display and fails if it doesn't survive 5 seconds.

### For testers

```bash
chmod +x logiSYN-v0.3.0-x86_64.AppImage
./logiSYN-v0.3.0-x86_64.AppImage
```

- **Saved circuits** go in a `circuits/` folder next to the `.AppImage` file. To carry
  circuits over to a newer version, keep the new `.AppImage` in the same folder.
- **Different save folder:** set `LOGISYN_CIRCUITS_DIR=/some/folder` before running.
  This works for every build.
- **No FUSE:** if the AppImage won't start because FUSE is missing, run it with
  `--appimage-extract-and-run`.
- **Distro support:** the AppImage bundles Qt but uses the system's glibc and C++ runtime.
  A build from Fedora 42 needs glibc 2.39+ and the libstdc++ from GCC 13+, e.g. Fedora 40+,
  Ubuntu 24.04+, Debian 13+ or a current Arch, on X11 or Wayland. It also uses the system's
  OpenGL libraries (`libOpenGL.so.0`, from libglvnd), which any desktop install has.
  Fedora 39, Ubuntu 22.04 and Debian 12 are too old; for those, build inside an
  older-distro container.

## Where circuits are saved

`CustomLibrary::circuits_dir()` picks the first of these that applies:

1. `$LOGISYN_CIRCUITS_DIR`
2. In portable builds (`-DLOGISYN_PORTABLE=ON`, which the `release` preset and the AppImage use):
   `circuits/` next to the `.AppImage`, or next to the executable
3. `-DLOGISYN_CIRCUITS_DIR=...` at configure time (default: `qt/logiSYN/circuits`)

## How custom circuits are simulated

On submit, a custom circuit with no flip-flops, latches, registers, clocks or loops, and at most
16 input bits, runs as one gate (`TruthTableGate`). That gate looks its outputs up in a table of
every input combination and changes them after the circuit's longest gate chain. The table is
built on the first submit that uses the circuit, by a `QThreadPool` of 4 workers, one quarter of
the rows each (`truthtable.h`), and shared by every copy until the circuit is edited. Other
custom circuits are expanded into their gates.
