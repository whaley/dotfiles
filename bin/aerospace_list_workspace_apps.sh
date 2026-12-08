#!/usr/bin/env bash
#
# Show the apps open on the focused workspace in a notification, each listed once.
# Floating windows are marked with (F).
#
# Usage: aerospace_list_workspace_apps.sh

set -euo pipefail

ws=$(aerospace list-workspaces --focused)
apps=$(aerospace list-windows --workspace focused --format '%{window-layout}|%{app-name}' \
    | awk -F'|' '{ app = $0; sub(/^[^|]*\|/, "", app); if ($1 == "floating") app = app " (F)"; if (!seen[app]++) print app }' \
    | paste -sd ',' - | sed 's/,/, /g')
terminal-notifier -title "Workspace: $ws" -message "${apps:-None}"
