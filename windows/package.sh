#!/bin/zsh
# Builds the Windows release zips on a Mac (cross-compiled with cargo-xwin): dist/PMX-Viewer-<ver>-windows-<arch>.zip + .sha256
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$HOME/.rustup/toolchains/stable-aarch64-apple-darwin/bin:$HOME/.cargo/bin:/opt/homebrew/opt/llvm/bin:$PATH"
VER=$(grep -m1 '^version' Cargo.toml | cut -d'"' -f2)
OUT="${OUT:-$PWD/../dist}"; mkdir -p "$OUT"
for pair in arm64:aarch64-pc-windows-msvc x64:x86_64-pc-windows-msvc; do
  arch=${pair%%:*}; target=${pair#*:}
  cargo xwin build --release --target "$target" -p pmx_shell -q
  stage=$(mktemp -d); mkdir "$stage/PMX Viewer"
  cargo xwin build --release --target "$target" -p viewer -q
  cp "target/$target/release/pmx_shell.dll" "target/$target/release/PMXViewer.exe" "$stage/PMX Viewer/"
  cp ../LICENSE.md "$stage/PMX Viewer/"
  zip="$OUT/PMX-Viewer-$VER-windows-$arch.zip"; rm -f "$zip"
  (cd "$stage" && zip -qrX "$zip" "PMX Viewer")
  (cd "$OUT" && shasum -a 256 "$(basename "$zip")" > "$(basename "$zip").sha256")
  rm -rf "$stage"
  echo "$zip"
done
