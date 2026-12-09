#!/bin/zsh
# Builds the dev edition "PMX Viewer Dev" and installs it to /Applications, alongside the downloaded release "PMX Viewer".
# Only one edition's Space-bar preview extension is active at a time: after install the dev edition is active; switch back with scripts/use.sh release.
set -euo pipefail
cd "$(dirname "$0")/.."
DD="${TMPDIR:-/tmp}/pmxviewer-dev-build"
APP_NAME="PMX Viewer Dev"
LSR=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
xcodegen generate -q
xcodebuild -project PMXQuickLook.xcodeproj -scheme "PMX Viewer" -configuration Release -derivedDataPath "$DD" \
  APP_NAME="$APP_NAME" BUNDLE_ID_SUFFIX=.dev build -quiet
BUILT="$DD/Build/Products/Release/$APP_NAME.app"
"$LSR" -u "$BUILT" || true          # unregister the build-directory copy so only the one in /Applications stays registered
rm -rf "/Applications/$APP_NAME.app"
ditto "$BUILT" "/Applications/$APP_NAME.app"
"$LSR" -f "/Applications/$APP_NAME.app"
pluginkit -a "/Applications/$APP_NAME.app/Contents/PlugIns/PMXPreviewExtension.appex" \
             "/Applications/$APP_NAME.app/Contents/PlugIns/PMXThumbnailExtension.appex"
"$(dirname "$0")/use.sh" dev
echo "Installed $APP_NAME $(defaults read "/Applications/$APP_NAME.app/Contents/Info.plist" CFBundleShortVersionString)"
