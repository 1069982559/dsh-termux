#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_VERSION="${UPSTREAM_VERSION:-0.4.0-rc.1}"
TERMUX_REVISION="${TERMUX_REVISION:-2}"
NODE_TARGET_VERSION="${NODE_TARGET_VERSION:-24.24.0}"
ANDROID_API="${ANDROID_API:-24}"
ANDROID_ABI="${ANDROID_ABI:-arm64-v8a}"
BUILD_ROOT="${BUILD_ROOT:-$ROOT/build}"
PACKAGE_DIR="$BUILD_ROOT/package"
OUTPUT_DIR="$ROOT/dist"
TERMUX_VERSION="${UPSTREAM_VERSION}-termux.${TERMUX_REVISION}"
CMAKE_BIN="${CMAKE_BIN:-$(command -v cmake || true)}"

: "${ANDROID_NDK_HOME:?ANDROID_NDK_HOME must point to Android NDK r31 or newer}"
case "$(uname -s)/$(uname -m)" in
  Linux/x86_64|Linux/amd64) NDK_HOST_TAG="linux-x86_64" ;;
  Linux/aarch64|Linux/arm64) NDK_HOST_TAG="linux-arm64" ;;
  *) echo "Unsupported build host: $(uname -s)/$(uname -m)" >&2; exit 1 ;;
esac
TOOLCHAIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/$NDK_HOST_TAG/bin"
if [[ ! -x "$TOOLCHAIN/aarch64-linux-android${ANDROID_API}-clang" ]]; then
  echo "Android NDK toolchain not found under $ANDROID_NDK_HOME for $NDK_HOST_TAG" >&2
  exit 1
fi
if [[ -z "$CMAKE_BIN" || ! -x "$CMAKE_BIN" ]]; then
  echo "cmake is required (set CMAKE_BIN if it is not on PATH)" >&2
  exit 1
fi

case "$(uname -m)" in
  x86_64|amd64) HOST_ARCH="x64" ;;
  aarch64|arm64) HOST_ARCH="arm64" ;;
  *) HOST_ARCH="$(uname -m)" ;;
esac
CC_BIN="$TOOLCHAIN/aarch64-linux-android${ANDROID_API}-clang"
CXX_BIN="$TOOLCHAIN/aarch64-linux-android${ANDROID_API}-clang++"

rm -rf "$BUILD_ROOT" "$OUTPUT_DIR"
mkdir -p "$BUILD_ROOT" "$PACKAGE_DIR" "$OUTPUT_DIR"

cat > "$BUILD_ROOT/package.json" <<JSON
{
  "name": "dsh-termux-build",
  "private": true,
  "dependencies": {
    "@deepseek-ai/dsh": "$UPSTREAM_VERSION",
    "@deepseek-ai/dsh-session-query": "$UPSTREAM_VERSION",
    "@deepseek-ai/dsh-bash-local": "$UPSTREAM_VERSION",
    "@deepseek-ai/dsh-llm-deepseek": "$UPSTREAM_VERSION"
  }
}
JSON

echo "[1/10] Installing upstream dependency tree for Android arm64"
npm install --prefix "$BUILD_ROOT" --ignore-scripts --include=optional \
  --os=android --cpu=arm64 --no-audit --no-fund

SHARP_VERSION="$(node -p "require('$BUILD_ROOT/node_modules/sharp/package.json').version")"
echo "[2/10] Installing sharp WASM runtime and keeping JS dependency tree"
npm install --prefix "$BUILD_ROOT" --ignore-scripts --no-save --force \
  --os=android --cpu=arm64 --no-audit --no-fund \
  "sharp@$SHARP_VERSION" "@img/sharp-wasm32@$SHARP_VERSION"

node - <<NODE
const root = "$BUILD_ROOT";
const sharp = require(root + "/node_modules/sharp/package.json");
const wasm = require(root + "/node_modules/@img/sharp-wasm32/package.json");
if (sharp.version !== "$SHARP_VERSION" || wasm.version !== "$SHARP_VERSION") {
  throw new Error("sharp / sharp-wasm32 version mismatch");
}
console.log("sharp", sharp.version, "+ @img/sharp-wasm32", wasm.version);
NODE

cp -a "$BUILD_ROOT/node_modules/@deepseek-ai/dsh/." "$PACKAGE_DIR/"
mkdir -p "$PACKAGE_DIR/node_modules"
cp -a "$BUILD_ROOT/node_modules/." "$PACKAGE_DIR/node_modules/"
rm -rf "$PACKAGE_DIR/node_modules/@deepseek-ai/dsh"

echo "[3/10] Applying DSH, session persistence and shell patches"
node "$ROOT/scripts/patch-dsh.mjs" "$PACKAGE_DIR"

echo "[4/10] Fetching Node headers and node-addon-api"
NODE_HEADERS="$BUILD_ROOT/node-headers"
rm -rf "$NODE_HEADERS" "$BUILD_ROOT/headers-download" "$BUILD_ROOT/naa-download" "$BUILD_ROOT/node-addon-api"
mkdir -p "$BUILD_ROOT/headers-download" "$BUILD_ROOT/naa-download"
curl -fsSL "https://nodejs.org/download/release/v${NODE_TARGET_VERSION}/node-v${NODE_TARGET_VERSION}-headers.tar.gz" \
  | tar -xz -C "$BUILD_ROOT/headers-download"
mv "$BUILD_ROOT/headers-download/node-v${NODE_TARGET_VERSION}" "$NODE_HEADERS"

curl -fsSL "https://registry.npmjs.org/node-addon-api/-/node-addon-api-8.9.0.tgz" \
  | tar -xz -C "$BUILD_ROOT/naa-download"
mv "$BUILD_ROOT/naa-download/package" "$BUILD_ROOT/node-addon-api"
rm -rf "$BUILD_ROOT/headers-download" "$BUILD_ROOT/naa-download"

echo "[5/10] Building koffi for Android arm64"
KOFFI="$PACKAGE_DIR/node_modules/koffi"
REAL_CMAKE="$CMAKE_BIN"
mkdir -p "$BUILD_ROOT/cmake-wrapper"
cat > "$BUILD_ROOT/cmake-wrapper/cmake" <<WRAPPER
#!/usr/bin/env bash
set -e
if [[ "\${1:-}" == "--version" || "\${1:-}" == "--build" ]]; then
  exec "$REAL_CMAKE" "\$@"
fi
exec "$REAL_CMAKE" "\$@" \\
  -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake" \\
  -DANDROID_ABI="$ANDROID_ABI" \\
  -DANDROID_PLATFORM="android-$ANDROID_API" \\
  -DANDROID_STL=c++_shared
WRAPPER
chmod +x "$BUILD_ROOT/cmake-wrapper/cmake"
PATH="$BUILD_ROOT/cmake-wrapper:$PATH" node "$KOFFI/cnoke.cjs" \
  -P "$KOFFI" -D "$KOFFI/src/koffi" -t android_arm64 \
  --runtime "$NODE_TARGET_VERSION" --release

test -f "$KOFFI/build/koffi/android_arm64/koffi.node"

echo "[6/10] Building node-pty for Android arm64"
NODE_PTY="$PACKAGE_DIR/node_modules/node-pty"
npm install --prefix "$BUILD_ROOT/tools" --ignore-scripts --no-audit --no-fund "node-gyp@12.4.0"

cp "$NODE_PTY/binding.gyp" "$NODE_PTY/binding.gyp.upstream"
trap 'mv "$NODE_PTY/binding.gyp.upstream" "$NODE_PTY/binding.gyp" 2>/dev/null || true' EXIT
node "$ROOT/scripts/patch-node-pty-gyp.mjs" "$NODE_PTY/binding.gyp"

export CC="$CC_BIN"
export CXX="$CXX_BIN"
export AR="$TOOLCHAIN/llvm-ar"
export LD="$TOOLCHAIN/ld.lld"
export RANLIB="$TOOLCHAIN/llvm-ranlib"
export STRIP="$TOOLCHAIN/llvm-strip"
export npm_config_arch=arm64
export npm_config_target_arch=arm64
export npm_config_nodedir="$NODE_HEADERS"
export GYP_DEFINES="OS=android target_arch=arm64 host_os=linux host_arch=$HOST_ARCH android_ndk_path=$ANDROID_NDK_HOME"
(cd "$NODE_PTY" && node "$BUILD_ROOT/tools/node_modules/node-gyp/bin/node-gyp.js" rebuild \
  --arch=arm64 --nodedir="$NODE_HEADERS")
mkdir -p "$NODE_PTY/prebuilds/android-arm64"
cp "$NODE_PTY/build/Release/pty.node" "$NODE_PTY/prebuilds/android-arm64/pty.node"
rm -rf "$NODE_PTY/build"
mv "$NODE_PTY/binding.gyp.upstream" "$NODE_PTY/binding.gyp"
trap - EXIT

echo "[7/10] Building require-builtin and node-addon-system Android addons"
bash "$ROOT/scripts/build-native-addons.sh" \
  "$PACKAGE_DIR" "$BUILD_ROOT" "$ANDROID_NDK_HOME" "$ANDROID_API" "$NODE_HEADERS" "$ROOT"

echo "[8/10] Pruning non-Android optional binaries"
bash "$ROOT/scripts/prune-package.sh" "$PACKAGE_DIR"

echo "[9/10] Bundling abwrap workspace sandbox"
mkdir -p "$PACKAGE_DIR/bin" "$PACKAGE_DIR/third_party/abwrap"
install -m 0755 "$ROOT/native/abwrap/abwrap" "$PACKAGE_DIR/bin/abwrap"
install -m 0644 "$ROOT/native/abwrap/LICENSE" "$PACKAGE_DIR/third_party/abwrap/LICENSE"
install -m 0644 "$ROOT/native/abwrap/NOTICE.md" "$PACKAGE_DIR/third_party/abwrap/NOTICE.md"
install -m 0644 "$ROOT/native/abwrap/0001-preserve-inherited-cwd.patch" "$PACKAGE_DIR/third_party/abwrap/0001-preserve-inherited-cwd.patch"

echo "[10/10] Preparing and packing dsh-termux"
node "$ROOT/scripts/prepare-package.mjs" "$PACKAGE_DIR" "$TERMUX_VERSION"
node "$ROOT/scripts/verify-package.mjs" "$PACKAGE_DIR" "$TERMUX_VERSION"

file "$NODE_PTY/prebuilds/android-arm64/pty.node" | grep -F "ARM aarch64"
file "$KOFFI/build/koffi/android_arm64/koffi.node" | grep -F "ARM aarch64"
file "$PACKAGE_DIR/node_modules/node-addon-require-builtin/build/napi/napi-v9-android-arm64/require_builtin.node" | grep -F "ARM aarch64"
file "$PACKAGE_DIR/node_modules/@deepseek-ai/node-addon-system-android-arm64/bin/system.node" | grep -F "ARM aarch64"
file "$PACKAGE_DIR/bin/abwrap" | grep -F "ARM aarch64"

(cd "$BUILD_ROOT" && tar -czf "$OUTPUT_DIR/dsh-termux-${TERMUX_VERSION}.tgz" package)
tar -tzf "$OUTPUT_DIR/dsh-termux-${TERMUX_VERSION}.tgz" \
  | grep -Fx "package/node_modules/node-pty/prebuilds/android-arm64/pty.node"
tar -tzf "$OUTPUT_DIR/dsh-termux-${TERMUX_VERSION}.tgz" \
  | grep -Fx "package/node_modules/@deepseek-ai/dsh-session-query/package.json"
tar -tzf "$OUTPUT_DIR/dsh-termux-${TERMUX_VERSION}.tgz" \
  | grep -Fx "package/bin/abwrap"
tar -tzf "$OUTPUT_DIR/dsh-termux-${TERMUX_VERSION}.tgz" \
  | grep -Fx "package/third_party/abwrap/LICENSE"
(cd "$OUTPUT_DIR" && sha256sum "dsh-termux-${TERMUX_VERSION}.tgz" > "dsh-termux-${TERMUX_VERSION}.tgz.sha256")
cp "$OUTPUT_DIR/dsh-termux-${TERMUX_VERSION}.tgz" "$OUTPUT_DIR/dsh-termux.tgz"
printf '%s\n' "$UPSTREAM_VERSION" > "$OUTPUT_DIR/upstream-version.txt"
printf '%s\n' "$TERMUX_VERSION" > "$OUTPUT_DIR/termux-version.txt"

echo "Built $OUTPUT_DIR/dsh-termux-${TERMUX_VERSION}.tgz"
