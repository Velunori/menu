#!/usr/bin/env bash
set -euo pipefail
repo_dir=$(cd "$(dirname "$0")/.." && pwd -P)
core_dir="${VELUNORI_CORE_PATH:-$(dirname "$repo_dir")/core}"
layout="${VELUNORI_TEST_LAYOUT:-copy}"
[[ "$layout" == copy || "$layout" == symlink ]] || { echo 'Unknown test layout' >&2; exit 1; }
omarchy_dir="${OMARCHY_PATH:-/usr/share/omarchy}"
python3 - "$repo_dir/manifest.json" <<'PY'
import json, sys
manifest = json.load(open(sys.argv[1]))
assert manifest['id'] == 'velunori.menu' and manifest['kinds'] == ['menu'], 'Menu must stay a standalone menu plugin'
assert manifest['omarchy']['clonedFrom'] == 'omarchy.menu', 'Existing omarchy.menu routes must resolve to this plugin'
PY
# Menu logic is shared with Omarchy unchanged; a difference means an Omarchy
# update needs to be merged into this plugin.
cmp "$repo_dir/MenuModel.js" "$omarchy_dir/shell/plugins/menu/MenuModel.js"
runtime_dir=$(mktemp -d)
trap 'rm -rf "$runtime_dir"' EXIT
chmod 700 "$runtime_dir"
mkdir -p "$runtime_dir/velunori.menu" "$runtime_dir/velunori.core" "$runtime_dir/imports/qs"
cp "$repo_dir/"*.qml "$repo_dir/"*.js "$runtime_dir/velunori.menu/"
cp -r "$core_dir/kit" "$core_dir/components" "$core_dir/design" "$core_dir/assets" "$runtime_dir/velunori.core/"
if [[ "$layout" == symlink ]]; then
  mkdir "$runtime_dir/checkouts"
  mv "$runtime_dir/velunori.menu" "$runtime_dir/checkouts/menu"
  mv "$runtime_dir/velunori.core" "$runtime_dir/checkouts/core"
  ln -s core "$runtime_dir/checkouts/velunori.core"
  ln -s "$runtime_dir/checkouts/menu" "$runtime_dir/velunori.menu"
  ln -s "$runtime_dir/checkouts/core" "$runtime_dir/velunori.core"
fi
for module in Commons Ui; do
  ln -s "$omarchy_dir/shell/$module" "$runtime_dir/imports/qs/$module"
done
/usr/lib/qt6/bin/qmllint -I "$runtime_dir/imports" --unqualified info --missing-property warning --incompatible-type info \
  "$runtime_dir/velunori.menu/"*.qml > "$runtime_dir/lint.log" 2>&1 || { cat "$runtime_dir/lint.log"; exit 1; }
# Upstream code has benign lint warnings; unresolved imports and types are not.
if rg -q 'Failed to import|was not found|is not a type' "$runtime_dir/lint.log"; then cat "$runtime_dir/lint.log"; exit 1; fi
cp "$repo_dir/tests/ui.qml" "$runtime_dir/shell.qml"
# Layer-shell windows have no offscreen backend. The behaviour test runs the
# same file with its one PanelWindow swapped for a plain window.
test_menu=$(readlink -f "$runtime_dir/velunori.menu")/Menu.qml
sed -i -e 's/^  PanelWindow {$/  FloatingWindow { implicitWidth: 1280; implicitHeight: 800/' \
  -e '/^    anchors { top: true; bottom: true; left: true; right: true }$/d' \
  -e '/^    WlrLayershell\./d' -e '/^    exclusionMode:/d' "$test_menu"
rg -q '^  FloatingWindow \{' "$test_menu" && ! rg -q 'WlrLayershell\.|PanelWindow \{' "$test_menu"
for module in Commons Ui; do
  ln -s "$omarchy_dir/shell/$module" "$runtime_dir/$module"
done
mkdir -p "$runtime_dir/home"
# Reads Omarchy's real menu definitions; an empty HOME keeps user extensions out.
env -u WAYLAND_DISPLAY -u DISPLAY HOME="$runtime_dir/home" OMARCHY_PATH="$omarchy_dir" XDG_RUNTIME_DIR="$runtime_dir" XDG_CONFIG_HOME="$runtime_dir/config" XDG_STATE_HOME="$runtime_dir/state" \
  QML_IMPORT_PATH="$runtime_dir/imports" QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=generic QT_QUICK_BACKEND=software \
  timeout 15s quickshell -p "$runtime_dir/shell.qml" --no-color > "$runtime_dir/ui.log" 2>&1 || { cat "$runtime_dir/ui.log"; exit 1; }
cat "$runtime_dir/ui.log"
if [[ -n ${VELUNORI_PREVIEW_PATH:-} ]]; then rg -q 'MENU_PREVIEW_SAVED' "$runtime_dir/ui.log"; exit; fi
rg -q 'MENU_TEST_PASSED' "$runtime_dir/ui.log"
if rg -q 'MENU_TEST_FAILED|Failed to load|TypeError|ReferenceError|Binding loop|Unable to assign|Ignoring unresolvable import.*velunori' "$runtime_dir/ui.log"; then exit 1; fi
