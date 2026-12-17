#!/usr/bin/env bash
set -euo pipefail

PACKAGE_DIR="$1"
MODULES="$PACKAGE_DIR/node_modules"

# Sharp is loaded from WASM on Android. Keep only the WASM fallback package.
find "$MODULES/@img" -mindepth 1 -maxdepth 1 -type d \
  ! -name 'sharp-wasm32' ! -name 'colour' -exec rm -rf {} + 2>/dev/null || true

# Native packages are provided locally for Android; remove other-platform prebuilds.
find "$MODULES" -mindepth 1 -maxdepth 1 -type d \
  \( -name 'node-addon-require-builtin-*' ! -name 'node-addon-require-builtin-android-arm64' -o -name '@koromix' \) \
  -exec rm -rf {} + 2>/dev/null || true
find "$MODULES/@deepseek-ai" -mindepth 1 -maxdepth 1 -type d \
  -name 'node-addon-system-*' ! -name 'node-addon-system-android-arm64' \
  -exec rm -rf {} + 2>/dev/null || true

# Keep only the Android node-pty prebuild.
if [[ -d "$MODULES/node-pty/prebuilds" ]]; then
  find "$MODULES/node-pty/prebuilds" -mindepth 1 -maxdepth 1 -type d \
    ! -name 'android-arm64' -exec rm -rf {} +
fi

# Koffi loads only the compiled android_arm64/koffi.node at runtime. Drop the
# CMake tree, object files, generated unity/assembly sources and the duplicate
# Release/Output binary, but keep the node itself (and koffi's JS/source files
# that verify-package checks for the Android patches).
if [[ -d "$MODULES/koffi/build/koffi/android_arm64" ]]; then
  find "$MODULES/koffi/build/koffi/android_arm64" -mindepth 1 -maxdepth 1 \
    ! -name 'koffi.node' -exec rm -rf {} +
fi

# Intermediate native build trees are not runtime payloads.
rm -rf "$MODULES/node-pty/build"
rm -rf "$MODULES/node-addon-require-builtin/build/Release"
rm -rf "$MODULES/@deepseek-ai/node-addon-system-darwin-arm64" \
       "$MODULES/@deepseek-ai/node-addon-system-darwin-x64" \
       "$MODULES/@deepseek-ai/node-addon-system-linux-arm64" \
       "$MODULES/@deepseek-ai/node-addon-system-linux-x64"

# Source maps, TypeScript declarations/sources and package docs are never
# required at runtime; removing them cuts the compressed payload substantially.
find "$MODULES" -type f \( -name '*.map' -o -name '*.d.ts' -o -name '*.d.mts' -o -name '*.d.cts' -o -name '*.ts' -o -name '*.tsx' -o -name '*.mts' -o -name '*.cts' \) -delete
rm -rf "$PACKAGE_DIR/docs"
