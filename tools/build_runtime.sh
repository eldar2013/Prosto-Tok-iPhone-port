#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
OUT_DIR="${1:-$ROOT/build/runtime}"
mkdir -p "$OUT_DIR"
xcrun --sdk iphoneos clang \
  -dynamiclib -arch arm64 -isysroot "$SDK_PATH" \
  -miphoneos-version-min=15.0 -fobjc-arc \
  -Wno-deprecated-declarations \
  -framework Foundation -framework UIKit -framework CoreGraphics \
  -framework QuartzCore -framework UniformTypeIdentifiers \
  -Wl,-install_name,@executable_path/Frameworks/ProstoTok.dylib \
  "$ROOT/runtime/ProstoTokRuntime.m" -o "$OUT_DIR/ProstoTok.dylib"
file "$OUT_DIR/ProstoTok.dylib"
xcrun --sdk iphoneos otool -l "$OUT_DIR/ProstoTok.dylib" >/dev/null
echo "Built unsigned arm64 runtime dylib: $OUT_DIR/ProstoTok.dylib"
