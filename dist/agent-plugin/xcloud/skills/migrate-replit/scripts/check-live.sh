#!/usr/bin/env bash
# check-live.sh: quick public checks for a moved app.
#
#   bash check-live.sh https://example.com [HEALTH_PATH] [READY_PATH]
#   defaults: /api/health and /api/readyz
#
# Fails when health or readiness is not JSON with 200, when an unknown /api path
# answers with the app's HTML page and 200 (which hides broken routes), when the
# homepage doesn't load, or when HTTPS isn't served. Read-only: GET requests only.
set -uo pipefail
base=${1:?Usage: check-live.sh https://your-domain [health-path] [ready-path]}
base=${base%/}
health=${2:-/api/health}
ready=${3:-/api/readyz}
fail=0
ok()  { printf 'PASS  %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT

fetch() { # fetch <url> -> sets code, ctype; body in $tmp
  local meta
  meta=$(curl -sS -L --max-time 20 -o "$tmp" -w '%{http_code} %{content_type}' "$1" 2>/dev/null) || meta="000 "
  code=${meta%% *}; ctype=${meta#* }
}

case "$base" in
  https://*) ok "uses HTTPS" ;;
  http://127.0.0.1*|http://localhost*)
    if [ "${CHECK_LIVE_ALLOW_HTTP:-0}" = 1 ]; then ok "local test address"; else bad "address is not https://"; fi ;;
  *) bad "address is not https://" ;;
esac

fetch "$base/"
if [ "$code" = 200 ] && grep -qi '<html' "$tmp"; then ok "homepage 200 with HTML"; else bad "homepage returned $code"; fi
if grep -qiE 'replit\.(app|dev)|repl\.co' "$tmp"; then bad "homepage still mentions a Replit address"; fi

for pair in "health:$health" "readiness:$ready"; do
  name=${pair%%:*}; path=${pair#*:}
  fetch "$base$path"
  if [ "$code" = 200 ] && printf '%s' "$ctype" | grep -qi json; then
    ok "$name $path is 200 JSON"
  elif printf '%s' "$ctype" | grep -qi html; then
    bad "$name $path answered with HTML ($code): the app's page, not a real check"
  else
    bad "$name $path returned $code ($ctype)"
  fi
done

probe="/api/__check_live_missing_$$"
fetch "$base$probe"
if [ "$code" = 000 ]; then
  bad "could not reach $base"
elif [ "$code" = 200 ] && printf '%s' "$ctype" | grep -qi html; then
  bad "unknown API path answers 200 with HTML: broken routes look healthy"
else
  ok "unknown API path answers $code"
fi

echo
if [ "$fail" = 0 ]; then echo "All checks passed for $base"; else echo "Some checks failed for $base"; fi
exit "$fail"
