#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="QuickTranslate"
# Do not change this identifier after users have granted macOS TCC permissions.
BUNDLE_ID="com.local.QuickTranslate"
BUILD_DIR="$PROJECT_DIR/.build/release"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICON_ICNS="$PROJECT_DIR/Assets/AppIcon.icns"
SIGNING_IDENTITY="${QT_CODESIGN_IDENTITY:--}"

cd "$PROJECT_DIR"

swift "$PROJECT_DIR/scripts/generate_icons.swift"

swift build -c release --disable-sandbox

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
cp "$ICON_ICNS" "$RESOURCES_DIR/AppIcon.icns"
cp "$PROJECT_DIR/Assets/AppIcon-source.jpg" "$RESOURCES_DIR/AppIcon-source.jpg"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.1</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo -n "APPL????" > "$CONTENTS_DIR/PkgInfo"

if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo "WARNING: signing with ad-hoc identity. This is suitable for local development only;"
    echo "         macOS may ask for Accessibility / Screen Recording permission again after rebuilds."
    codesign --force --deep --sign - "$APP_BUNDLE"
else
    echo "==> Signing with stable identity: $SIGNING_IDENTITY"
    codesign --force --deep --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$APP_BUNDLE"
    codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
fi

echo "Built: $APP_BUNDLE"
