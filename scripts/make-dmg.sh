#!/usr/bin/env bash
# Build SayItFlow.dmg — SayItFlow installer (Desert Ant Voz ANE STT)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEME=SayItFlow
CONFIG=Release
STAGING="$ROOT/build/dmg-staging"
DMG="$ROOT/build/SayItFlow.dmg"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "ERROR: Full Xcode required." >&2
  exit 1
fi

echo "==> Build SayItFlow.app"
cd "$ROOT/apps/macos"
xcodebuild -scheme "$SCHEME" -configuration "$CONFIG" -destination 'platform=macOS,arch=arm64' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO build

BUILT_DIR="$(xcodebuild -scheme "$SCHEME" -configuration "$CONFIG" -destination 'platform=macOS,arch=arm64' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -showBuildSettings 2>/dev/null | awk -F' = ' '/^[[:space:]]*BUILT_PRODUCTS_DIR = / {print $2; exit}')"
APP="$BUILT_DIR/SayItFlow.app"
if [[ ! -d "$APP" ]]; then
  echo "ERROR: SayItFlow.app not found at $APP after build" >&2
  exit 1
fi

sign_nested_frameworks() {
  local app="$1"
  shift
  local fw_dir="$app/Contents/Frameworks"
  if [[ -d "$fw_dir" ]]; then
    shopt -s nullglob
    for item in "$fw_dir"/*.dylib "$fw_dir"/*.framework; do
      codesign --force "$@" "$item"
    done
    shopt -u nullglob
  fi
}

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  echo "==> Code sign (SIGN_IDENTITY set)"
  NOTARIZE="${NOTARIZE:-0}" "$ROOT/scripts/codesign-app.sh" "$APP"
else
  IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  AUTO_IDENTITY="$(printf '%s\n' "$IDENTITIES" | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1)"
  if [[ -z "$AUTO_IDENTITY" ]]; then
    AUTO_IDENTITY="$(printf '%s\n' "$IDENTITIES" | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -n 1)"
  fi
  ENTITLEMENTS="$ROOT/apps/macos/SayItFlow/SayItFlow.entitlements"
  if [[ "$AUTO_IDENTITY" == "Developer ID Application:"* ]]; then
    echo "==> Code sign with $AUTO_IDENTITY"
    sign_nested_frameworks "$APP" --options runtime --timestamp --sign "$AUTO_IDENTITY"
    codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$AUTO_IDENTITY" "$APP"
  elif [[ -n "$AUTO_IDENTITY" ]]; then
    echo "==> Code sign with $AUTO_IDENTITY"
    sign_nested_frameworks "$APP" --sign "$AUTO_IDENTITY"
    codesign --force --entitlements "$ENTITLEMENTS" --sign "$AUTO_IDENTITY" "$APP"
  else
    echo "==> Ad-hoc sign app"
    sign_nested_frameworks "$APP" --sign -
    codesign --force --entitlements "$ENTITLEMENTS" --sign - "$APP"
  fi
  codesign --verify --deep --strict "$APP"
fi

echo "==> Create DMG"
trap 'rm -rf "$STAGING"' EXIT
rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/SayItFlow.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "SayItFlow" -srcfolder "$STAGING" -ov -format UDZO "$DMG"

echo ""
echo "Done: $DMG"
echo "Install: open DMG → drag to Applications → launch SayItFlow"
