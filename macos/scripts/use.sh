#!/bin/zsh
# Switches which edition provides Finder Space-bar preview and thumbnails: use.sh dev | release
# When both editions' extensions are registered, the system picks one unpredictably, so switching unregisters the other edition's extensions
set -euo pipefail
REL="/Applications/PMX Viewer.app"
DEV="/Applications/PMX Viewer Dev.app"
case "${1:-}" in
  dev)     on="$DEV"; off="$REL" ;;
  release) on="$REL"; off="$DEV" ;;
  *) echo "Usage: use.sh dev | release"; exit 1 ;;
esac
[[ -d "$on" ]] || { echo "Not found: $on"; exit 1; }
for ext in PMXPreviewExtension PMXThumbnailExtension; do
  [[ -d "$off" ]] && pluginkit -r "$off/Contents/PlugIns/$ext.appex" 2>/dev/null || true
  pluginkit -a "$on/Contents/PlugIns/$ext.appex"
  pluginkit -e use -i "$(defaults read "$on/Contents/PlugIns/$ext.appex/Contents/Info" CFBundleIdentifier)" 2>/dev/null || true
done
# Make the system re-pick extensions: restart the thumbnail service (launchd relaunches it) and clear caches
launchctl kickstart -k "gui/$(id -u)/com.apple.quicklook.ThumbnailsAgent" 2>/dev/null || true
qlmanage -r >/dev/null 2>&1 || true
qlmanage -r cache >/dev/null 2>&1 || true
echo "Space-bar preview and thumbnails now use: $1"
