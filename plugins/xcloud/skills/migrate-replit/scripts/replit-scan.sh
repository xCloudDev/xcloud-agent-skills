#!/usr/bin/env bash
# replit-scan.sh: list the Replit-only pieces in a code repository before a move to xCloud.
#
#   bash replit-scan.sh [REPO_DIR]        report, exit 0
#   bash replit-scan.sh --strict REPO     exit 1 if anything is found (for CI once the Replit fallback is removed)
#
# Read-only. Prints file:line for each finding, grouped by what it needs (see
# references/replit-replacements.md). Prints only the matched name or address, never the
# rest of the line, so values in .env files or config never reach the report.
set -uo pipefail

strict=0
if [ "${1:-}" = "--strict" ]; then strict=1; shift; fi
repo=${1:-.}
[ -d "$repo" ] || { echo "Not a directory: $repo" >&2; exit 2; }
cd "$repo" || exit 2

if [ "${SCAN_USE_GREP:-0}" != 1 ] && command -v rg >/dev/null 2>&1; then
  search() { rg --no-heading --line-number --only-matching --color never --hidden \
    --glob '!.git' --glob '!node_modules' --glob '!dist' --glob '!build' --glob '!.next' \
    --glob '!*.lock' --glob '!package-lock.json' --glob '!pnpm-lock.yaml' --glob '!yarn.lock' \
    --glob '!replit-scan.sh' -e "$1" . 2>/dev/null; }
else
  search() { grep -rInoE --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=dist \
    --exclude-dir=build --exclude-dir=.next --exclude='*.lock' --exclude=package-lock.json \
    --exclude=pnpm-lock.yaml --exclude=yarn.lock --exclude=replit-scan.sh -e "$1" . 2>/dev/null; }
fi

total=0
check() { # check <title> <fix> <regex>
  local out
  out=$(search "$3" | sed 's#^\./##' | sort -u | head -n 40)
  if [ -n "$out" ]; then
    local n; n=$(printf '%s\n' "$out" | wc -l | tr -d ' ')
    total=$((total + n))
    printf '\n## %s (%s)\n   Fix: %s\n' "$1" "$n" "$2"
    printf '%s\n' "$out" | cut -c1-200 | sed 's/^/   /'
  fi
}

echo "# Replit-only pieces in $(pwd)"

files=""
for f in .replit replit.nix .replit.nix replit.md; do [ -e "$f" ] && files="$files $f"; done
if [ -n "$files" ]; then
  printf '\n## Replit run config files\n   Fix: move build/run/ports into a Dockerfile or xCloud build settings; keep the files until Replit is retired.\n'
  for f in $files; do printf '   %s\n' "$f"; done
  total=$((total + 1))
fi

check "App Storage through the Replit sidecar" \
  "private storage you own (volume, S3-compatible or your own GCS bucket); keep object paths and access checks" \
  '127\.0\.0\.1:1106|@replit/object-storage|replit[-_]object[-_]storage|PRIVATE_OBJECT_DIR|PUBLIC_OBJECT_SEARCH_PATHS|REPLIT_DEFAULT_BUCKET_ID'

check "Addresses built from Replit domains" \
  "one explicit setting such as PUBLIC_URL; add the new OAuth redirect URI" \
  'REPLIT_DOMAINS|REPLIT_DEV_DOMAIN|\.replit\.app|\.replit\.dev|\.repl\.co'

check "Replit Auth" \
  "your own sign-in (Google, email, passkeys or a provider such as Clerk); map users by email" \
  'replit\.com/oidc|ISSUER_URL|replitAuth|REPLIT_AUTH|@replit/repl-auth|X-Replit-User'

check "Replit-set variables" \
  "your own clearly named settings" \
  'REPL_ID|REPL_SLUG|REPL_OWNER|REPLIT_DEPLOYMENT|REPLIT_ENVIRONMENT|REPLIT_CONNECTORS_HOSTNAME|REPL_IDENTITY|WEB_REPL_RENEWAL'

check "Replit Key-Value Database" \
  "a Postgres table or Redis" \
  'REPLIT_DB_URL|@replit/database|from replit import db|replit\.db'

check "Neon serverless driver" \
  "pg (node-postgres) for a database on your server; keep Neon selectable until Replit is retired" \
  '@neondatabase/serverless|neonConfig|drizzle-orm/neon'

check "Schema push instead of migrations" \
  "versioned migrations run on start; never push a database with data" \
  'drizzle-kit push|db:push|prisma db push'

check "Replit build and dev plugins" \
  "load only when REPL_ID is set, or remove from the production build" \
  '@replit/vite-plugin|@replit/[a-z-]+'

check "Replit AI integrations" \
  "your own provider keys" \
  'AI_INTEGRATIONS_|modelfarm|replit\.com/ai|REPLIT_AI'

echo
if [ "$total" -eq 0 ]; then
  echo "No Replit-only pieces found."
  exit 0
fi
echo "Findings: $total. Details: references/replit-replacements.md"
[ "$strict" = 1 ] && exit 1
exit 0
