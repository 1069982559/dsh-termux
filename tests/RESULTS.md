# DSH Termux 0.3.0-rc.2 test record

Date: 2026-12-14

## Artifact

- Package: `dsh-termux@0.3.0-rc.2-termux.1`
- Tarball: `dsh-termux-0.3.0-rc.2-termux.1.tgz`
- Size: `106,219,169` bytes
- SHA-256: `6774caf7d9b1d88189a6282dd005c8c0cfd47ba5074bc5a713ba9d02c39f454b`
- Host build: g98 (arm64 Linux), Node 24.23.0, Android NDK r29
- Target: Android arm64, API 24

## Termux device

- Android 12, aarch64, Termux uid `u0_a97`
- Node.js `24.23.0`, npm `12.2.3`
- Install command:

```bash
npm install --prefix "$PWD/global" --ignore-scripts --no-audit --no-fund \
  ./dsh-termux-0.3.0-rc.2-termux.1.tgz
```

- npm result: `added 1 package in 2m`, installed tree about 454 MiB.
- `dsh --version` -> `0.3.0-rc.2`

## Web smoke

```text
$ dsh web --no-open --port 0
dsh web: http://127.0.0.1:46451/?token=...
```

- HTTP request with the printed token: `200`, `49,543` bytes of HTML.
- No `entries did not activate` warning.
- The missing packages from the earlier rc.2 npm tree are bundled:
  `dsh-session-query`, `dsh-bash-local`, `dsh-llm-deepseek`.

## Native module smoke

Run from the installed package directory:

```bash
node scripts/smoke-termux.mjs .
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
- `koffi` 3.1.1
- `node-pty` 1.2.0-beta.15
- `@deepseek-ai/node-addon-system` flock
- Node built-in `node:sqlite`

Sharp uses the bundled `@img/sharp-wasm32` fallback.

## Notes

- This is an experimental package for DSH `0.3.0-rc.2`; upstream has not
  published a stable 0.3 release yet.
- The `dsh` CLI uses a Termux-safe `bin/dsh` wrapper because upstream's
  `lib/bin.js` shebang is `#!/usr/bin/env node`, which does not exist on stock
  Android.
- Sandboxed command execution is not expected to work on stock Termux without
  manual approval/Full Access, matching the upstream dsh-termux limitation.
