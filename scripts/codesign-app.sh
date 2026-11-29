#!/usr/bin/env bash
# Sign SayItFlow.app for Gatekeeper/notarization.
set -euo pipefail

APP="${1:?Usage: codesign-app.sh /path/to/SayItFlow.app}"
IDENTITY="${SIGN_IDENTITY:?Set SIGN_IDENTITY to your Developer ID Application certificate name}"

ENTITLEMENTS="${ENTITLEMENTS:-$(dirname "$0")/../apps/macos/SayItFlow/SayItFlow.entitlements}"

echo "==> Signing embedded frameworks"
if [[ -d "$APP/Contents/Frameworks" ]]; then
  shopt -s nullglob
  for item in "$APP/Contents/Frameworks"/*.dylib "$APP/Contents/Frameworks"/*.framework; do
    codesign --force --options runtime --timestamp --sign "$IDENTITY" "$item"
  done
  shopt -u nullglob
fi

echo "==> Signing app bundle"
if [[ -f "$ENTITLEMENTS" ]]; then
  codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$IDENTITY" "$APP"
else
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
fi

codesign --verify --deep --strict --verbose=2 "$APP"
echo "Signed: $APP"

if [[ "${NOTARIZE:-0}" == "1" ]]; then
  : "${NOTARY_APPLE_ID:?Set NOTARY_APPLE_ID}"
  : "${NOTARY_TEAM_ID:?Set NOTARY_TEAM_ID}"
  : "${NOTARY_PASSWORD:?Set NOTARY_PASSWORD (app-specific password)}"
  TMPDIR_NOTARIZE="$(mktemp -d -t sayitflow-notarize)"
  trap 'rm -rf "$TMPDIR_NOTARIZE"' EXIT
  ZIP="$TMPDIR_NOTARIZE/SayItFlow.zip"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "==> Submitting for notarization"
  xcrun notarytool submit "$ZIP" \
    --apple-id "$NOTARY_APPLE_ID" \
    --team-id "$NOTARY_TEAM_ID" \
    --password "$NOTARY_PASSWORD" \
    --wait
  xcrun stapler staple "$APP"
  echo "Notarized and stapled: $APP"
fi
