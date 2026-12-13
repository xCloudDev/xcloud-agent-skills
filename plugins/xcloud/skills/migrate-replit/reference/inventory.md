# Phase 1 inventory checklist

Write the answers into `MIGRATION.md` on your migration branch. Names and counts only: no secret values, connection strings, customer data or signed URLs.

## Live build
- [ ] Live URL and custom domain (`get_publish_status` on the Replit MCP, or Replit → Publishing)
- [ ] Status of the latest publish. If it failed, production runs an older build.
- [ ] Date of the last successful publish, and the repo commit that most likely matches it. Replit may not show the live commit.
- [ ] Deployment type: Autoscale, Reserved VM, Static or Scheduled

## Run setup (`.replit`, `replit.nix`)
- [ ] `modules` (language and version, e.g. `nodejs-20`, `postgresql-16`)
- [ ] `[deployment]` `build` and `run` commands
- [ ] `[[ports]]`: internal `localPort` (often 5000) and `externalPort`
- [ ] `[env]` values set in the file (not secret, but still needed)
- [ ] Nix packages the app relies on (system tools such as image, PDF or OCR libraries)

## Code
- [ ] Framework and build (e.g. Express + Vite, Next.js, Flask)
- [ ] Output of `${CLAUDE_PLUGIN_ROOT}/skills/migrate-replit/scripts/replit-scan.sh` (every Replit-only piece)
- [ ] How the schema is managed: versioned migrations, or `db:push`
- [ ] Health routes: do they return JSON, or the app's HTML page?
- [ ] Tests and CI, if any

## Database (production, not development)
- [ ] Engine and driver (Replit PostgreSQL; driver `pg`, `postgres`, `@neondatabase/serverless`...)
- [ ] Size and table count
- [ ] Row counts for the tables that matter: users, accounts, orders, documents, subscriptions
- [ ] Extensions in use (`select extname from pg_extension;`)
- [ ] Point-in-time restore or backups on? For how long?
- [ ] Is the data worth copying? Real users, real records, or only seed and test rows?

## Files (App Storage / Object Storage)
- [ ] Buckets and their folders (e.g. `public/`, `.private/`)
- [ ] Number of files and total size per folder
- [ ] How the database refers to files (object paths, URLs, signed URLs)
- [ ] Any access rules stored with the files (metadata such as an owner or ACL policy)

## Secrets and settings
- [ ] Every name in Replit → Secrets
- [ ] Every name the code reads (`process.env.`, `os.environ`, `import.meta.env`)
- [ ] Names the code reads that Secrets doesn't have, and the reverse
- [ ] Which keys are test-mode and which are live (ask the owner; don't reveal values)

## Sign-in
- [ ] Methods: Replit Auth, Google, email and password, magic link, other
- [ ] OAuth clients and their redirect URIs (which project or console they live in)
- [ ] Where sessions are stored (a `sessions` table, memory, cookies)

## Outside services pointing at Replit
- [ ] Payment webhooks (endpoint URL and events)
- [ ] Email provider webhooks and sending domain
- [ ] Bots, integrations, other apps calling `<REPLIT_URL>`
- [ ] Replit AI integrations or connectors used without your own key

## Scheduled work
- [ ] Scheduled deployments
- [ ] In-app timers and queues
- [ ] Outside schedulers that call the app

## Domain and server
- [ ] DNS host and the exact record pointing at Replit (`<OLD_DNS>`)
- [ ] Any Replit verification records
- [ ] xCloud server: free RAM, free disk, a free port, Docker installed or not
