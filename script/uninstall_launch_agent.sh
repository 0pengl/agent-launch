#!/usr/bin/env bash
set -euo pipefail

LABEL="${CODEX_HELPER_LABEL:-io.github.0pengl.AgentLaunch}"
PLIST_DIR="${CODEX_HELPER_PLIST_DIR:-$HOME/Library/LaunchAgents}"
PLIST_PATH="$PLIST_DIR/$LABEL.plist"
REMOVE_DATA=0
INSTALL_ROOT="${CODEX_HELPER_ROOT:-$HOME/Library/Application Support/CodexHelper}"

usage() {
  echo "usage: $0 [--remove-data]" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --remove-data)
      REMOVE_DATA=1
      shift
      ;;
    *)
      usage
      ;;
  esac
done

DOMAIN="gui/$(id -u)"
if [[ -f "$PLIST_PATH" ]]; then
  launchctl bootout "$DOMAIN" "$PLIST_PATH" >/dev/null 2>&1 || true
  rm -f "$PLIST_PATH"
else
  launchctl bootout "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
fi

if [[ "$REMOVE_DATA" -eq 1 ]]; then
  rm -rf "$INSTALL_ROOT"
fi

echo "Uninstalled $LABEL"
if [[ "$REMOVE_DATA" -eq 0 ]]; then
  echo "Data kept at: $INSTALL_ROOT"
fi
