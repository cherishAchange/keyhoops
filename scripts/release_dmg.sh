#!/usr/bin/env bash
set -euo pipefail

# Builds Universal KeyHoops.app, signs with Developer ID Application (Hardened Runtime),
# packages KeyHoops-1.0.0-Universal.dmg, and optionally notarizes & staples via Apple notarytool.
#
# Usage:
#   ./scripts/release_dmg.sh                          # Build + sign Universal DMG (no notarization)
#   ./scripts/release_dmg.sh --notarize               # Build + sign + Apple Notarize + Staple (uses profile 'keyhoops-notary')
#   ./scripts/release_dmg.sh --notarize --profile XXX # Use a custom notarytool keychain profile

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="KeyHoops"
VERSION="1.0.0"
DIST_DIR="$ROOT_DIR/dist"
STAGING_DIR="$DIST_DIR/dmg_staging"
DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-Universal.dmg"

NOTARIZE=false
PROFILE="keyhoops-notary"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --notarize) NOTARIZE=true; shift ;;
        --profile) PROFILE="$2"; shift 2 ;;
        *) echo "Unknown arg: $1" >&2; exit 1 ;;
    esac
done

# 1. Build Universal + Developer ID signed .app
"$SCRIPT_DIR/build_app.sh" --universal --release

# 2. Prepare clean DMG staging folder with KeyHoops.app + Applications symlink
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$DIST_DIR/$APP_NAME.app" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

echo "Creating DMG: $DMG_PATH ..."
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$STAGING_DIR"

# 3. Sign DMG with Developer ID Application
DEV_ID_SIGN="$(security find-identity -v -p codesigning | grep "Developer ID Application:" | head -n 1 | awk -F'"' '{print $2}' || true)"
if [ -n "$DEV_ID_SIGN" ]; then
    echo "Signing DMG with: $DEV_ID_SIGN"
    codesign --force --timestamp --sign "$DEV_ID_SIGN" "$DMG_PATH"
fi

# 4. Optional Apple Notarization + Stapling
if [ "$NOTARIZE" = true ]; then
    echo "Submitting DMG to Apple Notary Service (profile: $PROFILE)..."
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$PROFILE" --wait

    echo "Stapling notarization ticket to DMG..."
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"

    echo "Verifying Gatekeeper assessment..."
    spctl --assess --type open --context context:primary-signature -v "$DMG_PATH" || true
    echo "✅ Notarized & stapled DMG ready for public distribution!"
else
    echo "✅ Signed Universal DMG ready at: $DMG_PATH"
    echo "   To notarize for zero Gatekeeper warnings on other Macs, run:"
    echo "   ./scripts/release_dmg.sh --notarize"
fi
