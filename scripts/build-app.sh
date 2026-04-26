#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MouseyCounter"
BUNDLE_ID="local.mouseycounter.app"
SIGN_IDENTITY="${SIGN_IDENTITY:-MouseyCounter Local}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/dist/$APP_NAME.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"

cd "$ROOT_DIR"
swift build -c release

rm -rf "$APP_DIR"
mkdir -p "$MACOS"
cp "$ROOT_DIR/.build/release/mouseycounter" "$MACOS/$APP_NAME"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
PLIST

# Sign so macOS treats it like a normal local app.
# Default is the local certificate created by scripts/create-local-signing-cert.sh.
# Override with SIGN_IDENTITY=- for ad-hoc signing, or any other codesigning identity.
if [[ "$SIGN_IDENTITY" != "-" ]] && ! security find-identity -v -p codesigning | grep -F "$SIGN_IDENTITY" >/dev/null; then
  echo "Missing valid code-signing identity: $SIGN_IDENTITY" >&2
  echo "Run: ./scripts/create-local-signing-cert.sh" >&2
  echo "Or use ad-hoc signing: SIGN_IDENTITY=- $0" >&2
  exit 1
fi
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR" >/dev/null

echo "Built: $APP_DIR"
echo "You can now drag dist/$APP_NAME.app into /Applications."
