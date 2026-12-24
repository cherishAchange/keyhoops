#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="KeyHoops"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
BUNDLE_ID="com.naviot.keyhoops"
VERSION="1.0.0"

UNIVERSAL=false
RELEASE_SIGN=false

for arg in "$@"; do
    case "$arg" in
        --universal) UNIVERSAL=true ;;
        --release) RELEASE_SIGN=true ;;
    esac
done

cd "$ROOT_DIR"

if [ "$UNIVERSAL" = true ]; then
    echo "Building $APP_NAME (Universal: arm64 + x86_64)..."
    swift build -c release --arch arm64
    swift build -c release --arch x86_64
    ARM_BIN="$ROOT_DIR/.build/arm64-apple-macosx/release/$APP_NAME"
    X86_BIN="$ROOT_DIR/.build/x86_64-apple-macosx/release/$APP_NAME"
else
    echo "Building $APP_NAME (release)..."
    swift build -c release
    BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
fi

echo "Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

if [ "$UNIVERSAL" = true ]; then
    lipo -create "$ARM_BIN" "$X86_BIN" -output "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
    lipo -info "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
else
    cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
fi

if [ -f "$ROOT_DIR/Assets/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Assets/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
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
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.entertainment</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSInputMonitoringUsageDescription</key>
    <string>KeyHoops 需要监听键盘按键来触发桌面投篮动画并统计按键次数（不会记录或上传任何输入内容）。</string>
</dict>
</plist>
EOF

# Choose signing identity:
# - Prefer Developer ID Application (required for public distribution & Apple Notarization)
# - Fallback to Apple Development (for local dev), then ad-hoc
DEV_ID_SIGN="$(security find-identity -v -p codesigning | grep "Developer ID Application:" | head -n 1 | awk -F'"' '{print $2}' || true)"
APPLE_DEV_SIGN="$(security find-identity -v -p codesigning | grep "Apple Development:" | head -n 1 | awk -F'"' '{print $2}' || true)"

if [ "$RELEASE_SIGN" = true ] && [ -z "$DEV_ID_SIGN" ]; then
    echo "Error: --release requires a 'Developer ID Application' certificate in your keychain." >&2
    exit 1
fi

if [ -n "$DEV_ID_SIGN" ]; then
    echo "Signing with Developer ID (Hardened Runtime): $DEV_ID_SIGN"
    codesign --force --deep --options runtime --timestamp --sign "$DEV_ID_SIGN" --identifier "$BUNDLE_ID" "$APP_BUNDLE"
elif [ -n "$APPLE_DEV_SIGN" ]; then
    echo "Signing with Apple Development: $APPLE_DEV_SIGN"
    codesign --force --deep --sign "$APPLE_DEV_SIGN" --identifier "$BUNDLE_ID" "$APP_BUNDLE"
else
    echo "Signing ad-hoc (no Apple certificate found)"
    codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
fi

codesign --verify --deep --strict "$APP_BUNDLE"
echo "Done! Built & verified: $APP_BUNDLE"
