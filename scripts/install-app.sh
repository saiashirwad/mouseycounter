#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MouseyCounter"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILT_APP="$ROOT_DIR/dist/$APP_NAME.app"
TARGET_APP="/Applications/$APP_NAME.app"

"$ROOT_DIR/scripts/build-app.sh"

if [[ -d "$TARGET_APP" ]]; then
  echo "Updating existing $TARGET_APP in place"
  rsync -a --delete "$BUILT_APP/" "$TARGET_APP/"
else
  echo "Installing $BUILT_APP -> $TARGET_APP"
  cp -R "$BUILT_APP" "$TARGET_APP"
fi

echo "Installed: $TARGET_APP"
echo "If macOS permissions stop working, re-grant Accessibility/Input Monitoring for $TARGET_APP."
