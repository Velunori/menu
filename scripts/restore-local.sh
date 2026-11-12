#!/usr/bin/env bash
set -euo pipefail
config_path="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/shell.json"
backup=$(mktemp "${config_path}.before-menu-restore.XXXXXXXX")
cp -p "$config_path" "$backup"
# Disabling a clone re-enables the built-in menu it replaced.
omarchy plugin disable velunori.menu || echo 'Disable IPC interrupted; restarting to apply the saved configuration.' >&2
# A kept-loaded menu instance is only replaced by a restart.
omarchy restart shell
echo "Built-in Omarchy menu restored. Configuration backup: $backup"
