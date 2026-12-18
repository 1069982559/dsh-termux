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

# Package READMEs/changelogs and non-Android native binaries are not used on arm64.
find "$MODULES" -type f \( -iname 'readme' -o -iname 'readme*.md' -o -iname 'readme*.markdown' -o -iname 'readme*.txt' -o -iname 'readme*.i18n.yaml' -o -iname 'changelog' -o -iname 'changelog*.md' -o -iname 'changelog*.txt' -o -iname 'history.md' \) -delete
find "$MODULES" -type f \( -name '*.dll' -o -name '*.exe' -o -name '*.lib' -o -name '*.pdb' -o -name '*.dylib' \) -delete
rm -rf "$MODULES/node-pty/third_party/conpty" \
       "$MODULES/@deepseek-ai/libreoffice-kit/frame-forwarding/prebuilds/win32-arm64" \
       "$MODULES/@deepseek-ai/libreoffice-kit/frame-forwarding/prebuilds/win32-x64" \
       "$MODULES/@deepseek-ai/libreoffice-kit/frame-forwarding/prebuilds/darwin-arm64" \
       "$MODULES/@deepseek-ai/libreoffice-kit/frame-forwarding/prebuilds/darwin-x64"

# Experimental plugin bundles are opt-in and not part of the Geek profiles.
find "$MODULES/@deepseek-ai" -mindepth 1 -maxdepth 1 -type d -name 'dsh-experimental-*' -exec rm -rf {} +
