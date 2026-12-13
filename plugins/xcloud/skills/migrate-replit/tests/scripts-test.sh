#!/usr/bin/env bash
# Tests for the skill's scripts. Needs bash, node 18+ and curl. No network beyond 127.0.0.1.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
scripts="$here/../scripts"
pass=0; fail=0
t() { if "$@"; then pass=$((pass+1)); else echo "not ok: $*"; fail=$((fail+1)); fi; }
has() { grep -q -- "$2" <<<"$1"; }

# replit-scan.sh
out=$(bash "$scripts/replit-scan.sh" "$here/fixtures/replit-app"); code=$?
t [ "$code" = 0 ]
for want in "Replit run config files" "App Storage through the Replit sidecar" "Addresses built from Replit domains" \
            "Replit Auth" "Replit-set variables" "Replit Key-Value Database" "Neon serverless driver" \
            "Schema push instead of migrations" "Replit build and dev plugins"; do
  t has "$out" "$want"
done
bash "$scripts/replit-scan.sh" --strict "$here/fixtures/replit-app" >/dev/null; t [ "$?" = 1 ]
out=$(bash "$scripts/replit-scan.sh" --strict "$here/fixtures/clean-app"); code=$?
t [ "$code" = 0 ]; t has "$out" "No Replit-only pieces found."
bash "$scripts/replit-scan.sh" "$here/does-not-exist" >/dev/null 2>&1; t [ "$?" = 2 ]

# replit-scan.sh never prints values, with rg or grep
scan_tmp=$(mktemp -d)
cp -r "$here/fixtures/replit-app/." "$scan_tmp/"
printf 'REPLIT_DB_URL=https://example.invalid/fake-secret-token\nPRIVATE_OBJECT_DIR=/bucket-fake-secret-dir\n' > "$scan_tmp/.env"
for use_grep in 0 1; do
  out=$(SCAN_USE_GREP=$use_grep bash "$scripts/replit-scan.sh" "$scan_tmp")
  t has "$out" ".env:1:REPLIT_DB_URL"
  t has "$out" "Replit Auth"
  if grep -q "fake-secret" <<<"$out"; then echo "not ok: value printed (grep=$use_grep)"; fail=$((fail+1)); else pass=$((pass+1)); fi
done
rm -rf "$scan_tmp"

# verify-manifest.mjs
tmp=$(mktemp -d); trap 'rm -rf "$tmp"; kill $(jobs -p) 2>/dev/null' EXIT
node -e '
const fs=require("fs"),c=require("crypto"),p=require("path");
const root=process.argv[1], out=process.argv[2]; const objects=[];
const walk=d=>{for(const e of fs.readdirSync(d,{withFileTypes:true})){const f=p.join(d,e.name); if(e.isDirectory()) walk(f); else { const b=fs.readFileSync(f); objects.push({name:p.relative(root,f),size:b.length,md5:c.createHash("md5").update(b).digest("base64")}); }}};
walk(root); fs.writeFileSync(out, JSON.stringify({objects}));' "$here/fixtures/storage" "$tmp/manifest.json"
cp -r "$here/fixtures/storage" "$tmp/copy"
node "$scripts/verify-manifest.mjs" --manifest "$tmp/manifest.json" --dir "$tmp/copy" >/dev/null; t [ "$?" = 0 ]
printf 'changed\n' > "$tmp/copy/.private/uploads/b.txt"
rm "$tmp/copy/.private/uploads/a.txt"
out=$(node "$scripts/verify-manifest.mjs" --manifest "$tmp/manifest.json" --dir "$tmp/copy"); code=$?
t [ "$code" = 1 ]; t has "$out" "MISSING  .private/uploads/a.txt"; t has "$out" "DIFFERS  .private/uploads/b.txt"

# export-app-storage.mjs with a stub storage client (empty bucket, then two objects)
exp=$(mktemp -d)
mkdir -p "$exp/node_modules/@google-cloud/storage"
cp "$here/storage-stub.mjs" "$exp/node_modules/@google-cloud/storage/index.mjs"
printf '{"name":"@google-cloud/storage","type":"module","exports":"./index.mjs"}' > "$exp/node_modules/@google-cloud/storage/package.json"
cp "$scripts/export-app-storage.mjs" "$exp/"
(cd "$exp" && STUB_OBJECTS=0 node export-app-storage.mjs --bucket b --out ./empty >/dev/null); t [ "$?" = 0 ]
t grep -q '"objects": \[\]' "$exp/empty/manifest.json"
(cd "$exp" && node export-app-storage.mjs --bucket b --out ./full >/dev/null); t [ "$?" = 0 ]
node "$scripts/verify-manifest.mjs" --manifest "$exp/full/manifest.json" --dir "$exp/full/objects" >/dev/null; t [ "$?" = 0 ]
t grep -q '"owner": "u1"' "$exp/full/manifest.json"
(cd "$exp" && STUB_OBJECTS=0 node export-app-storage.mjs --bucket b --out ./full >/dev/null 2>&1); t [ "$?" = 2 ]
node "$scripts/verify-manifest.mjs" --manifest "$exp/empty/manifest.json" --dir "$exp/full/objects" >/dev/null; t [ "$?" = 1 ]
node "$scripts/verify-manifest.mjs" --manifest "$exp/empty/manifest.json" --dir "$exp/full/objects" --allow-extra >/dev/null; t [ "$?" = 0 ]
rm -rf "$exp"

# check-live.sh against a local server
port=$((20000 + RANDOM % 20000))
MODE=good PORT=$port node "$here/server.mjs" & sleep 1
out=$(CHECK_LIVE_ALLOW_HTTP=1 bash "$scripts/check-live.sh" "http://127.0.0.1:$port"); code=$?
t [ "$code" = 0 ]; t has "$out" "PASS  health /api/health is 200 JSON"
kill %1 2>/dev/null; wait 2>/dev/null
port2=$((port + 1))
MODE=spa PORT=$port2 node "$here/server.mjs" & sleep 1
out=$(CHECK_LIVE_ALLOW_HTTP=1 bash "$scripts/check-live.sh" "http://127.0.0.1:$port2"); code=$?
t [ "$code" = 1 ]; t has "$out" "answered with HTML"; t has "$out" "unknown API path answers 200 with HTML"
out=$(bash "$scripts/check-live.sh" "http://127.0.0.1:$port2"); t has "$out" "FAIL  address is not https://"

echo "passed: $pass, failed: $fail"
[ "$fail" = 0 ]
