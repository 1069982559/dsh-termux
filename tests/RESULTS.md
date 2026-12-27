# DSH Termux 0.4.0-rc.1 test record

Date: 2026-12-27

## Artifact

- Package: `dsh-termux@0.4.0-rc.1-termux.1`
- Tarball: `dsh-termux-0.4.0-rc.1-termux.1.tgz`
- Size: `39,000,675` bytes
- SHA-256: `4c6e560c8a2a862aba2bbc716e9c059310e8a2458b8d7d8708fcc671cecae7e3`
- Upstream target: `@deepseek-ai/dsh@0.4.0-rc.1`
- Host build: arm64 Linux (RK3588, kernel 6.12), Node `24.24.0`, npm `11.21.3`,
  `/opt/android-ndk-r31` (clang 23.0.1; ELF objects tagged NDK r31-beta1),
  cmake `3.31.6`
- Target: Android arm64, API 24

Build command on the arm64 Linux host:

```bash
export ANDROID_NDK_HOME=/opt/android-ndk-r31
CMAKE_BIN=/usr/bin/cmake \
  UPSTREAM_VERSION=0.4.0-rc.1 TERMUX_REVISION=1 \
  bash scripts/build-termux.sh
```

The guarded source patches in `patch-dsh.mjs` applied unchanged. The optional
profile-boot HMR guard is skipped because the 0.4 launcher no longer contains
that patch-file watcher; the HMR service now ships in `@deepseek-ai/dsh-hmr`
and already checks `--expose-internals` itself. The three runtime packages
absent from the published `@deepseek-ai/dsh` dependency set
(`dsh-session-query`, `dsh-bash-local`, `dsh-llm-deepseek`) are still
installed explicitly at `0.4.0-rc.1`.

`prepare-package.mjs` produced a manifest with 619 bundled dependencies;
`verify-package.mjs` passed, and all four native modules were confirmed as
ARM aarch64 ELF objects. The 39.00 MB compressed payload is slightly larger
than 0.3.0-rc.4-termux.1 (38.63 MB) while upgrading the runtime and keeping
optional `@deepseek-ai/dsh-experimental-*` bundles pruned.

## Termux device

- Android 15 (SDK 35), aarch64, Termux uid `u0_a124` (10124)
- Node.js `24.24.0`, npm `12.2.3`
- Install into an isolated prefix:

```bash
npm install -g --prefix "$HOME/b040-prefix" --ignore-scripts \
  --no-audit --no-fund ./dsh-termux-0.4.0-rc.1-termux.1.tgz
```

- npm result: `added 1 package in 52s`; installed tree `183M` (`du -sh`).
- `b040-prefix/bin/dsh --version` -> `0.4.0-rc.1`
- `node b040-prefix/lib/node_modules/dsh-termux/lib/bin.js --version` ->
  `0.4.0-rc.1`

## Web smoke

Run with an isolated home:

```bash
DSH_HOME="$HOME/b040-web-home" DSH_AGENTS_HOME="$HOME/b040-web-home/agents" \
  DSH_TELEMETRY_DISABLED=1 \
  node "$HOME/b040-prefix/lib/node_modules/dsh-termux/lib/bin.js" web \
  --no-open --host 127.0.0.1 --port 0
```

The process printed:

```text
dsh web: http://127.0.0.1:41775/?token=<redacted>
```

- The tokenized request returns `303` to exchange the token for a cookie; a
  cookie-jar request with redirects returns `200` and `50,313` bytes of HTML.
- The server log contained only the URL above, with no
  `entries did not activate` warning and no errors.
- The served boot HTML identifies version `0.4.0-rc.1` and exposes the client
  module batches. Fetching the six script/preload/asset URLs with the session
  cookie returned `200` for all six.

## Native module smoke

Run from the repository against the installed package root:

```bash
node scripts/smoke-termux.mjs "$HOME/b040-prefix/lib/node_modules/dsh-termux"
```

Observed:

```text
require-builtin: napi napi-v9 require-builtin
koffi: 3.1.1 getpid=<pid>
node-pty: exit=0 output=ok
sharp: png=95 bytes
flock: acquired
node:sqlite: ok
PASS
```

The following Android arm64 ELF modules were loaded and exercised:

- `node-addon-require-builtin` N-API backend
- `koffi` `3.1.1` (`getpid` returned a positive PID)
- `node-pty` `1.2.0-beta.15` (spawned Termux bash, received `PTY_OK`, exit code 0)
- `@deepseek-ai/node-addon-system` `0.1.2` flock (exclusive lock acquired)
- Node built-in `node:sqlite`

Sharp `0.35.5` uses the bundled `@img/sharp-wasm32@0.35.5` fallback and
encoded a 4x4 PNG.

## Android JSONL publication

`process.platform` is `android` under Termux. Calling the patched
`JsonlSessionPersistence.prototype.materializePosix` for a fresh session id
on Android produced:

```text
platform android
entries ["session.jsonl"]
text ANDROID_JSONL_PUBLISH_OK
ANDROID_JSONL_PUBLISH_PASS
```

Only the final `session.jsonl` remained in the session directory; the
temporary file was published with `rename(2)` and removed, without calling the
unsupported hard-link path.

## Notes

- This is an experimental package for DSH `0.4.0-rc.1`; upstream has not
  published a stable 0.4 release yet.
- The `dsh` CLI uses a Termux-safe `bin/dsh` wrapper because upstream's
  `lib/bin.js` shebang is `#!/usr/bin/env node`, which does not exist on stock
  Android.
- Sandboxed command execution is not expected to work on stock Termux without
  manual approval/Full Access, matching the upstream dsh-termux limitation.
- The device test prefix, home, cookies, logs and pushed test files were
  removed after verification.
- This record covers the standalone `dsh-termux` engine package. Integration
  into the DSH Geek APK and its pinned engine/provision scripts is tracked
  separately.
