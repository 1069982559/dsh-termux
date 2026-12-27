#!/usr/bin/env node

import { createHash } from "node:crypto";
import { access, readFile } from "node:fs/promises";
import { join } from "node:path";

const [root, expectedVersion] = process.argv.slice(2);
if (!root || !expectedVersion) {
  throw new Error("usage: verify-package.mjs <package-directory> <expected-version>");
}

const manifest = JSON.parse(await readFile(join(root, "package.json"), "utf8"));
if (manifest.name !== "dsh-termux" || manifest.version !== expectedVersion) {
  throw new Error(`unexpected package identity ${manifest.name}@${manifest.version}`);
}

const required = [
  "lib/bin.js",
  "bin/dsh",
  "bin/abwrap",
  "third_party/abwrap/LICENSE",
  "third_party/abwrap/NOTICE.md",
  "third_party/abwrap/0001-preserve-inherited-cwd.patch",
  "node_modules/node-pty/prebuilds/android-arm64/pty.node",
  "node_modules/koffi/build/koffi/android_arm64/koffi.node",
  "node_modules/@img/sharp-wasm32/index.cjs",
  "node_modules/node-addon-require-builtin-android-arm64/require_builtin.node",
  "node_modules/@deepseek-ai/node-addon-system-android-arm64/bin/system.node",
  "node_modules/@deepseek-ai/dsh-session-query/package.json",
  "node_modules/@deepseek-ai/dsh-bash-local/package.json",
  "node_modules/@deepseek-ai/dsh-llm-deepseek/package.json",
];
for (const relativePath of required) {
  await access(join(root, relativePath));
}

const abwrap = await readFile(join(root, "bin/abwrap"));
const abwrapHash = createHash("sha256").update(abwrap).digest("hex");
if (abwrapHash !== "c540727cf7b1c9075e5433a9bbed60801553ef08a788477bb948dc410a02923c") {
  throw new Error("unexpected abwrap binary SHA-256 " + abwrapHash);
}
const wrapper = await readFile(join(root, "bin/dsh"), "utf8");
if (!wrapper.includes("DSH_TERMUX_ABWRAP")) {
  throw new Error("bin/dsh wrapper does not export DSH_TERMUX_ABWRAP");
}
if (!wrapper.includes("export TMPDIR=")) {
  throw new Error("bin/dsh wrapper does not provide a TMPDIR fallback");
}

for (const relativePath of [
  "docs",
  "node_modules/http-proxy-agent/dist/index.js.map",
  "node_modules/http-proxy-agent/dist/index.d.ts",
  "node_modules/@anthropic-ai/sdk/src/core/credentials.ts",
  "node_modules/openai/README.md",
  "node_modules/node-pty/third_party/conpty",
  "node_modules/@deepseek-ai/libreoffice-kit/frame-forwarding/prebuilds/win32-x64",
  "node_modules/@deepseek-ai/dsh-experimental-inspector",
]) {
  try {
    await access(join(root, relativePath));
    throw new Error(`unexpected build-only payload shipped: ${relativePath}`);
  } catch (error) {
    if (error?.code !== "ENOENT") throw error;
  }
}

// B04: the Koffi build tree must not ship CMake intermediates or the duplicate
// Release/Output copy; only build/koffi/android_arm64/koffi.node remains.
const koffiRoot = join(root, "node_modules", "koffi", "build", "koffi", "android_arm64");
for (const forbidden of ["CMakeCache.txt", "Makefile", "koffi_unity.cpp", "koffi_unity.cpp.o", "Release", "CMakeFiles"]) {
  try {
    await access(join(koffiRoot, forbidden));
    throw new Error(`unexpected Koffi build intermediate shipped: ${forbidden}`);
  } catch (error) {
    if (error?.code !== "ENOENT") throw error;
  }
}

const checks = [
  [join("node_modules", "koffi", "lib", "native", "base", "base.cc"), "defined(__ANDROID__)"],
  [join("node_modules", "koffi", "lib", "native", "base", "base.cc"), "__ANDROID_API__ < 28"],
  [join("node_modules", "koffi", "src", "koffi", "CMakeLists.txt"), "--unresolved-symbols=ignore-all"],
  [join("node_modules", "@deepseek-ai", "dsh-session-persistence-jsonl", "lib", "index.js"), 'process.platform === "android"'],
  [
    join("node_modules", "@deepseek-ai", "dsh-session-persistence-jsonl", "lib", "index.js"),
    /^import \{[^}\n]*\brename\b[^}\n]*\} from "node:fs\/promises";$/m,
  ],
  [join("node_modules", "@deepseek-ai", "node-addon-system", "lib", "flock.js"), "platform !== 'android'"],
  [join("node_modules", "@deepseek-ai", "dsh-terminal-bash", "lib", "index.js"), "process.env.PREFIX"],
  [join("node_modules", "@deepseek-ai", "dsh-client-hmr", "lib", "index.js"), "watchBundles: z.boolean().default(false)"],
  [join("node_modules", "@deepseek-ai", "dsh-client-hmr", "lib", "index.js"), "if (!config.watchBundles) return;"],
  [join("node_modules", "@deepseek-ai", "dsh-skill-filesystem", "lib", "index.js"), "DEFAULT_WATCH_POLL_INTERVAL_MS = 5000"],
  [join("node_modules", "@deepseek-ai", "dsh-base", "cordis.patch.yml"), "DSH_TERMUX_ABWRAP"],
];
for (const [relativePath, needle] of checks) {
  const source = await readFile(join(root, relativePath), "utf8");
  const present = typeof needle === "string" ? source.includes(needle) : needle.test(source);
  if (!present) throw new Error(`missing patch marker in ${relativePath}`);
}

console.log(`verified ${manifest.name}@${manifest.version}`);
