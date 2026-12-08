#!/bin/zsh
# Run the unit tests, then unregister the Debug build from Launch Services.
# Otherwise its Quick Look extensions stay registered next to the installed app
# and macOS may pick the Debug copy for previews and thumbnails.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
DD=$(mktemp -d)
trap 'rm -rf "$DD"' EXIT
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
unregister() {
  for app in "$DD"/Build/Products/*/*.app(N); do
    for ext in "$app"/Contents/PlugIns/*.appex(N); do pluginkit -r "$ext" 2>/dev/null || true; done
    "$LSREGISTER" -u "$app" 2>/dev/null || true
  done
}
xcodebuild test -project PMXQuickLook.xcodeproj -scheme "PMX Viewer" -destination 'platform=macOS' \
  -derivedDataPath "$DD" -quiet || { unregister; exit 1; }
unregister
echo "All tests passed."
