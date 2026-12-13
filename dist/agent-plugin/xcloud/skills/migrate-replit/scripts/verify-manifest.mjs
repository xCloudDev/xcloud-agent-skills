#!/usr/bin/env node
// verify-manifest.mjs: check that a folder holds every object in an export manifest,
// with the same size and md5. Use it after copying App Storage files to the new storage.
//
//   node verify-manifest.mjs --manifest storage-export/manifest.json --dir /path/to/storage/root
//
// Exit 0 when everything matches, 1 when anything is missing, different, or in the folder
// but not in the manifest (pass --allow-extra to permit extra files). Read-only.
import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";

const argv = process.argv.slice(2);
const arg = (k) => { const i = argv.indexOf(`--${k}`); return i >= 0 ? argv[i + 1] : undefined; };
const manifestPath = arg("manifest");
const dir = arg("dir");
if (!manifestPath || !dir) {
  console.error("Usage: node verify-manifest.mjs --manifest <manifest.json> --dir <storage root>");
  process.exit(2);
}
const md5 = (file) =>
  new Promise((resolve, reject) => {
    const h = createHash("md5");
    createReadStream(file).on("data", (d) => h.update(d)).on("end", () => resolve(h.digest("base64"))).on("error", reject);
  });

const { objects } = JSON.parse(await readFile(manifestPath, "utf8"));
const root = path.resolve(dir);
let missing = 0, different = 0, bytes = 0;
for (const o of objects) {
  const file = path.resolve(root, o.name);
  if (!file.startsWith(root + path.sep)) { console.log(`UNSAFE   ${o.name}`); different++; continue; }
  let st;
  try { st = await stat(file); } catch { console.log(`MISSING  ${o.name}`); missing++; continue; }
  if (st.size !== o.size || (o.md5 && (await md5(file)) !== o.md5)) { console.log(`DIFFERS  ${o.name}`); different++; continue; }
  bytes += st.size;
}
const listed = new Set(objects.map((o) => path.resolve(root, o.name)));
const walk = async (d) => {
  const files = [];
  for (const e of await readdir(d, { withFileTypes: true })) {
    const f = path.join(d, e.name);
    if (e.isDirectory()) files.push(...(await walk(f)));
    else files.push(f);
  }
  return files;
};
let extra = 0;
for (const f of await walk(root)) if (!listed.has(f)) { console.log(`EXTRA    ${path.relative(root, f)}`); extra++; }
const allowExtra = argv.includes("--allow-extra");
const ok = objects.length - missing - different;
console.log(`${ok}/${objects.length} objects match (${bytes} bytes). Missing: ${missing}. Different: ${different}. Extra: ${extra}.`);
process.exit(missing || different || (extra && !allowExtra) ? 1 : 0);
