#!/usr/bin/env bash
set -euo pipefail
repo_dir=$(cd "$(dirname "$0")/.." && pwd -P)
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
plugin_dir="$config_dir/plugins/velunori.menu"
core_dir="$config_dir/plugins/velunori.core"
for executable in omarchy omarchy-shell python3; do
  command -v "$executable" >/dev/null || { echo "Missing: $executable" >&2; exit 1; }
done
# Only the core design kit is required; either bar may be active.
python3 - "$core_dir/manifest.json" <<'PY'
import json,sys
core=json.load(open(sys.argv[1]))
assert core['id']=='velunori.core' and tuple(map(int,core['version'].split('.'))) >= (0,4,1), 'Core 0.4.1 or later required'
PY
bash "$core_dir/scripts/prepare-dev-layout.sh"
if [[ -e "$plugin_dir" || -L "$plugin_dir" ]]; then
  [[ -L "$plugin_dir" && $(readlink -f "$plugin_dir") == "$repo_dir" ]] || { echo "Refusing to replace $plugin_dir" >&2; exit 1; }
fi
[[ $(omarchy-shell shell ping) == ok ]]
omarchy-shell shell listPlugins | python3 -c '
import json,sys
others=[p["id"] for p in json.load(sys.stdin) if p.get("enabled") and p.get("clonedFrom")=="omarchy.menu" and p["id"]!="velunori.menu"]
if others: sys.exit("Another menu replacement is active: " + ", ".join(others))
'
backup=$(mktemp "$config_dir/shell.json.before-velunori-menu.XXXXXXXX")
cp -p "$config_dir/shell.json" "$backup"
echo "Configuration backup: $backup"
[[ -L "$plugin_dir" ]] || ln -s "$repo_dir" "$plugin_dir"
omarchy-shell shell rescanPlugins
ready=false
for attempt in {1..30}; do
  if omarchy-shell shell listPlugins | python3 -c 'import json,sys; sys.exit(0 if any(p.get("id")=="velunori.menu" for p in json.load(sys.stdin)) else 1)'; then ready=true; break; fi
  sleep 0.2
done
[[ $ready == true ]] || { echo 'Menu plugin discovery failed; configuration was not changed.' >&2; exit 1; }
python3 "$repo_dir/scripts/migrate.py" "$config_dir/shell.json"
# Enabling a clone disables omarchy.menu and routes its IPC id here. The write
# triggers a hot reload during which IPC can stop answering even though the
# configuration was saved, and a kept-loaded menu instance is only replaced by
# a restart, so restart and then ask the implementation who it is.
if ! omarchy plugin enable velunori.menu; then
  echo 'Enable IPC interrupted; restarting to verify the saved configuration.' >&2
fi
omarchy restart shell
ready=false
for attempt in {1..60}; do
  if [[ $(omarchy-shell shell call omarchy.menu identity '{}' 2>/dev/null) == velunori.menu ]] && python3 - "$config_dir/shell.json" <<'PY'
import json, sys
config = json.load(open(sys.argv[1]))
layout = config.get('bar', {}).get('layout', {})
ids = [entry.get('id') if isinstance(entry, dict) else entry for rows in layout.values() for entry in rows]
sys.exit(0 if ids.count('velunori.menu') == 1 and 'omarchy.menu' not in ids else 1)
PY
  then ready=true; break; fi
  sleep 0.25
done
if [[ $ready != true ]]; then
  cp -p "$backup" "$config_dir/shell.json"
  omarchy restart shell || true
  echo "The replacement menu did not load; restored $backup" >&2
  exit 1
fi
echo 'Velunori Menu installed. Open it with the usual menu shortcut or: omarchy menu'
echo "Restore: bash $repo_dir/scripts/restore-local.sh"
