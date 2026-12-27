# dsh-termux

Termux/Android arm64 packaging for [DSH (DeepSeek Harness)](https://github.com/deepseek-ai/deepseek-harness).

This repository builds a self-contained offline npm tarball from the published
`@deepseek-ai/dsh` package, with Android native modules compiled against
Termux's Node.js. It is experimental and currently targets **DSH 0.4.0-rc.1**.

## Status

- Target: `@deepseek-ai/dsh@0.4.0-rc.1`
- Termux package: `dsh-termux@0.4.0-rc.1-termux.2`
- Node.js: `24.24.0` (`nodejs-lts` in Termux; upstream requires `^24.22.3`)
- Android: arm64, API 24+, NDK r31 (arm64 host supported)
- Tested on Termux/Android 15: `dsh --version`, `dsh web` HTTP 200 and client
  bundles, all bundled native modules, Android JSONL session publication, and
  the workspace-write file-write sandbox (see [tests/RESULTS.md](tests/RESULTS.md))
- Release: [v0.4.0-rc.1-termux.2](https://github.com/1069982559/dsh-termux/releases/tag/v0.4.0-rc.1-termux.2)
  (`SHA-256 51d4b7ac32e423ba616f280e3eedd641a4785d9924871e8b2be7ef665286aafb`)

This is **not** an official DeepSeek build. Upstream DSH 0.4 is still a release
candidate.

## Build on Linux (g98)

Requirements: Node.js 24, npm, `cmake`, `make`, `python3`, Android NDK r31.

```bash
export ANDROID_NDK_HOME=/opt/android-ndk-r31
UPSTREAM_VERSION=0.4.0-rc.1 TERMUX_REVISION=2 \
  bash scripts/build-termux.sh
```

Result:

```text
dist/dsh-termux-0.4.0-rc.1-termux.2.tgz
dist/dsh-termux.tgz
dist/*.sha256
```

If `cmake` is not on `PATH`, set `CMAKE_BIN=/path/to/cmake`.

## Install in Termux

```bash
pkg install nodejs-lts
npm i -g ./dsh-termux-0.4.0-rc.1-termux.2.tgz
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

## Sandbox

The package bundles `bin/abwrap` (dukmu/abwrap-android `3.0.4`, MIT, plus the
preserve-inherited-cwd patch) and configures the official
`@deepseek-ai/dsh-sandbox-local` provider to use it as its `runnerCommand` in
the shipped profiles. In `workspace-write` mode the workspace is mounted
writable over a read-only root: writes inside the workspace succeed, while
writes elsewhere fail with `Read-only file system`. `bin/dsh` exports
`DSH_TERMUX_ABWRAP` and a Termux `TMPDIR` fallback so the runner works from
the command-line wrapper.

This is a **userspace file-write boundary only**. Network, PID and UID
isolation are not provided; stock Termux also lacks the kernel namespaces
used by bubblewrap. The package does not claim those capabilities.

## Credits

The packaging approach and several Android patches are based on
[sunflower2333/dsh-android](https://github.com/sunflower2333/dsh-android) and
the Termux findings in
[dsh-android#2](https://github.com/sunflower2333/dsh-android/issues/2).
The bundled sandbox runner is [dukmu/abwrap-android](https://github.com/dukmu/abwrap-android).
