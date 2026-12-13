#!/usr/bin/env node
// export-app-storage.mjs: copy every object in a Replit App Storage bucket to a local folder,
// with a manifest (path, size, md5, content type, custom metadata).
//
// Runs INSIDE Replit (the Shell of the same app), because App Storage credentials come from
// Replit's local helper at 127.0.0.1:1106, which exists only there.
//
//   npm install --no-save @google-cloud/storage
//   node export-app-storage.mjs --bucket <BUCKET_ID> --out ./storage-export [--prefix .private/] [--dry-run]
//   --out must be a new or empty folder.
//
// Read-only on the bucket. Prints no credentials or signed URLs. Not run against a live
// Replit account by the skill's CI: try --dry-run first and compare the count with the
// App Storage tool before copying.
import { createHash } from "node:crypto";
import { mkdir, readdir, writeFile } from "node:fs/promises";
import { createReadStream } from "node:fs";
import path from "node:path";

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => {
    if (a.startsWith("--")) acc.push([a.slice(2), all[i + 1] && !all[i + 1].startsWith("--") ? all[i + 1] : true]);
    return acc;
  }, []),
);
const bucketName = args.bucket;
const out = args.out || "./storage-export";
const prefix = typeof args.prefix === "string" ? args.prefix : undefined;
const dryRun = args["dry-run"] === true;
if (!bucketName || bucketName === true) {
  console.error("Usage: node export-app-storage.mjs --bucket <BUCKET_ID> --out <DIR> [--prefix P] [--dry-run]");
  process.exit(2);
}

const { Storage } = await import("@google-cloud/storage");
const SIDECAR = "http://127.0.0.1:1106";
const storage = new Storage({
  credentials: {
    audience: "replit",
    subject_token_type: "access_token",
    token_url: `${SIDECAR}/token`,
    type: "external_account",
    credential_source: { url: `${SIDECAR}/credential`, format: { type: "json", subject_token_field_name: "access_token" } },
    universe_domain: "googleapis.com",
  },
  projectId: "",
});

const md5File = (file) =>
  new Promise((resolve, reject) => {
    const h = createHash("md5");
    createReadStream(file).on("data", (d) => h.update(d)).on("end", () => resolve(h.digest("base64"))).on("error", reject);
  });

const root = path.resolve(out, "objects");
// Always export into a new, empty folder, so files deleted since an earlier export can't linger.
if (!dryRun) {
  const existing = await readdir(path.resolve(out)).catch(() => []);
  if (existing.length) {
    console.error(`${out} is not empty. Export into a new folder (e.g. ./storage-export-final).`);
    process.exit(2);
  }
}
const [files] = await storage.bucket(bucketName).getFiles(prefix ? { prefix } : {});
const manifest = [];
let bytes = 0;
for (const file of files) {
  if (file.name.endsWith("/")) continue; // folder placeholders
  const target = path.resolve(root, file.name);
  if (!target.startsWith(root + path.sep)) throw new Error(`Unsafe object name: ${file.name}`);
  const m = file.metadata;
  const size = Number(m.size || 0);
  bytes += size;
  const entry = { name: file.name, size, md5: m.md5Hash || null, contentType: m.contentType || null, metadata: m.metadata || {} };
  if (!dryRun) {
    await mkdir(path.dirname(target), { recursive: true });
    await file.download({ destination: target, validation: "md5" });
    const got = await md5File(target);
    if (entry.md5 && got !== entry.md5) throw new Error(`Checksum mismatch for ${file.name}`);
    entry.md5 = got;
  }
  manifest.push(entry);
}
console.log(`${dryRun ? "Would copy" : "Copied"} ${manifest.length} objects, ${bytes} bytes, from bucket ${bucketName}${prefix ? ` (prefix ${prefix})` : ""}.`);
if (!dryRun) {
  await mkdir(root, { recursive: true }); // an empty bucket still gets an empty manifest
  await writeFile(path.resolve(out, "manifest.json"), JSON.stringify({ bucket: bucketName, prefix: prefix || "", exportedAt: new Date().toISOString(), objects: manifest }, null, 2));
  console.log(`Files in ${root}, manifest in ${path.resolve(out, "manifest.json")}`);
}
