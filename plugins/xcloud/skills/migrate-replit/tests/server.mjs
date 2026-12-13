// Tiny local server for check-live tests. MODE=good serves JSON checks; MODE=spa answers HTML everywhere.
import http from "node:http";
const mode = process.env.MODE || "good";
const html = "<!doctype html><html><body>app</body></html>";
http.createServer((req, res) => {
  if (mode === "good" && req.url.startsWith("/api/")) {
    const known = req.url === "/api/health" || req.url === "/api/readyz";
    res.writeHead(known ? 200 : 404, { "content-type": "application/json" });
    return res.end(JSON.stringify(known ? { status: "ok" } : { error: "not found" }));
  }
  res.writeHead(200, { "content-type": "text/html" });
  res.end(html);
}).listen(Number(process.env.PORT), "127.0.0.1");
