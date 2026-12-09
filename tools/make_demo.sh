#!/bin/zsh
# Generates the demo GIF docs/demo.gif used in the docs: tools/make_demo.sh <model.pmx>
# 1080p video for the website: DEMO_SIZE=960x540 DEMO_OUT=docs/demo.mp4 tools/make_demo.sh <model.pmx>
set -euo pipefail
cd "$(dirname "$0")/.."
MODEL="${1:?Usage: tools/make_demo.sh <model.pmx>}"
TMP=$(mktemp -d)
swiftc -O -o "$TMP/demo" macos/Shared/PMXLoader.swift macos/Shared/PMXSceneHelpers.swift macos/Shared/PMXSceneView.swift \
  macos/Shared/PMXViewerView.swift macos/Shared/PMXSettings.swift tools/demo/main.swift
mkdir "$TMP/frames"
# Bundle the string tables so hover captions render as text; English by default, switch with DEMO_LANG=zh-Hans etc.
cp -R macos/Shared/*.lproj "$TMP/"
"$TMP/demo" "$MODEL" "$TMP/frames" -AppleLanguages "(${DEMO_LANG:-en})"
if [[ "${DEMO_OUT:-}" == *.mp4 ]]; then
  ffmpeg -loglevel error -y -framerate 25 -i "$TMP/frames/f%04d.png" \
    -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart -an "$DEMO_OUT"
  ffmpeg -loglevel error -y -i "$TMP/frames/f0000.png" -fflags +bitexact -flags:v +bitexact -q:v 3 "${DEMO_OUT%.mp4}-poster.jpg"
  rm -rf "$TMP"; ls -lh "$DEMO_OUT"; exit 0
fi
# Prefer gifski (cross-frame palette, clean and small); fall back to ffmpeg if not installed
if command -v gifski >/dev/null; then
  gifski --quiet --fps 25 --width 360 --quality 88 --lossy-quality 80 --motion-quality 85 \
    -o docs/demo.gif "$TMP"/frames/f*.png
else
  ffmpeg -loglevel error -y -framerate 25 -i "$TMP/frames/f%04d.png" \
    -vf "scale=360:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle" \
    -loop 0 docs/demo.gif
fi
[[ -n "${KEEP_FRAMES:-}" ]] && cp -R "$TMP/frames" "$KEEP_FRAMES"
rm -rf "$TMP"
ls -lh docs/demo.gif
