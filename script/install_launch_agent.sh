#!/usr/bin/env bash
set -euo pipefail

AGENT_NAME="CodexHelperAgent"
LABEL="${CODEX_HELPER_LABEL:-io.github.0pengl.AgentLaunch}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_ROOT="${CODEX_HELPER_ROOT:-$HOME/Library/Application Support/CodexHelper}"
QUEUE_ROOT="${CODEX_HELPER_QUEUE_ROOT:-$INSTALL_ROOT}"
QUEUE_ROOTS_RAW="${CODEX_HELPER_QUEUE_ROOTS:-}"
PLIST_DIR="${CODEX_HELPER_PLIST_DIR:-$HOME/Library/LaunchAgents}"
PLIST_PATH="$PLIST_DIR/$LABEL.plist"
CONFIGURATION="debug"
LOAD_AGENT=1

usage() {
  echo "usage: $0 [--release] [--no-load]" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --release)
      CONFIGURATION="release"
      shift
      ;;
    --no-load)
      LOAD_AGENT=0
      shift
      ;;
    *)
      usage
      ;;
  esac
done

xml_escape() {
  printf '%s' "$1" \
    | sed -e 's/&/\&amp;/g' \
          -e 's/</\&lt;/g' \
          -e 's/>/\&gt;/g' \
          -e 's/"/\&quot;/g' \
          -e "s/'/\&apos;/g"
}

if [[ -n "$QUEUE_ROOTS_RAW" ]]; then
  IFS=':' read -r -a QUEUE_ROOTS <<<"$QUEUE_ROOTS_RAW"
else
  QUEUE_ROOTS=("$QUEUE_ROOT")
fi

SWIFT_BUILD_ARGS=(--package-path "$ROOT_DIR" --configuration "$CONFIGURATION")
swift build "${SWIFT_BUILD_ARGS[@]}" --product "$AGENT_NAME"
BUILD_DIR="$(swift build "${SWIFT_BUILD_ARGS[@]}" --show-bin-path)"

mkdir -p \
  "$INSTALL_ROOT/bin" \
  "$INSTALL_ROOT/logs" \
  "$INSTALL_ROOT/tmp" \
  "$PLIST_DIR"

for queue_root in "${QUEUE_ROOTS[@]}"; do
  mkdir -p \
    "$queue_root/requests" \
    "$queue_root/processing" \
    "$queue_root/results" \
    "$queue_root/failed"
done

cp "$BUILD_DIR/$AGENT_NAME" "$INSTALL_ROOT/bin/$AGENT_NAME"
chmod +x "$INSTALL_ROOT/bin/$AGENT_NAME"
rm -f "$INSTALL_ROOT/bin/CodexHelper"

if command -v xattr >/dev/null 2>&1; then
  xattr -c "$INSTALL_ROOT/bin/$AGENT_NAME" >/dev/null 2>&1 || true
fi

if [[ ! -f "$INSTALL_ROOT/tasks.json" ]]; then
  cat >"$INSTALL_ROOT/tasks.json" <<'JSON'
{
  "schemaVersion": 1,
  "tasks": []
}
JSON
fi

if git -C "$ROOT_DIR" rev-parse --short HEAD >/dev/null 2>&1; then
  VERSION="$(git -C "$ROOT_DIR" rev-parse --short HEAD)"
else
  VERSION="unknown"
fi

cat >"$INSTALL_ROOT/codex-helper-version.txt" <<EOF
source=$ROOT_DIR
commit=$VERSION
configuration=$CONFIGURATION
root=$INSTALL_ROOT
queueRoots=${QUEUE_ROOTS[*]}
EOF

AGENT_BINARY_ESCAPED="$(xml_escape "$INSTALL_ROOT/bin/$AGENT_NAME")"
INSTALL_ROOT_ESCAPED="$(xml_escape "$INSTALL_ROOT")"
STDOUT_ESCAPED="$(xml_escape "$INSTALL_ROOT/logs/agent.stdout.log")"
STDERR_ESCAPED="$(xml_escape "$INSTALL_ROOT/logs/agent.stderr.log")"
LABEL_ESCAPED="$(xml_escape "$LABEL")"

PROGRAM_QUEUE_ARGS=""
WATCH_PATHS=""
for queue_root in "${QUEUE_ROOTS[@]}"; do
  queue_root_escaped="$(xml_escape "$queue_root")"
  requests_escaped="$(xml_escape "$queue_root/requests")"
  PROGRAM_QUEUE_ARGS="$PROGRAM_QUEUE_ARGS
    <string>--queue-root</string>
    <string>$queue_root_escaped</string>"
  WATCH_PATHS="$WATCH_PATHS
    <string>$requests_escaped</string>"
done

cat >"$PLIST_PATH" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL_ESCAPED</string>
  <key>ProgramArguments</key>
  <array>
    <string>$AGENT_BINARY_ESCAPED</string>
    <string>--root</string>
    <string>$INSTALL_ROOT_ESCAPED</string>
$PROGRAM_QUEUE_ARGS
  </array>
  <key>WatchPaths</key>
  <array>
$WATCH_PATHS
  </array>
  <key>StandardOutPath</key>
  <string>$STDOUT_ESCAPED</string>
  <key>StandardErrorPath</key>
  <string>$STDERR_ESCAPED</string>
  <key>ProcessType</key>
  <string>Background</string>
</dict>
</plist>
PLIST

plutil -lint "$PLIST_PATH" >/dev/null

if [[ "$LOAD_AGENT" -eq 1 ]]; then
  DOMAIN="gui/$(id -u)"
  launchctl bootout "$DOMAIN" "$PLIST_PATH" >/dev/null 2>&1 || true
  launchctl bootstrap "$DOMAIN" "$PLIST_PATH"
  launchctl kickstart -k "$DOMAIN/$LABEL"
fi

echo "Installed $LABEL"
echo "Root: $INSTALL_ROOT"
echo "Queue roots:"
for queue_root in "${QUEUE_ROOTS[@]}"; do
  echo "- $queue_root"
done
echo "Plist: $PLIST_PATH"
