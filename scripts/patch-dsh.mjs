#!/usr/bin/env node

import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";

const root = process.argv[2];
if (!root) throw new Error("usage: patch-dsh.mjs <dsh-package-directory>");

async function replaceOnce(relativePath, before, after, label) {
  const filename = join(root, relativePath);
  const source = await readFile(filename, "utf8");
  const matches = source.split(before).length - 1;
  if (matches !== 1) {
    throw new Error(`${label}: expected exactly one match in ${relativePath}, found ${matches}`);
  }
  await writeFile(filename, source.replace(before, after));
  console.log(`patched: ${label}`);
}

async function replaceOneOf(relativePath, variants, label) {
  const filename = join(root, relativePath);
  const source = await readFile(filename, "utf8");
  const matches = variants.filter(([before]) => source.split(before).length - 1 === 1);
  if (matches.length !== 1) {
    throw new Error(`${label}: expected exactly one known variant in ${relativePath}, found ${matches.length}`);
  }
  await writeFile(filename, source.replace(...matches[0]));
  console.log(`patched: ${label}`);
}

const koffiPath = "node_modules/koffi/lib/native/base/base.cc";
await replaceOneOf(koffiPath, [
  [
    "#if defined(__linux__)\n    const char *pathname = filename;",
    "#if defined(__linux__) && !defined(__ANDROID__)\n    const char *pathname = filename;",
  ],
  [
    "#if defined(__linux__) && defined(STATX_TYPE) && !defined(CORE_NO_STATX)\n    const char *pathname = filename;",
    "#if defined(__linux__) && !defined(__ANDROID__) && defined(STATX_TYPE) && !defined(CORE_NO_STATX)\n    const char *pathname = filename;",
  ],
  [
    "#if defined(__linux__) && defined(STATX_TYPE)\n    {\n        const char *pathname = filename;",
    "#if defined(__linux__) && !defined(__ANDROID__) && defined(STATX_TYPE)\n    {\n        const char *pathname = filename;",
  ],
], "koffi: use fstatat fallback on Android");

await replaceOnce(
  koffiPath,
  `bool ExecuteCommandLine(const char *cmd_line, const ExecuteInfo &info,
                        FunctionRef<Span<const uint8_t>()> in_func,
                        FunctionRef<void(Span<uint8_t> buf)> out_func, int *out_code)
{
    BlockAllocator temp_alloc;`,
  `bool ExecuteCommandLine(const char *cmd_line, const ExecuteInfo &info,
                        FunctionRef<Span<const uint8_t>()> in_func,
                        FunctionRef<void(Span<uint8_t> buf)> out_func, int *out_code)
{
#if defined(__ANDROID__) && __ANDROID_API__ < 28
    errno = ENOSYS;
    return false;
#else
    BlockAllocator temp_alloc;`,
  "koffi: disable command execution below Android API 28",
);

await replaceOnce(
  koffiPath,
  `    return true;
}

#endif

bool ExecuteCommandLine(const char *cmd_line, const ExecuteInfo &info,`,
  `    return true;
#endif
}

#endif

bool ExecuteCommandLine(const char *cmd_line, const ExecuteInfo &info,`,
  "koffi: close Android command execution guard",
);

await replaceOnce(
  "node_modules/koffi/src/koffi/CMakeLists.txt",
  "    target_link_options(koffi PRIVATE -Wl,--gc-sections)",
  `    target_link_options(koffi PRIVATE -Wl,--gc-sections)
    if(ANDROID)
        target_link_options(koffi PRIVATE -Wl,--unresolved-symbols=ignore-all)
    endif()`,
  "koffi: resolve Node-API symbols at module load time on Android",
);

await replaceOnce(
  "node_modules/koffi/src/koffi/CMakeLists.txt",
  `if(UNIX AND NOT APPLE)
    set(CMAKE_C_FLAGS "\${CMAKE_C_FLAGS} -D_FILE_OFFSET_BITS=64")
    set(CMAKE_CXX_FLAGS "\${CMAKE_CXX_FLAGS} -D_FILE_OFFSET_BITS=64")
    set(CMAKE_SHARED_LINKER_FLAGS "\${CMAKE_SHARED_LINKER_FLAGS} -z noexecstack")
endif()`,
  `if(UNIX AND NOT APPLE)
    set(CMAKE_C_FLAGS "\${CMAKE_C_FLAGS} -D_FILE_OFFSET_BITS=64")
    set(CMAKE_CXX_FLAGS "\${CMAKE_CXX_FLAGS} -D_FILE_OFFSET_BITS=64")
    set(CMAKE_SHARED_LINKER_FLAGS "\${CMAKE_SHARED_LINKER_FLAGS} -z noexecstack")
endif()

if(ANDROID)
    string(REPLACE "-Wl,--no-undefined " "" CMAKE_SHARED_LINKER_FLAGS "\${CMAKE_SHARED_LINKER_FLAGS}")
    string(APPEND CMAKE_SHARED_LINKER_FLAGS " -Wl,--unresolved-symbols=ignore-all")
endif()`,
  "koffi: override NDK --no-undefined for Node-API imports",
);

const sessionJsonlPath = "node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib/index.js";
await replaceOnce(
  sessionJsonlPath,
  "\t\t\tawait link(tmp, finalPath);",
  "\t\t\tif (process.platform === \"android\") await rename(tmp, finalPath);\n\t\t\telse await link(tmp, finalPath);",
  "session persistence: publish JSONL with rename on Android",
);

const sessionJsonlFile = join(root, sessionJsonlPath);
const sessionJsonlSource = await readFile(sessionJsonlFile, "utf8");
const fsPromisesImport = /^import \{ ([^}\n]+) \} from "node:fs\/promises";$/m;
const importMatch = sessionJsonlSource.match(fsPromisesImport);
if (!importMatch) {
  throw new Error("session persistence: node:fs/promises import not found");
}
const importedNames = importMatch[1].split(",").map((name) => name.trim());
if (!importedNames.includes("rename")) {
  importedNames.push("rename");
  importedNames.sort();
  await writeFile(
    sessionJsonlFile,
    sessionJsonlSource.replace(
      fsPromisesImport,
      `import { ${importedNames.join(", ")} } from "node:fs/promises";`,
    ),
  );
  console.log("patched: session persistence: import rename from node:fs/promises");
}

const terminalPath = "node_modules/@deepseek-ai/dsh-terminal-bash/lib/index.js";
await replaceOnce(
  terminalPath,
  'const DEFAULT_BASH_SHELL = "/bin/bash";',
  'const DEFAULT_BASH_SHELL = process.env.PREFIX ? `${process.env.PREFIX}/bin/bash` : "/bin/bash";',
  "terminal bash: use Termux bash default",
);

const baseProfilePath = "node_modules/@deepseek-ai/dsh-base/cordis.patch.yml";
const baseProfileFile = join(root, baseProfilePath);
const baseProfile = await readFile(baseProfileFile, "utf8");
const sandboxEntry = "    - id: sandbox\n      name: '@deepseek-ai/dsh-sandbox-local'";
if (baseProfile.split(sandboxEntry).length !== 2) {
  throw new Error("sandbox entry: expected exactly one match in " + baseProfilePath);
}
const sandboxConfig = (await readFile(new URL("../native/abwrap/sandbox-config.yml", import.meta.url), "utf8")).trimEnd();
await writeFile(baseProfileFile, baseProfile.replace(sandboxEntry, sandboxEntry + "\n      config:\n" + sandboxConfig));
console.log("patched: sandbox: use bundled abwrap runner");

const profileFiles = [];
const { readdir } = await import("node:fs/promises");
for (const name of await readdir(join(root, "lib"))) {
  if (!/^profile-boot-.*\.js$/.test(name)) continue;
  const source = await readFile(join(root, "lib", name), "utf8");
  if (source.includes("watchUserPatches(ctx")) profileFiles.push(join("lib", name));
}
if (profileFiles.length > 1) {
  throw new Error(`dsh HMR patch: expected at most one implementation chunk, found ${profileFiles.length}`);
}
if (profileFiles.length === 1) {
  const [profileBoot] = profileFiles;
  await replaceOnce(
    profileBoot,
    `\t\tif (ctx.get("hmr") === void 0) {
\t\t\tif (ctx.get("timer") === void 0) await ctx.loader.create({ name: "@deepseek-ai/cordis-plugin-timer" });
\t\t\tawait ctx.loader.create({
\t\t\t\tname: "@deepseek-ai/cordis-plugin-hmr",
\t\t\t\tconfig: { root: [] }
\t\t\t});
\t\t}
\t\tawait watchUserPatches(ctx, {
\t\t\tbinName: NAME,
\t\t\tfilename: composed.profile.patchPath,
\t\t\tcompose: composeLive
\t\t});
\t\tawait watchUserPatches(ctx, {
\t\t\tbinName: NAME,
\t\t\tfilename: homePatchPath(),
\t\t\tcompose: composeLive
\t\t});`,
    `\t\tif (ctx.get("hmr") === void 0 && process.execArgv.includes("--expose-internals")) {
\t\t\tif (ctx.get("timer") === void 0) await ctx.loader.create({ name: "@deepseek-ai/cordis-plugin-timer" });
\t\t\tawait ctx.loader.create({
\t\t\t\tname: "@deepseek-ai/cordis-plugin-hmr",
\t\t\t\tconfig: { root: [] }
\t\t\t});
\t\t}
\t\tif (ctx.get("hmr") !== void 0) {
\t\t\tawait watchUserPatches(ctx, {
\t\t\t\tbinName: NAME,
\t\t\t\tfilename: composed.profile.patchPath,
\t\t\t\tcompose: composeLive
\t\t\t});
\t\t\tawait watchUserPatches(ctx, {
\t\t\t\tbinName: NAME,
\t\t\t\tfilename: homePatchPath(),
\t\t\t\tcompose: composeLive
\t\t\t});
\t\t}`,
    "dsh: skip patch-file HMR without --expose-internals",
  );
} else {
  console.log("skipped: dsh HMR patch: upstream launcher has no patch-file watcher");
}

const clientHmrPath = "node_modules/@deepseek-ai/dsh-client-hmr/lib/index.js";
await replaceOnce(
  clientHmrPath,
  `const Config = z.object({ pollIntervalMs: z.number().step(1).min(1).default(500) });`,
  `const Config = z.object({ pollIntervalMs: z.number().step(1).min(1).default(500), watchBundles: z.boolean().default(false) });`,
  "client-hmr: add watchBundles option (default off)",
);
await replaceOnce(
  clientHmrPath,
  `\tctx.effect(() => {
\t\tsyncWatches();`,
  `\tctx.effect(() => {
\t\tif (!config.watchBundles) return;
\t\tsyncWatches();`,
  "client-hmr: skip bundle polling unless watchBundles is enabled",
);

const skillFilesystemPath = "node_modules/@deepseek-ai/dsh-skill-filesystem/lib/index.js";
await replaceOnce(
  skillFilesystemPath,
  "const DEFAULT_WATCH_POLL_INTERVAL_MS = 100;",
  "const DEFAULT_WATCH_POLL_INTERVAL_MS = 5000;",
  "skill-filesystem: raise watcher poll interval to 5000 ms",
);
