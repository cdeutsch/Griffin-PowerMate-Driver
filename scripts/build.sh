#!/bin/bash
# Builds "PowerMate Volume.app" (universal: arm64 + x86_64) into dist/, signs it, and with
# --notarize also notarizes and staples it.
#
#   scripts/build.sh              build and sign (ad-hoc if no identity is configured)
#   scripts/build.sh --notarize   build, sign with Developer ID, notarize, staple
#
# Signing settings come from the environment or from scripts/signing.env (gitignored).
# See scripts/signing.env.example.

set -euo pipefail
cd "$(dirname "$0")/.."

NOTARIZE=0
[ "${1:-}" = "--notarize" ] && NOTARIZE=1

# Environment wins over the file: remember what was set before sourcing it.
ENV_IDENTITY="${PM_SIGN_IDENTITY:-}"
ENV_PROFILE="${PM_NOTARY_PROFILE:-}"
if [ -f scripts/signing.env ]; then
  # shellcheck disable=SC1091
  source scripts/signing.env
fi
IDENTITY="${ENV_IDENTITY:-${PM_SIGN_IDENTITY:-}}"
PROFILE="${ENV_PROFILE:-${PM_NOTARY_PROFILE:-}}"

APP="dist/PowerMate Volume.app"
BUILD_ARGS=(-c release --arch arm64 --arch x86_64 --product PowerMateVolume)

echo "Building universal release binary..."
swift build "${BUILD_ARGS[@]}"
BIN="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/PowerMateVolume"
lipo -info "$BIN"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/PowerMateVolume"
mkdir -p "$APP/Contents/Resources"
cp scripts/Info.plist "$APP/Contents/Info.plist"
cp scripts/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

if [ -n "$IDENTITY" ]; then
  echo "Signing with: $IDENTITY"
  # Hardened runtime, no entitlements: the app needs no sandbox exceptions.
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
else
  echo "No PM_SIGN_IDENTITY set: signing ad-hoc (runs on this Mac only)."
  codesign --force --sign - "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

if [ "$NOTARIZE" = 1 ]; then
  if [ -z "$IDENTITY" ] || [ -z "$PROFILE" ]; then
    echo "--notarize needs PM_SIGN_IDENTITY and PM_NOTARY_PROFILE (see scripts/signing.env.example)." >&2
    exit 1
  fi
  ZIP="dist/PowerMateVolume.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Submitting for notarization (this can take a few minutes)..."
  xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  spctl --assess --type execute --verbose "$APP"
  echo "Notarized: $APP (zip for sharing: $ZIP)"
fi

echo "Done: $APP"
