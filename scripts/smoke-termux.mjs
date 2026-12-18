#!/usr/bin/env node

import { createRequire } from "node:module";
import { promises as fs } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const root = resolve(process.argv[2] || process.cwd());
const require = createRequire(join(root, "package.json"));
const prefix = process.env.PREFIX || "/data/data/com.termux/files/usr";
const checks = [];

const narb = require("node-addon-require-builtin");
const info = narb.getBindingInfo();
if (info.backend !== "napi" || info.abi !== "napi-v9" || info.product !== "require-builtin") {
  throw new Error(`unexpected require-builtin binding: ${JSON.stringify(info)}`);
}
checks.push(`require-builtin: ${info.backend} ${info.abi} ${info.product}`);

const koffi = require("koffi");
const libc = koffi.load("libc.so");
const getpid = libc.func("int getpid(void)");
if (!Number.isInteger(getpid()) || getpid() <= 0) throw new Error("koffi getpid failed");
checks.push(`koffi: ${koffi.version} getpid=${getpid()}`);

const pty = require("node-pty");
const term = pty.spawn(join(prefix, "bin", "bash"), ["-lc", "printf PTY_OK"], {
  name: "xterm",
  cols: 80,
  rows: 24,
});
let output = "";
term.onData((data) => {
  output += data;
});
const exitCode = await new Promise((resolveExit) => term.onExit((event) => resolveExit(event.exitCode)));
if (exitCode !== 0 || !output.includes("PTY_OK")) {
  throw new Error(`node-pty smoke failed: exit=${exitCode} output=${JSON.stringify(output)}`);
}
checks.push(`node-pty: exit=${exitCode} output=ok`);

const sharp = require("sharp");
const png = await sharp({
  create: { width: 4, height: 4, channels: 3, background: "#ff0000" },
}).png().toBuffer();
if (png.length === 0) throw new Error("sharp produced an empty PNG");
checks.push(`sharp: png=${png.length} bytes`);

const { tryLockExclusive } = await import(pathToFileURL(
  join(root, "node_modules", "@deepseek-ai", "node-addon-system", "lib", "flock.js"),
).href);
const lockPath = join(process.env.TMPDIR || prefix, `dsh-termux-smoke-${process.pid}.lock`);
const handle = await fs.open(lockPath, "w");
await tryLockExclusive(handle.fd);
await handle.close();
await fs.rm(lockPath, { force: true });
checks.push("flock: acquired");

const { DatabaseSync } = await import("node:sqlite");
const db = new DatabaseSync(":memory:");
db.exec("create table t(x); insert into t values (41);");
const row = db.prepare("select x + 1 as y from t").get();
if (row.y !== 42) throw new Error(`node:sqlite returned ${row.y}`);
db.close();
checks.push("node:sqlite: ok");

console.log(checks.join("\n"));
console.log("PASS");
