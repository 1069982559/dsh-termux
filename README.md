# dsh-termux

Termux/Android arm64 packaging for [DSH (DeepSeek Harness)](https://github.com/deepseek-ai/deepseek-harness).

This repository builds a self-contained offline npm tarball from the published
`@deepseek-ai/dsh` package, with Android native modules compiled against
Termux's Node.js. It is experimental and currently targets **DSH 0.4.0-rc.1**.

## Status

- Target: `@deepseek-ai/dsh@0.4.0-rc.1`
- Termux package: `dsh-termux@0.4.0-rc.1-termux.1`
- Node.js: `24.24.0` (`nodejs-lts` in Termux; upstream requires `^24.22.3`)
- Android: arm64, API 24+, NDK r31 (arm64 host supported)
- Tested on Termux/Android 15: `dsh --version`, `dsh web` HTTP 200 and client
  bundles, all bundled native modules, and Android JSONL session publication
  (see [tests/RESULTS.md](tests/RESULTS.md))
- Release: [v0.4.0-rc.1-termux.1](https://github.com/1069982559/dsh-termux/releases/tag/v0.4.0-rc.1-termux.1)
  (`SHA-256 4c6e560c8a2a862aba2bbc716e9c059310e8a2458b8d7d8708fcc671cecae7e3`)

This is **not** an official DeepSeek build. Upstream DSH 0.4 is still a release
candidate.

## Build on Linux (g98)

Requirements: Node.js 24, npm, `cmake`, `make`, `python3`, Android NDK r31.

```bash
export ANDROID_NDK_HOME=/opt/android-ndk-r31
UPSTREAM_VERSION=0.4.0-rc.1 TERMUX_REVISION=1 \
  bash scripts/build-termux.sh
```

Result:

```text
dist/dsh-termux-0.4.0-rc.1-termux.1.tgz
dist/dsh-termux.tgz
dist/*.sha256
```

If `cmake` is not on `PATH`, set `CMAKE_BIN=/path/to/cmake`.

## Install in Termux

```bash
pkg install nodejs-lts
npm i -g ./dsh-termux-0.4.0-rc.1-termux.1.tgz
dsh --version
dsh web
```

The package ships a `bin/dsh` wrapper using `/system/bin/sh`, because stock
Android does not provide `/usr/bin/env` for the upstream shebang.

The tarball bundles the full dependency tree and the Android native modules, so
installation does not fetch packages from the network.

## Native modules

| Module | Android strategy |
| --- | --- |
| `node-addon-require-builtin` | Built from source with the N-API backend |
| `@deepseek-ai/node-addon-system` | Android `flock` binding built from source |
| `node-pty` | Cross-compiled with NDK; installed as `prebuilds/android-arm64/pty.node` |
| `koffi` | Cross-compiled with NDK for `android_arm64` |
| `sharp` | `@img/sharp-wasm32` fallback |

See [PATCHES.md](PATCHES.md) for the source patches and their rationale.

## Credits

The packaging approach and several Android patches are based on
[sunflower2333/dsh-android](https://github.com/sunflower2333/dsh-android) and
the Termux findings in
[dsh-android#2](https://github.com/sunflower2333/dsh-android/issues/2).
