#!/bin/zsh
# Builds the public release package: Developer ID signing → DMG → (optional) Apple notarization and stapling
# Usage: scripts/release.sh            sign and package only
#       NOTARIZE=1 ASC_KEY_PATH=... ASC_KEY_ID=... ASC_ISSUER_ID=... scripts/release.sh   including notarization
set -euo pipefail
cd "$(dirname "$0")/.."
DD="${TMPDIR:-/tmp}/pmxviewer-release"
OUT="${OUT:-$PWD/dist}"
LSR=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
xcodegen generate -q
rm -rf "$DD" && mkdir -p "$OUT"
xcodebuild -project PMXQuickLook.xcodeproj -scheme "PMX Viewer" -configuration Release -derivedDataPath "$DD" \
  CODE_SIGN_IDENTITY="Developer ID Application" OTHER_CODE_SIGN_FLAGS="--timestamp" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build -quiet
APP="$DD/Build/Products/Release/PMX Viewer.app"
"$LSR" -u "$APP" || true
codesign --verify --deep --strict "$APP"
VER=$(defaults read "$APP/Contents/Info.plist" CFBundleShortVersionString)
notarize() {
  local out
  out=$(xcrun notarytool submit "$1" --key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait 2>&1)
  print -r -- "$out"
  [[ "$out" == *"status: Accepted"* ]] || { print "Notarization failed; see why with: notarytool log <id>"; return 1; }
}
if [[ "${NOTARIZE:-0}" == 1 ]]; then
  # Notarize the app itself and staple the ticket first, so it passes checks offline after being copied out of the DMG
  ZIP="$DD/app.zip"
  ditto -c -k --keepParent "$APP" "$ZIP"
  notarize "$ZIP"
  xcrun stapler staple "$APP"
fi
STAGE="$DD/dmg" && rm -rf "$STAGE" && mkdir -p "$STAGE"
ditto "$APP" "$STAGE/PMX Viewer.app"
ln -s /Applications "$STAGE/Applications"
DMG="$OUT/PMX-Viewer-$VER.dmg"
rm -f "$DMG"
hdiutil create -quiet -volname "PMX Viewer" -srcfolder "$STAGE" -format UDZO "$DMG"
codesign --sign "Developer ID Application" --timestamp "$DMG"
if [[ "${NOTARIZE:-0}" == 1 ]]; then
  notarize "$DMG"
  xcrun stapler staple "$DMG"
  spctl -a -t open --context context:primary-signature -v "$DMG"
  syspolicy_check distribution "$APP"
fi
shasum -a 256 "$DMG"
