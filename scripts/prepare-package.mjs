#!/usr/bin/env node

import { chmod, mkdir, readdir, readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";

const [root, packageVersion] = process.argv.slice(2);
if (!root || !packageVersion) {
  throw new Error("usage: prepare-package.mjs <dsh-package-directory> <termux-version>");
}

const manifestPath = join(root, "package.json");
const manifest = JSON.parse(await readFile(manifestPath, "utf8"));
manifest.name = "dsh-termux";
manifest.version = packageVersion;
manifest.bin = { dsh: "bin/dsh", "dsh-termux": "bin/dsh" };
delete manifest.scripts;

const packageDirectories = [];
for (const entry of await readdir(join(root, "node_modules"), { withFileTypes: true })) {
  if (!entry.isDirectory() || entry.name === ".bin") continue;
  if (!entry.name.startsWith("@")) {
    packageDirectories.push(entry.name);
    continue;
  }
  for (const scoped of await readdir(join(root, "node_modules", entry.name), { withFileTypes: true })) {
    if (scoped.isDirectory()) packageDirectories.push(join(entry.name, scoped.name));
  }
}

const installed = [];
for (const directory of packageDirectories) {
  const dependency = JSON.parse(await readFile(join(root, "node_modules", directory, "package.json"), "utf8"));
  if (typeof dependency.name !== "string" || typeof dependency.version !== "string") {
    throw new Error(`invalid installed package metadata in ${directory}`);
  }
  installed.push([dependency.name, dependency.version]);
}
installed.sort(([left], [right]) => left.localeCompare(right));

manifest.dependencies = Object.fromEntries(installed);
const dependencies = installed.map(([name]) => name);
for (const required of [
  "node-pty",
  "koffi",
  "sharp",
  "@img/sharp-wasm32",
  "node-addon-require-builtin",
  "node-addon-require-builtin-android-arm64",
  "@deepseek-ai/node-addon-system-android-arm64",
]) {
  if (!dependencies.includes(required)) {
    throw new Error(`offline package is missing required dependency ${required}`);
  }
}
manifest.bundledDependencies = dependencies;

const wrapperPath = join(root, "bin", "dsh");
await mkdir(join(root, "bin"), { recursive: true });
await writeFile(wrapperPath, `#!/system/bin/sh
set -e
self=$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")
dir=$(dirname "$self")
root=$(cd "$dir/.." && pwd)
export DSH_TERMUX_ABWRAP="\${DSH_TERMUX_ABWRAP:-$root/bin/abwrap}"
export TMPDIR="\${TMPDIR:-\${PREFIX:-/data/data/com.termux/files/usr}/tmp}"
if command -v node >/dev/null 2>&1; then
  exec node "$dir/../lib/bin.js" "$@"
fi
exec "\${PREFIX:-/data/data/com.termux/files/usr}/bin/node" "$dir/../lib/bin.js" "$@"
`);
await chmod(wrapperPath, 0o755);

await writeFile(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
console.log(`prepared ${manifest.name}@${manifest.version} with ${dependencies.length} bundled dependencies`);
