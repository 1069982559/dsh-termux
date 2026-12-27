# DSH Termux 0.4.0-rc.1 test record

Date: 2026-12-27

## Artifact

- Package: `dsh-termux@0.4.0-rc.1-termux.2`
- Tarball: `dsh-termux-0.4.0-rc.1-termux.2.tgz`
- Size: `39,046,715` bytes
- SHA-256: `51d4b7ac32e423ba616f280e3eedd641a4785d9924871e8b2be7ef665286aafb`
- Upstream target: `@deepseek-ai/dsh@0.4.0-rc.1`
- Host build: arm64 Linux (RK3588, kernel 6.12), Node `24.24.0`, npm `11.21.3`,
  `/opt/android-ndk-r31` (clang 23.0.1; ELF objects tagged NDK r31-beta1),
  cmake `3.31.6`
- Target: Android arm64, API 24
- Bundled sandbox runner: `bin/abwrap` (dukmu/abwrap-android `3.0.4`,
  ARM64 Android PIE, SHA-256
  `c540727cf7b1c9075e5433a9bbed60801553ef08a788477bb948dc410a02923c`)

Build command on the arm64 Linux host:

```bash
export ANDROID_NDK_HOME=/opt/android-ndk-r31
CMAKE_BIN=/usr/bin/cmake \
  UPSTREAM_VERSION=0.4.0-rc.1 TERMUX_REVISION=2 \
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
`verify-package.mjs` passed, and all bundled native ELF objects (including the
new `bin/abwrap`) were confirmed as ARM aarch64. The 39.05 MB compressed
payload is slightly larger than 0.3.0-rc.4-termux.1 (38.63 MB) while upgrading
the runtime and keeping optional `@deepseek-ai/dsh-experimental-*` bundles
pruned.

The package now also injects the sandbox runner into the `dsh-base`
`cordis.patch.yml`:

```yaml
- id: sandbox
  name: '@deepseek-ai/dsh-sandbox-local'
  config:
    runnerCommand: !!js "[process.env.DSH_TERMUX_ABWRAP || ((process.argv[1] && process.argv[1].endsWith('/lib/bin.js') ? process.argv[1].slice(0, -11) : '/') + '/bin/abwrap')]"
    runnerFailureSignatures:
      - 'abwrap: '
```

## Termux device

- Android 15 (SDK 35), aarch64, Termux uid `u0_a124` (10124)
- Node.js `24.24.0`, npm `12.2.3`
- Install into an isolated prefix:

```bash
npm install -g --prefix "$HOME/b042-prefix" --ignore-scripts \
  --no-audit --no-fund ./dsh-termux-0.4.0-rc.1-termux.2.tgz
```

- npm result: `added 1 package in 45s`; installed tree `183M` (`du -sh`).
- `b042-prefix/bin/dsh --version` -> `0.4.0-rc.1`
- `bin/abwrap` SHA-256 -> `c540727cf7b1c9075e5433a9bbed60801553ef08a788477bb948dc410a02923c`

The wrapper adds both sandbox environment values even when the caller has no
Termux login environment. Running `sh -x b042-prefix/bin/dsh --version` with
`TMPDIR` unset produced:

```text
TMPDIR_before=unset
+ export DSH_TERMUX_ABWRAP=/data/data/com.termux/files/home/b042-prefix/lib/node_modules/dsh-termux/bin/abwrap
+ export TMPDIR=/data/data/com.termux/files/usr/tmp
0.4.0-rc.1
```

## Web smoke

Run through the package wrapper with an isolated home and `TMPDIR` unset:

```bash
DSH_HOME="$HOME/b042-final-home" DSH_AGENTS_HOME="$HOME/b042-final-home/agents" \
  DSH_TELEMETRY_DISABLED=1 \
  "$HOME/b042-prefix/bin/dsh" web --no-open --host 127.0.0.1 --port 0
```

The process printed:

```text
dsh web: http://127.0.0.1:38115/?token=<redacted>
```

- The tokenized request returns `303` to exchange the token for a cookie; a
  cookie-jar request with redirects returns `200` and `50,313` bytes of HTML.
- The served boot HTML contains version `0.4.0-rc.1`.
- Fetching every referenced client resource (three plugin bundle URLs, the
  manifest, three icon/favicon files, the main JS bundle and the CSS bundle)
  with the session cookie returned `200` for all `9 / 9`.
- The server log contained only the URL above, with no
  `entries did not activate` warning and no errors.

## Native module smoke

Run from the repository against the installed package root:

```bash
node scripts/smoke-termux.mjs "$HOME/b042-prefix/lib/node_modules/dsh-termux"
```

Observed:

```text
require-builtin: napi napi-v9 require-builtin
koffi: 3.1.1 getpid=4267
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

## Sandbox (abwrap workspace-write)

The installed `bin/abwrap` was loaded through the official
`@deepseek-ai/dsh-sandbox-local` provider with the configured runner and
failure signature. `ctx.sandbox.confine` emitted the upstream bwrap profile
arguments and `enforcement: full`:

```text
enforcement=full
--ro-bind / / --dev /dev --unshare-pid --proc /proc --die-with-parent \
  --tmpfs /tmp --bind <workspace> <workspace> -- <termux-bash> -c <command>
```

The confined command was spawned with `cwd=<workspace>` and Termux's
`TMPDIR=$PREFIX/tmp`. It wrote `probe.txt` inside the workspace and attempted
to write `$HOME/b042-outside.txt` outside it:

```text
probe=WRITE-OK
outside=/data/data/com.termux/files/usr/bin/bash: line 1: /data/data/com.termux/files/home/b042-outside.txt: Read-only file system
OUTSIDE_RC=1
tmp=TMP-OK
PROC_READABLE
OUTSIDE_EXISTS_AFTER=false
```

So the file-write boundary is enforced: workspace writes succeed, outside
writes are rejected with `Read-only file system`, the outside file is absent,
and `/tmp` inside the profile is writable. `abwrap` provides userspace file
enforcement only; this test does **not** establish network, PID or UID
isolation, and test1's kernel has `CONFIG_USER_NS` and `CONFIG_PID_NS`
disabled.

## Android JSONL publication

`process.platform` is `android` under Termux. Calling the patched
`JsonlSessionPersistence.prototype.materializePosix` for a fresh session id
on Android (verified in the `termux.1` build; the persistence patch and module
are unchanged in `termux.2`) produced:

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
  Android. The wrapper also exports `DSH_TERMUX_ABWRAP` and a `TMPDIR`
  fallback so abwrap can create its session root.
- The bundled abwrap sandbox enforces the workspace file-write boundary on
  stock Termux. Bubblewrap/Landlock and network/PID/UID isolation remain
  unavailable; no such capability is claimed.
- The device test prefix, home, cookies, logs and pushed test files were
  removed after verification.
- This record covers the standalone `dsh-termux` engine package. Integration
  into the DSH Geek APK and its pinned engine/provision scripts is tracked
  separately.
