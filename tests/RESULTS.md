# DSH Termux 0.3.0-rc.4 test record

Date: 2026-12-18

## Artifact

- Package: `dsh-termux@0.3.0-rc.4-termux.1`
- Tarball: `dsh-termux-0.3.0-rc.4-termux.1.tgz`
- Size: `38,634,820` bytes
- SHA-256: `a0e936e18682e89cadfdd0d031beacd91e412b61f8f0de4adab96bb15f645045`
- Upstream target: `@deepseek-ai/dsh@0.3.0-rc.4`
- Host build: g98 (arm64 Linux), Node `24.23.0`, npm `11.21.3`,
  `/opt/android-ndk-r31` (clang 23.0.1; ELF objects tagged NDK r31-beta1)
- Target: Android arm64, API 24

Build command on g98:

```bash
export ANDROID_NDK_HOME=/opt/android-ndk-r31
CMAKE_BIN=/opt/cmake/bin/cmake \
  UPSTREAM_VERSION=0.3.0-rc.4 TERMUX_REVISION=1 \
  bash scripts/build-termux.sh
```

The guarded source patches in `patch-dsh.mjs` applied unchanged. The optional
patch-file HMR guard is still skipped because the 0.3 launcher no longer has
that watcher. The three runtime packages absent from the published
`@deepseek-ai/dsh` dependency set (`dsh-session-query`, `dsh-bash-local`,
`dsh-llm-deepseek`) are still installed explicitly at `0.3.0-rc.4`.

`prepare-package.mjs` produced a manifest with 615 bundled dependencies;
`verify-package.mjs` passed, and all four native modules were confirmed as
ARM aarch64 ELF objects. The 38.63 MB compressed payload remains comparable to
rc.2 termux.7 (38.61 MB) while upgrading the runtime and keeping optional
`@deepseek-ai/dsh-experimental-*` bundles pruned.

## Termux device

- Android 15 (SDK 35), aarch64, Termux uid `10097`
- Node.js `24.23.0`, npm `12.2.3`
- Install into an isolated prefix:

```bash
npm install -g --prefix "$HOME/b05-prefix" --ignore-scripts \
  --no-audit --no-fund ./dsh-termux-0.3.0-rc.4-termux.1.tgz
```

- npm result: `added 1 package in 37s`; installed tree `154M` (`du -sh`).
- `b05-prefix/bin/dsh --version` -> `0.3.0-rc.4`
- `node b05-prefix/lib/node_modules/dsh-termux/lib/bin.js --version` ->
  `0.3.0-rc.4`

## Web smoke

Run with an isolated home:

```bash
DSH_HOME="$HOME/b05-web-home" DSH_AGENTS_HOME="$HOME/b05-web-home/agents" \
  DSH_TELEMETRY_DISABLED=1 \
  node "$HOME/b05-test/lib/bin.js" web --no-open --host 127.0.0.1 --port 0
```

The process printed:

```text
dsh web: http://127.0.0.1:41625/?token=<redacted>
```

- The tokenized request returns `303` to exchange the token for a cookie; a
  cookie-jar request with redirects returns `200` and `49,543` bytes of HTML.
- The server log contained only the URL above, with no
  `entries did not activate` warning.
- The served boot HTML identifies version `0.3.0-rc.4` and exposes the client
  module batches. Fetching the five script/preload/asset URLs with the session
  cookie returned `200` for all five.

## Native module smoke

Run from the repository against the unpacked package root:

```bash
node scripts/smoke-termux.mjs "$HOME/b05-test"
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
- `node-pty` (spawned Termux bash, received `PTY_OK`, exit code 0)
- `@deepseek-ai/node-addon-system` flock (exclusive lock acquired)
- Node built-in `node:sqlite`

Sharp uses the bundled `@img/sharp-wasm32` fallback and encoded a 4x4 PNG.

## Android JSONL publication

`process.platform` is `android` under Termux. Calling the patched
`JsonlSessionPersistence.prototype.materializePosix` for a fresh session id
on Android produced:

```text
platform android
{ entries: ['session.jsonl'], text: 'ANDROID_JSONL_PUBLISH_OK' }
ANDROID_JSONL_PUBLISH_OK
```

Only the final `session.jsonl` remained in the session directory; the
temporary file was published with `rename(2)` and removed, without calling the
unsupported hard-link path.

## Notes

- This is an experimental package for DSH `0.3.0-rc.4`; upstream has not
  published a stable 0.3 release yet.
- The `dsh` CLI uses a Termux-safe `bin/dsh` wrapper because upstream's
  `lib/bin.js` shebang is `#!/usr/bin/env node`, which does not exist on stock
  Android.
- Sandboxed command execution is not expected to work on stock Termux without
  manual approval/Full Access, matching the upstream dsh-termux limitation.
- This record covers the standalone `dsh-termux` engine package. Integration
  into the DSH Geek APK and its pinned engine/provision scripts is tracked
  separately.
