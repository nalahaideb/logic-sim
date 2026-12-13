#!/usr/bin/env bash
# Builds a logiSYN AppImage on this machine: compiles logiSYN from source, runs the tests, and packs
# the program with every library it needs into one file that testers can run.
#
#   make-appimage.sh                  package the current working tree (version = git describe, may end in -dirty)
#   make-appimage.sh v0.3.0           package exactly what tag v0.3.0 contains (any git ref works)
#   make-appimage.sh v0.3.0 --skip-tests
#   make-appimage.sh --verbose        also stream every step's full output to the terminal
#
# Output: qt/logiSYN/build/dist/logiSYN-<version>-x86_64.AppImage
# Full log: qt/logiSYN/build/package/<version>/make-appimage.log (on failure its tail is printed)
#
# Needed on THIS (build) machine only: Qt 6, cmake, ninja, curl, git, and patchelf >= 0.18
# (sudo dnf install patchelf). linuxdeploy is downloaded by the script on its first run.
# Testers install nothing: they get the .AppImage file and run it (Fedora 40 or newer).
#
# With a ref, the code is exported with `git archive` into build/snapshot/<version>/, so uncommitted
# changes never end up in a release. The tests run first (in their own build folder) and a failure
# stops the script; the tests are never part of the package.
#
# Only reads git (archive / describe / rev-parse): never tags, commits or pushes.
set -euo pipefail

# pinned tool versions (https://github.com/linuxdeploy): bump deliberately, not by "continuous"
LINUXDEPLOY_TAG="1-alpha-20251107-1"
LINUXDEPLOY_QT_TAG="1-alpha-20250213-1"

usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit "${1:-0}"; }   # the header above

ref=""
run_tests=1
verbose=0
for arg in "$@"; do
    case "$arg" in
        --skip-tests) run_tests=0 ;;
        -v|--verbose) verbose=1 ;;
        -h|--help)    usage 0 ;;
        -*)           echo "unknown option: $arg" >&2; usage 1 ;;
        *)            [[ -z "$ref" ]] || { echo "only one git ref allowed" >&2; exit 1; }; ref="$arg" ;;
    esac
done

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
app_dir="$(cd "$script_dir/.." && pwd)"                       # qt/logiSYN (working tree)
repo_root="$(git -C "$app_dir" rev-parse --show-toplevel)"
work="$app_dir/build"                                          # gitignored
app_rel="qt/logiSYN"

for tool in cmake ninja curl git; do
    command -v "$tool" >/dev/null || { echo "missing required tool: $tool" >&2; exit 1; }
done
qmake_bin="$(command -v qmake6 || command -v qmake || true)"
[[ -n "$qmake_bin" ]] || { echo "qmake6 not found (needed by linuxdeploy-plugin-qt)" >&2; exit 1; }

# linuxdeploy's bundled patchelf (0.15) corrupts Fedora 42 libraries when it sets their rpath: it
# moves the .init code without updating DT_INIT, so the AppImage segfaults on start. 0.18 is fine.
patchelf_bin="${PATCHELF:-$(command -v patchelf || true)}"
patchelf_ver=""
if [[ -n "$patchelf_bin" ]]; then
    patchelf_ver="$("$patchelf_bin" --version 2>/dev/null | awk '{print $2}' || true)"
fi
if [[ -z "$patchelf_ver" ]] || ! printf '0.18\n%s\n' "$patchelf_ver" | sort -VC; then
    echo "Building the AppImage needs patchelf 0.18 or newer on this machine (found: ${patchelf_ver:-none})." >&2
    echo "Install it once with:  sudo dnf install patchelf   (or set PATCHELF=/path/to/patchelf)" >&2
    echo "This is a build tool only: testers don't need it, they just run the .AppImage file." >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# version + log
# ---------------------------------------------------------------------------
if [[ -n "$ref" ]]; then
    git -C "$repo_root" rev-parse --verify --quiet "$ref^{commit}" >/dev/null \
        || { echo "not a git ref: $ref" >&2; exit 1; }
    version="$(git -C "$repo_root" describe --tags --always "$ref")"
else
    version="$(git -C "$repo_root" describe --tags --always --dirty)"
fi
version="${version//\//-}"

build="$work/package/$version"
appdir="$build/AppDir"
dist="$work/dist"
output="logiSYN-$version-x86_64.AppImage"
log="$build/make-appimage.log"
mkdir -p "$build"
: > "$log"

# run "<step>" cmd...: one line on screen, full output in $log; on failure show the log's tail and stop
run() {
    local step="$1"; shift
    echo "==> $step"
    echo -e "\n===== $step\n\$ $*" >> "$log"
    local rc=0
    if (( verbose )); then
        "$@" 2>&1 | tee -a "$log" || rc=$?
    else
        "$@" >> "$log" 2>&1 || rc=$?
    fi
    if (( rc != 0 )); then
        echo >&2
        echo "FAILED: $step (exit $rc). Last lines of the log:" >&2
        tail -n 30 "$log" | sed 's/^/    /' >&2
        echo >&2
        echo "full log: $log" >&2
        exit "$rc"
    fi
}

echo "logiSYN $version  (log: $log)"

# ---------------------------------------------------------------------------
# 1. source
# ---------------------------------------------------------------------------
if [[ -n "$ref" ]]; then
    src="$work/snapshot/$version"
    export_snapshot() {
        rm -rf "$src" && mkdir -p "$src"
        git -C "$repo_root" archive --format=tar "$ref" | tar -x -C "$src"
    }
    run "exporting $ref to build/snapshot/$version" export_snapshot
    if ! grep -q LOGISYN_PORTABLE "$src/$app_rel/CMakeLists.txt"; then
        echo "warning: $ref predates portable builds; its AppImage will save circuits to the build machine's path" >&2
    fi
else
    src="$repo_root"
    echo "==> using the working tree"
fi

# ---------------------------------------------------------------------------
# 2. tests (separate build folder, never packaged)
# ---------------------------------------------------------------------------
if (( run_tests )); then
    test_src="$src/$app_rel"
    if [[ ! -f "$test_src/tests/CMakeLists.txt" ]]; then
        # qt/logiSYN/tests/ is gitignored, so a snapshot has none: run today's tests against the snapshot
        echo "    (snapshot has no tests/, it isn't tracked in git: using the working tree's tests)"
        cp -r "$app_dir/tests" "$test_src/tests"
    fi
    run "configuring tests" cmake -S "$test_src" -B "$build/tests" -G Ninja \
        -DCMAKE_BUILD_TYPE=Debug -DLOGISYN_BUILD_TESTS=ON -DLOGISYN_VERSION="$version"
    run "building tests" cmake --build "$build/tests" -j"$(nproc)"
    run "running tests" env QT_QPA_PLATFORM=offscreen ctest --test-dir "$build/tests" --output-on-failure
    echo "    $(grep -E 'tests passed' "$log" | tail -n 1)"
else
    echo "==> skipping tests (--skip-tests)"
fi

# ---------------------------------------------------------------------------
# 3. release build, installed into the AppDir
# ---------------------------------------------------------------------------
run "configuring release" cmake -S "$src/$app_rel" -B "$build/release" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DLOGISYN_PORTABLE=ON -DLOGISYN_VERSION="$version" \
    -DCMAKE_INSTALL_PREFIX=/usr
run "building release" cmake --build "$build/release" -j"$(nproc)"
rm -rf "$appdir"
# --strip uses the system's strip on our binary (linuxdeploy's own strip is disabled below)
run "installing into AppDir" env DESTDIR="$appdir" cmake --install "$build/release" --strip

# ---------------------------------------------------------------------------
# 4. linuxdeploy + Qt plugin (downloaded once per pinned version)
# ---------------------------------------------------------------------------
tools="$work/tools"
mkdir -p "$tools"
fetch() {   # fetch <repo> <tag> <asset>: prints the local path
    local dest="$tools/$2-$3"
    if [[ ! -x "$dest" ]]; then
        echo "==> downloading $3 ($2)" >&2
        curl -fsSL --retry 3 -o "$dest.part" "https://github.com/linuxdeploy/$1/releases/download/$2/$3"
        chmod +x "$dest.part"
        mv "$dest.part" "$dest"
    fi
    echo "$dest"
}
linuxdeploy="$(fetch linuxdeploy "$LINUXDEPLOY_TAG" linuxdeploy-x86_64.AppImage)"
plugin_qt="$(fetch linuxdeploy-plugin-qt "$LINUXDEPLOY_QT_TAG" linuxdeploy-plugin-qt-x86_64.AppImage)"
# linuxdeploy looks for plugins named linuxdeploy-plugin-<name>*  next to itself or on PATH
ln -sf "$plugin_qt" "$tools/linuxdeploy-plugin-qt-x86_64.AppImage"

# ---------------------------------------------------------------------------
# 5. package
# ---------------------------------------------------------------------------
desktop_args=()
if [[ ! -f "$appdir/usr/share/applications/logisyn.desktop" ]]; then
    # older snapshots don't install these: use the current ones
    desktop_args=(--desktop-file "$script_dir/logisyn.desktop" --icon-file "$script_dir/logisyn.png")
fi

# QML files scanned for imports: only the app's own module (scanning qt/logiSYN would also pick up
# tests/ and build/, and bundle QtTest, Qt3D, VirtualKeyboard, ...)
qml_dir="$build/release/logic_sim"
[[ -f "$qml_dir/qmldir" ]] || qml_dir="$src/$app_rel"   # older snapshots: their source folder has no build/

# Extra platform plugins (xcb is always deployed): offscreen for the smoke test below, and wayland to
# run natively on Wayland desktops. Only the ones this machine's Qt has: the wayland plugin is part of
# qt6-qtbase-gui from Qt 6.10 but a separate package (qt6-qtwayland) before, and older versions name it
# libqwayland-generic.so / libqwayland-egl.so. Without it the app still runs there, through XWayland.
qt_platforms="$("$qmake_bin" -query QT_INSTALL_PLUGINS)/platforms"
extra_platforms=()
for plugin in "$qt_platforms"/libqoffscreen.so "$qt_platforms"/libqwayland*.so; do
    [[ -f "$plugin" ]] && extra_platforms+=("$(basename "$plugin")")
done
if [[ " ${extra_platforms[*]} " != *" libqwayland"* ]]; then
    echo "    note: this Qt has no Wayland platform plugin (Fedora: sudo dnf install qt6-qtwayland);"
    echo "          the AppImage will run on Wayland desktops through XWayland"
fi

package() (   # subshell: the cd and exports stay local
    cd "$dist"
    export PATH="$tools:$PATH"
    export QMAKE="$qmake_bin"
    export PATCHELF="$patchelf_bin"
    export QML_SOURCES_PATHS="$qml_dir"
    export EXTRA_PLATFORM_PLUGINS="$(IFS=';'; echo "${extra_platforms[*]}")"
    export LDAI_OUTPUT="$output" OUTPUT="$output"
    export APPIMAGE_EXTRACT_AND_RUN=1                 # the tools then work without FUSE
    # linuxdeploy's bundled strip (binutils 2.35) can't read the .relr.dyn sections of Fedora's
    # libraries, and a failed strip aborts linuxdeploy. Those libraries are already stripped anyway.
    export NO_STRIP=1
    "$linuxdeploy" --appdir "$appdir" "${desktop_args[@]}" --plugin qt --output appimage
)
mkdir -p "$dist"
rm -f "$dist/$output"
run "packaging with linuxdeploy" package

[[ -f "$dist/$output" ]] || { echo "linuxdeploy finished but $output is missing; see $log" >&2; exit 1; }

# start the packaged app (the AppDir that was just squashed into the AppImage) without a display:
# it must still be running after 5 s. AppRun execs the binary, so timeout stops the app itself.
smoke_test() {
    local rc=0
    QT_QPA_PLATFORM=offscreen timeout 5 "$appdir/AppRun" || rc=$?
    if (( rc == 124 )); then echo "still running after 5 s: ok"; return 0; fi
    echo "the app exited with code $rc during startup (139 = segfault)"
    return 1
}
run "smoke-testing the packaged app" smoke_test

echo
echo "done ($(du -h "$dist/$output" | cut -f1)). To run it yourself:"
echo "    $dist/$output"
echo
echo "To send to testers: just that one file. They run it with"
echo "    chmod +x $output && ./$output"
echo "from the folder they saved it to; their circuits go in a circuits/ folder next to it."
