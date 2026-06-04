#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: $0 /abs/path/to/automation-folder" >&2
  exit 2
}

[[ $# -eq 1 ]] || usage

TARGET_DIR="$1"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGENT_NAME="CodexHelperAgent"

mkdir -p "$TARGET_DIR/logs" "$TARGET_DIR/tmp" "$TARGET_DIR/requests" "$TARGET_DIR/processing" "$TARGET_DIR/results" "$TARGET_DIR/failed"

swift build --package-path "$ROOT_DIR" --product "$AGENT_NAME"
BUILD_AGENT_BINARY="$(swift build --package-path "$ROOT_DIR" --show-bin-path)/$AGENT_NAME"
TARGET_AGENT_BINARY="$TARGET_DIR/$AGENT_NAME"

cp "$BUILD_AGENT_BINARY" "$TARGET_AGENT_BINARY"
chmod +x "$TARGET_AGENT_BINARY"
rm -f "$TARGET_DIR/CodexHelper"

if command -v xattr >/dev/null 2>&1; then
  xattr -c "$TARGET_AGENT_BINARY" >/dev/null 2>&1 || true
fi

set +e
"$TARGET_AGENT_BINARY" --root "$TARGET_DIR" --queue-root "$TARGET_DIR" >/tmp/codex-helper-agent-package.verify.out 2>/tmp/codex-helper-agent-package.verify.err
AGENT_VERIFY_STATUS=$?
set -e

if [[ "$AGENT_VERIFY_STATUS" -ne 0 ]]; then
  echo "packaged agent failed verification with exit code $AGENT_VERIFY_STATUS" >&2
  cat /tmp/codex-helper-agent-package.verify.err >&2 || true
  exit 1
fi

if git -C "$ROOT_DIR" rev-parse --short HEAD >/dev/null 2>&1; then
  VERSION="$(git -C "$ROOT_DIR" rev-parse --short HEAD)"
else
  VERSION="unknown"
fi

cat >"$TARGET_DIR/codex-helper-version.txt" <<EOF
source=$ROOT_DIR
commit=$VERSION
agent=$TARGET_AGENT_BINARY
EOF

if [[ ! -f "$TARGET_DIR/tasks.json" ]]; then
  cat >"$TARGET_DIR/tasks.json" <<'EOF'
{
  "schemaVersion": 1,
  "tasks": []
}
EOF
fi

echo "Packaged $AGENT_NAME at $TARGET_AGENT_BINARY"
