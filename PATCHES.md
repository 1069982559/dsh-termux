# Android / Termux patches

Applied to a fresh `@deepseek-ai/dsh` npm install before packing. Every source
replacement is guarded by an exact match assertion; an upstream refactor fails
the build instead of silently producing an unpatched tarball.

1. **koffi statx fallback** — Android defines `__linux__`, but Bionic's `statx`
   declarations conflict with koffi's Linux branch. Android is excluded so the
   existing `fstatat`/`fstat` implementation is used.
2. **koffi command helper** — Bionic only exposes the required `posix_spawn`
   file actions from API 28. The helper is disabled with `ENOSYS` below API 28;
   DSH's FFI path does not call it.
3. **koffi native build** — Compiled with NDK r31, API 24, arm64 and the shared
   C++ runtime. Node-API symbols are intentionally left unresolved so Android's
   loader binds them from the Node process.
4. **node-pty native build** — Cross-compiled with node-gyp and the NDK, then
   copied to `prebuilds/android-arm64/pty.node`. The Linux-only `-lutil` link is
   disabled because Android provides PTY APIs through Bionic.
5. **node-addon-require-builtin** — The npm tarball has no Android binary and no
   source. The vendored N-API source (upstream 0.1.9 tree, used by the 0.1.10
   entry package) is compiled for `android-arm64`.
6. **node-addon-system flock** — The package only ships a JavaScript error for
   Android. `src/flock.c` is compiled to
   `@deepseek-ai/node-addon-system-android-arm64/bin/system.node`; `flock.js`
   accepts the `android` platform.
7. **sharp WASM runtime** — Sharp has no Android native package.
   `@img/sharp-wasm32` is bundled and sharp's built-in fallback uses it.
8. **missing runtime packages** — the published `@deepseek-ai/dsh@0.3.0-rc.2`,
   `0.3.0-rc.4` and `0.4.0-rc.1` dependency sets do not pull
   `dsh-session-query`, `dsh-bash-local` or `dsh-llm-deepseek`. They are
   installed explicitly so session queries, the local bash backend and the
   DeepSeek LLM provider activate on both targets.
9. **session publication without hard links** — Android application sandboxes
   reject `link(2)` with `EACCES`. JSONL session initial publication uses a
   same-directory `rename(2)` on Android (with `rename` imported from
   `node:fs/promises`) and keeps hard links elsewhere.
10. **Termux bash default** — DSH 0.3 defaults its local terminal to `/bin/bash`;
    the package uses `$PREFIX/bin/bash` when `PREFIX` is set.
11. **Termux-safe CLI launcher** — upstream `lib/bin.js` starts with
    `#!/usr/bin/env node`, which stock Android does not provide. The package
    ships a `bin/dsh` wrapper using `/system/bin/sh` and resolves `node` from
    `PATH` (falling back to `$PREFIX/bin/node`).
12. **HMR startup guard (legacy 0.3 launchers only)** — Older launchers
    unconditionally load the HMR service and patch-file watcher; if that watcher
    is present it is gated on `--expose-internals`. DSH 0.4 ships the HMR service
    in `@deepseek-ai/dsh-hmr`, which already checks `--expose-internals` itself,
    so the build skips this legacy patch when the launcher has no patch-file
    watcher.
13. **Client HMR bundle polling opt-in** — `@deepseek-ai/dsh-client-hmr` polls
    every client bundle every 500 ms by default (about 0.6% of one core while
    idle on test1). The bundle watcher now defaults to `watchBundles:false`; the
    `PluginEvents` stream stays mounted, and development builds can opt in with
    `watchBundles:true`.
14. **Skill-filesystem polling interval** — `@deepseek-ai/dsh-skill-filesystem`
    polls missing skill roots at 100 ms by default (another 0.5-0.6% idle after
    startup `skills/list` on test1). The default `watchPollIntervalMs` is raised
    to 5000 ms; existing roots keep native watching and invalidation remains
    enabled.

15. **Runtime payload pruning** — the bundled npm tree omits source maps,
    TypeScript sources/declarations, package `docs/`, README/CHANGELOG text and
    non-Android native binaries (Windows/macOS prebuilds, DLL/EXE/LIB/PDB/
    dylib) and optional `@deepseek-ai/dsh-experimental-*` plugin bundles; all
    active profile bundles, JavaScript entry points, Android native modules and
    licenses stay intact. `verify-package.mjs` asserts representative removed build-only
    files absent.

16. **Bundled abwrap sandbox runner** — the package ships `bin/abwrap` built
    from dukmu/abwrap-android `3.0.4` plus
    `0001-preserve-inherited-cwd.patch` (MIT; license and notice in
    `third_party/abwrap/`), and injects into the `dsh-base` profile:
    `runnerCommand` pointing at `DSH_TERMUX_ABWRAP` (set by `bin/dsh` to the
    bundled binary) and `runnerFailureSignatures: ["abwrap: "]`. `bin/dsh`
    also provides a `TMPDIR` fallback to `$PREFIX/tmp` because abwrap needs a
    writable session root even when the Termux login environment is absent.
    The official `dsh-sandbox-local` provider still emits the upstream bwrap
    profile arguments; abwrap enforces the file-write boundary in userspace.
    This provides no network, PID or UID isolation.

## Verified

- SQLite session persistence uses Node's built-in `node:sqlite`.
- Sharp uses `@img/sharp-wasm32`; `@img/colour` is retained because it is a
  JavaScript dependency of sharp, not a platform binary.
- Native module smoke tests pass on Termux/Android 15; see
  [tests/RESULTS.md](tests/RESULTS.md).
- Sandbox: bundled abwrap `3.0.4` provides the userspace file-write boundary
  on stock Termux. The official provider’s `workspace-write` policy allowed an
  inside-workspace write (`WRITE-OK`) and rejected an outside write with
  `Read-only file system` on test1; see [tests/RESULTS.md](tests/RESULTS.md).
  Bubblewrap/Landlock and network/PID/UID isolation remain unavailable.
