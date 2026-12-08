#!/bin/bash
# Install or update PMX Viewer from the latest GitHub release:
#   curl -fsSL https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.sh | bash
# Downloads the notarized DMG, checks its SHA-256, copies the app to /Applications
# and registers the Quick Look extensions. Nothing else on your Mac is changed.
set -euo pipefail

REPO="AniPlotStudio/PMX-Viewer"
APP="PMX Viewer.app"
DEST="${PMX_VIEWER_DEST:-/Applications}"

say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[31mError:\033[0m %s\n' "$*" >&2; exit 1; }

[[ "$(uname)" == "Darwin" ]] || fail "PMX Viewer runs on macOS only."
major=$(sw_vers -productVersion | cut -d. -f1)
(( major >= 13 )) || fail "PMX Viewer needs macOS 13 or later."
[[ -w "$DEST" ]] || fail "$DEST is not writable. Run the command again with sudo, or set PMX_VIEWER_DEST=~/Applications."
if pgrep -xq "PMX Viewer"; then fail "Please quit PMX Viewer first, then run this again."; fi

TMP=$(mktemp -d)
MNT="$TMP/mnt"
cleanup() { hdiutil detach -quiet "$MNT" 2>/dev/null || true; rm -rf "$TMP"; }
trap cleanup EXIT

# GITHUB_TOKEN is optional; it only raises the API rate limit.
api=(-fsSL --retry 3 --retry-all-errors -H "Accept: application/vnd.github+json")
[[ -n "${GITHUB_TOKEN:-}" ]] && api+=(-H "Authorization: Bearer $GITHUB_TOKEN")

say "Looking up the latest release"
curl "${api[@]}" "https://api.github.com/repos/$REPO/releases/latest" -o "$TMP/release.json" \
  || fail "Could not reach GitHub. Check your connection and try again."
tag=$(plutil -extract tag_name raw -o - "$TMP/release.json")
count=$(plutil -extract assets raw -o - "$TMP/release.json")
dmg_url=""; sum_url=""; dmg_name=""
for ((i = 0; i < count; i++)); do
  name=$(plutil -extract "assets.$i.name" raw -o - "$TMP/release.json")
  url=$(plutil -extract "assets.$i.url" raw -o - "$TMP/release.json")
  case "$name" in
    *.dmg)        dmg_url=$url; dmg_name=$name ;;
    *.dmg.sha256) sum_url=$url ;;
  esac
done
[[ -n "$dmg_url" ]] || fail "No DMG found in release $tag."

say "Downloading $dmg_name ($tag)"
dl=(-fL --retry 3 --retry-all-errors --progress-bar -H "Accept: application/octet-stream")
[[ -n "${GITHUB_TOKEN:-}" ]] && dl+=(-H "Authorization: Bearer $GITHUB_TOKEN")
curl "${dl[@]}" "$dmg_url" -o "$TMP/$dmg_name"

if [[ -n "$sum_url" ]]; then
  curl "${dl[@]}" -s "$sum_url" -o "$TMP/sum"
  want=$(awk '{print $1}' "$TMP/sum")
  got=$(shasum -a 256 "$TMP/$dmg_name" | awk '{print $1}')
  [[ "$want" == "$got" ]] || fail "Checksum mismatch. The download may be corrupted; please try again."
  say "Checksum OK"
fi

say "Installing to $DEST"
mkdir -p "$MNT"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$MNT" "$TMP/$dmg_name"
[[ -d "$MNT/$APP" ]] || fail "The DMG does not contain $APP."
rm -rf "$DEST/$APP"
ditto "$MNT/$APP" "$DEST/$APP"

# Register the app and its Quick Look extensions without opening a window.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREGISTER" -f "$DEST/$APP" >/dev/null 2>&1 || true
for ext in "$DEST/$APP"/Contents/PlugIns/*.appex; do
  pluginkit -a "$ext" 2>/dev/null || true
  bid=$(defaults read "$ext/Contents/Info" CFBundleIdentifier 2>/dev/null) && pluginkit -e use -i "$bid" 2>/dev/null || true
done
launchctl kickstart -k "gui/$(id -u)/com.apple.quicklook.ThumbnailsAgent" 2>/dev/null || true
qlmanage -r >/dev/null 2>&1 || true
qlmanage -r cache >/dev/null 2>&1 || true

say "PMX Viewer $tag is installed. Select a .pmx file in Finder and press Space."
