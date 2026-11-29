#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
out="${1:-$PWD/dist}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
stage="$(mktemp -d "${TMPDIR:-/tmp}/mistpaw-build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/盖.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources/assets"
for arch in arm64 x86_64; do
    xcrun clang -arch "$arch" -isysroot "$sdk" -mmacosx-version-min=11.0 -O2 -fobjc-arc -fblocks \
      src/*.m -framework Cocoa -framework QuartzCore -framework CoreGraphics -o "$stage/$arch"
done
xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$contents/MacOS/Mistpaw"
chmod 755 "$contents/MacOS/Mistpaw"
cp Info.plist "$contents"
cp ../assets/*.png ../assets/*.wav "$contents/Resources/assets/"
cp resources/* manual/使用手册.html ../licenses/tween.js-LICENSE.txt "$contents/Resources/"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --all-architectures --strict --verbose=2 "$app"
/usr/bin/lipo "$contents/MacOS/Mistpaw" -verify_arch arm64 x86_64
if [[ -e "$out/盖.app" ]]; then
    echo "目标中已有盖.app，请指定新的输出目录。" >&2
    exit 1
fi
ditto "$app" "$out/盖.app"
cp manual/使用手册.html "$out/"
printf '%s\n' "$out/盖.app"
