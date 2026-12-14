#!/usr/bin/env node

import { readFile, writeFile } from "node:fs/promises";

const filename = process.argv[2];
if (!filename) throw new Error("usage: patch-node-addon-system.mjs <flock.js>");

const source = await readFile(filename, "utf8");
const before = "if (platform !== 'linux' && platform !== 'darwin') {";
const after = "if (platform !== 'linux' && platform !== 'darwin' && platform !== 'android') {";
if (source.includes(after)) {
  console.log("already patched: node-addon-system flock platform guard");
} else {
  if (source.split(before).length - 1 !== 1) {
    throw new Error("node-addon-system: expected one platform guard");
  }
  await writeFile(filename, source.replace(before, after));
  console.log("patched: node-addon-system flock platform guard");
}
