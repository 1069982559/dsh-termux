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

## Install in Termux（在 Termux 上安装）

> **未发布到 npm。** 本仓库编译的 `dsh-termux@0.4.0-rc.1-termux.2` 只通过 GitHub
> Release 提供；npm 上的 `dsh-termux@0.2.2` 属于另一个仓库
> （`Verchiel666/dsh-termux`），不是本包，请勿执行 `npm i -g dsh-termux`。
> 请先从下方 Release 链接下载 tarball，再本地安装。

- 仓库：<https://github.com/1069982559/dsh-termux>
- Release：
  <https://github.com/1069982559/dsh-termux/releases/tag/v0.4.0-rc.1-termux.2>
- Tarball 直链：
  <https://github.com/1069982559/dsh-termux/releases/download/v0.4.0-rc.1-termux.2/dsh-termux-0.4.0-rc.1-termux.2.tgz>

前置条件：Android arm64（API 24+）、可用的 Termux（建议使用 F-Droid 或
Termux GitHub Releases 的版本），以及用于安装 Node.js 和下载离线包的网络。

1. 在手机浏览器打开上面的 Release 链接（或直接使用 tarball 直链），
   下载 `dsh-termux-0.4.0-rc.1-termux.2.tgz` 到手机的 `Downloads` 目录。
2. 打开 Termux，执行：

```bash
pkg update
pkg install nodejs-lts
termux-setup-storage      # 按 Android 提示允许存储权限
cd ~/storage/downloads
npm i -g ./dsh-termux-0.4.0-rc.1-termux.2.tgz
dsh --version             # 应输出 0.4.0-rc.1
```

说明：

- 离线包内含 619 个依赖和 Android arm64 原生模块，`npm i -g` 不会联网拉取依赖；
  只有 `pkg install nodejs-lts` 需要网络。
- 如果离线包不在 `Downloads`，进入实际目录后使用对应文件路径。
- 也可以直接在 Termux 中下载 tarball（需要 `curl`）：

  ```bash
  pkg install curl
  curl -LO https://github.com/1069982559/dsh-termux/releases/download/v0.4.0-rc.1-termux.2/dsh-termux-0.4.0-rc.1-termux.2.tgz
  ```
- 安装会把 `dsh` 链接到 Termux 的 `$PREFIX/bin`；若提示找不到 `dsh`，
  重新打开一个 Termux 会话再试。
- 包内的 `bin/dsh` wrapper 会自动设置 `DSH_TERMUX_ABWRAP` 与 `TMPDIR`，
  无需手动配置。

## Open and use（打开与使用）

```bash
dsh web --no-open
```

终端会输出类似下面的地址：

```text
dsh web: http://127.0.0.1:41775/?token=<...>
```

- 复制完整地址（包含 `?token=...`）到手机浏览器打开。`127.0.0.1` 仅在手机
  本机可访问；带 token 的地址用于本机登录，不要对外分享。
- 首次打开按页面引导登录 DeepSeek 账号或配置模型 API Key；之后可在**设置 → 模型**
  中管理模型和凭据。
- 进入界面后选择或添加工作区，新建会话，输入任务即可开始使用。`dsh web` 进程需要
  保持运行，使用浏览器期间不要关闭 Termux 中的该进程。
- 直接运行 `dsh web` 会尝试自动打开默认浏览器；Termux 环境若无法自动打开，会
  提示使用终端打印的 URL。教程推荐 `--no-open` 后手动复制地址。
- 默认文件权限为 `workspace-write`：工作区内可写，工作区外写入会被 abwrap
  拒绝；详见 [Sandbox](#sandbox)。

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
