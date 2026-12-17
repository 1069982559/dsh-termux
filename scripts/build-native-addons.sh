#!/usr/bin/env bash
set -euo pipefail

PACKAGE_DIR="$1"
BUILD_ROOT="$2"
ANDROID_NDK_HOME="$3"
ANDROID_API="$4"
NODE_HEADERS="$5"
ROOT="$6"

case "$(uname -s)/$(uname -m)" in
  Linux/x86_64|Linux/amd64) NDK_HOST_TAG="linux-x86_64" ;;
  Linux/aarch64|Linux/arm64) NDK_HOST_TAG="linux-arm64" ;;
  *) echo "Unsupported build host: $(uname -s)/$(uname -m)" >&2; exit 1 ;;
esac
TOOLCHAIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/$NDK_HOST_TAG/bin"
CC_BIN="$TOOLCHAIN/aarch64-linux-android${ANDROID_API}-clang"
CXX_BIN="$TOOLCHAIN/aarch64-linux-android${ANDROID_API}-clang++"
NODE_INCLUDE="$NODE_HEADERS/include/node"
NAA_INCLUDE="$BUILD_ROOT/node-addon-api"
NARB_SRC="$ROOT/native/require-builtin"

if [[ ! -f "$NODE_INCLUDE/node_api.h" ]]; then
  echo "missing Node headers under $NODE_INCLUDE" >&2
  exit 1
fi
if [[ ! -f "$NAA_INCLUDE/napi.h" ]]; then
  echo "missing node-addon-api headers under $NAA_INCLUDE" >&2
  exit 1
fi

echo "  require-builtin: compiling N-API backend"
OUT_DIR="$PACKAGE_DIR/node_modules/node-addon-require-builtin/build/napi/napi-v9-android-arm64"
OUT="$OUT_DIR/require_builtin.node"
mkdir -p "$OUT_DIR"

SOURCES=(
  "$NARB_SRC/src/node_api_addon.cc"
  "$NARB_SRC/src/debug_trace.cc"
  "$NARB_SRC/src/native_types.cc"
  "$NARB_SRC/src/runtime_symbol.cc"
  "$NARB_SRC/src/runtime_context/embedder_data.cc"
  "$NARB_SRC/src/runtime_context/runtime_profile.cc"
  "$NARB_SRC/src/runtime_context/runtime_profile_napi.cc"
  "$NARB_SRC/src/runtime_context/helper.cc"
  "$NARB_SRC/src/runtime_context/platform.cc"
  "$NARB_SRC/src/runtime_context/darwin_arm64.cc"
  "$NARB_SRC/src/runtime_context/darwin_x64.cc"
  "$NARB_SRC/src/runtime_context/linux_arm64.cc"
  "$NARB_SRC/src/runtime_context/linux_x64.cc"
  "$NARB_SRC/src/runtime_context/win32_arm64.cc"
  "$NARB_SRC/src/runtime_context/win32_x64.cc"
  "$NARB_SRC/src/runtime_context/win32_ia32.cc"
  "$NARB_SRC/src/runtime_probe/helper.cc"
  "$NARB_SRC/src/runtime_probe/platform.cc"
  "$NARB_SRC/src/runtime_probe/getter_decoder.cc"
  "$NARB_SRC/src/runtime_probe/posix.cc"
  "$NARB_SRC/src/runtime_probe/win32_common.cc"
  "$NARB_SRC/src/runtime_probe/darwin_arm64.cc"
  "$NARB_SRC/src/runtime_probe/darwin_x64.cc"
  "$NARB_SRC/src/runtime_probe/linux_arm64.cc"
  "$NARB_SRC/src/runtime_probe/linux_x64.cc"
  "$NARB_SRC/src/runtime_probe/win32_arm64.cc"
  "$NARB_SRC/src/runtime_probe/win32_x64.cc"
  "$NARB_SRC/src/runtime_probe/win32_ia32.cc"
  "$NARB_SRC/src/require_builtin_probe.cc"
  "$NARB_SRC/src/runtime_compat_napi.cc"
)

"$CXX_BIN" \
  -shared -fPIC -pthread \
  -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter -Wno-cast-function-type-mismatch \
  -fno-exceptions -fvisibility=hidden \
  -DNAPI_VERSION=9 -DNARB_BACKEND=1 -DNARB_PRODUCT=1 \
  -DNAPI_DISABLE_CPP_EXCEPTIONS -DNODE_ADDON_API_DISABLE_CPP_EXCEPTIONS \
  -DNODE_GYP_MODULE_NAME=require_builtin \
  -I "$NODE_INCLUDE" -I "$NAA_INCLUDE" \
  -Wl,--unresolved-symbols=ignore-all \
  "${SOURCES[@]}" \
  -o "$OUT"

REQUIRE_VERSION="$(node -p "require('$PACKAGE_DIR/node_modules/node-addon-require-builtin/package.json').version")"
REQUIRE_PKG="$PACKAGE_DIR/node_modules/node-addon-require-builtin-android-arm64"
mkdir -p "$REQUIRE_PKG"
cp "$OUT" "$REQUIRE_PKG/require_builtin.node"
cat > "$REQUIRE_PKG/package.json" <<JSON
{
  "name": "node-addon-require-builtin-android-arm64",
  "version": "$REQUIRE_VERSION",
  "description": "Android arm64 N-API prebuilt for node-addon-require-builtin",
  "type": "commonjs",
  "main": "require_builtin.node",
  "files": ["require_builtin.node"],
  "license": "MIT"
}
JSON

echo "  node-addon-system: compiling Android flock binding"
SYSTEM_SRC="$PACKAGE_DIR/node_modules/@deepseek-ai/node-addon-system"
SYSTEM_VERSION="$(node -p "require('$SYSTEM_SRC/package.json').version")"
SYSTEM_PKG="$PACKAGE_DIR/node_modules/@deepseek-ai/node-addon-system-android-arm64"
mkdir -p "$SYSTEM_PKG/bin"
"$CC_BIN" -shared -fPIC -O2 -std=c11 -DNAPI_VERSION=8 \
  -I "$NODE_INCLUDE" \
  -Wl,--unresolved-symbols=ignore-all \
  -o "$SYSTEM_PKG/bin/system.node" "$SYSTEM_SRC/src/flock.c"

cat > "$SYSTEM_PKG/package.json" <<JSON
{
  "name": "@deepseek-ai/node-addon-system-android-arm64",
  "version": "$SYSTEM_VERSION",
  "description": "Android arm64 prebuilt system.node (POSIX flock) for @deepseek-ai/node-addon-system",
  "type": "commonjs",
  "main": "bin/system.node",
  "files": ["bin/system.node"],
  "license": "BSD-3-Clause"
}
JSON

node "$ROOT/scripts/patch-node-addon-system.mjs" "$SYSTEM_SRC/lib/flock.js"
echo "  native addons built"
