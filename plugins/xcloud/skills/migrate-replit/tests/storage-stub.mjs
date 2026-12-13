// Stand-in for @google-cloud/storage used by tests: STUB_OBJECTS=0 gives an empty bucket,
// otherwise two small objects. No network.
import { createHash } from "node:crypto";
import { writeFile } from "node:fs/promises";
const data = { ".private/uploads/a.txt": "hello file\n", ".private/uploads/b.txt": "second\n" };
const md5 = (s) => createHash("md5").update(s).digest("base64");
export class Storage {
  bucket() {
    return {
      getFiles: async () => {
        if (process.env.STUB_OBJECTS === "0") return [[]];
        return [Object.entries(data).map(([name, body]) => ({
          name,
          metadata: { size: String(Buffer.byteLength(body)), md5Hash: md5(body), contentType: "text/plain", metadata: { owner: "u1" } },
          download: async ({ destination }) => writeFile(destination, body),
        }))];
      },
    };
  }
}
