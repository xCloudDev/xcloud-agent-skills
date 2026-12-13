---
name: migrate-replit
description: Move a live app built on Replit (its code, Postgres database, App Storage files, Secrets, Replit sign-in and scheduled jobs) onto the customer's own xCloud server without losing data, staged first and switched over with a rollback plan. Uses the Replit MCP to read the old app (read-only) and the xCloud MCP to build the new one, with scripts that find Replit-only code, export and verify App Storage files, and check the live site. Use when the user wants to migrate, move, leave, export or self-host a Replit app, or deploy a Replit project's repository with its data. NOT a plain first deploy of a repository with no live data to keep (see deploy), NOT buying a server (see servers).
---

# xCloud Migrate Replit

> **Packaged REST boundary:** `xcloud.sh` enforces GET-only requests with no body and has no write override. Non-GET examples below describe upstream API operations, not executable commands for this fallback. For mutations, use the corresponding connected xCloud MCP tool only after the required concrete user approval and server confirmation. If that tool/confirmation is unavailable, stop and direct the user to the dashboard; do not bypass this boundary with direct curl, SDKs, alternate scripts or by editing the wrapper. Configure REST credentials with read-only scopes.


Owns moving a **running Replit app and its data** to xCloud without losing
users. Written from a real move of a production app (November 2026) by M Asif Rahman
([original skill](https://github.com/Asif2BD/Replit-to-xCloud-Migration-Skill),
MIT). Read the shared layer first for auth, conventions, and the MCP rules:

- `references/shared/auth.md`
- `references/shared/conventions.md` — including **Proactive mode**
- `references/shared/mcp.md` — this skill needs the **xCloud MCP**
  with Read & write access; the REST fallback can only read

Resolve the absolute directory that contains this `SKILL.md` before running
shell commands. Do not resolve scripts from the user's current working directory:

```bash
SKILL_ROOT="/absolute/path/to/this/skill"
XC="$SKILL_ROOT/scripts/xcloud.sh"
```

Scopes: `read:servers` + `read:sites` to look, `write:servers` to create the
sites, `write:sites` for environment, deploy settings, redeploys and domains.

## Response format

Brand every user-facing reply (see `references/shared/conventions.md` →
**Response format**): open with `☁️ **xCloud · Migrate Replit** — <app>`, give
the trimmed result, and close with a `_via xCloud/migrate-replit_` line.
Narrate each call with `xCloud` as the actor (`☁️ xCloud is checking the
server…`). On the **first** xcloud reply in a conversation, lead with the
startup banner, once.

## Sub-resources and scripts (load on demand)

| Sub-resource | Reference file |
|---|---|
| Inventory checklist | `references/domain/inventory.md` |
| Every Replit-only piece and its replacement | `references/domain/replit-replacements.md` |
| Docker Compose or native Node, with Dockerfile and Compose templates | `references/domain/setup-paths.md` |
| Database dump and restore, App Storage export, final copy, reverse copy | `references/domain/data-copy.md` |
| The DNS switch and both rollbacks | `references/domain/cutover-checklist.md` |
| Push-to-deploy, zero-downtime deploys, reboots, backups, clean-up | `references/domain/after-cutover.md` |
| Replit MCP tools, the xCloud operations per step, manual steps | `references/domain/mcp-map.md` |
| What breaks on the Replit side, the xCloud side, at cutover, in sign-in and the database | `references/domain/gotchas.md` |

| Script (`$SKILL_ROOT/scripts/`) | Where it runs | What it does |
|---|---|---|
| `replit-scan.sh [--strict] <repo>` | Any machine with the code | Lists every Replit-only piece (file and line, never values); `--strict` fails while any remain, so use it in CI only after the Replit fallback is removed (Phase 9) |
| `export-app-storage.mjs --bucket <id> --out <new dir> [--dry-run]` | The Replit Shell of the same app | Copies every App Storage object with a manifest (size, md5, metadata); read-only on the bucket |
| `verify-manifest.mjs --manifest <file> --dir <storage root>` | The xCloud server | Checks the new storage against that manifest |
| `check-live.sh https://<address> [health] [ready]` | Anywhere | HTTPS, homepage, JSON health and readiness, and that unknown API paths do not answer with the app's page |

## What moves

A published Replit app usually has: the code (in the workspace and, ideally,
GitHub); a run setup in `.replit` and `replit.nix` (modules, build and run
commands, ports, deployment type); a PostgreSQL database (development and
production are **separate**, and only production holds real data); App Storage
files, reached through a helper that exists only inside Replit; Secrets; and
Replit-only services (Replit sign-in, Replit's AI integrations, `REPLIT_*`
variables such as `REPLIT_DOMAINS`, Scheduled deployments).

The live site stays on Replit until the DNS switch, and the untouched,
still-published Replit app is the rollback.

## Before you start

- **The code in GitHub** (Replit → Git pane). xCloud deploys from Git.
- **Replit MCP** connected (the Replit connector, signed in with the owner's
  Replit account) and **xCloud MCP** connected at `https://app.xcloud.host/mcp`
  with Read & write. Without them, every phase can still be done by hand.
- An xCloud server on Nginx. A small Node app with its own Postgres in Docker
  starts comfortably at 4 GB RAM and 20 GB free disk; PDF, image or AI work
  needs more. Check with `servers.show` / `servers.monitoring`.
- Access to the domain's DNS (easiest when Cloudflare is connected to xCloud).
- The owner's accounts at the outside services (payments, Google Cloud, email).

On MCP, call the search tool once with the job in plain words ("move a Replit
app with its Postgres database to xCloud") and follow its guidance and notes:
they are current for the account and win over this file.

## Ground rules

1. **Live stays on Replit until cutover.** Build and test on staging only.
2. **Keep the Replit app untouched** as the rollback: do not republish it,
   change its Secrets, or delete its database or files during the move.
3. **The Replit MCP can change and republish the app** (`update_app_using_prompt`,
   `publish_app`). Never call either during a move: a republish replaces the
   rollback. It reads **workspace** files, which are not proof of what
   production runs.
4. **Code changes go on a branch**, one pull request per change, keeping the
   code runnable on Replit where possible so a rollback still builds.
5. **Ask the owner first** for: the DNS switch, copying real customer data,
   deleting anything, anything billable, and commands on a server other sites
   share.
6. **Never put secrets in chat, commits, issues or logs.** The owner pastes
   them from Replit → Secrets into the site's environment in xCloud.
7. **Done means live and tested on the real domain**: sign-in, files,
   payments, email, and the site back by itself after a redeploy and a reboot.

## Phase 1: Take stock

Checklist: `references/domain/inventory.md`.

- **Live build:** `get_publish_status` (Replit MCP) for the live URL and the
  last publish result. A failed latest publish means production runs older
  code than the workspace; compare the last successful publish date with the
  repository history.
- **Run setup:** `.replit` and `replit.nix`: modules (e.g. `nodejs-20`,
  `postgresql-16`), the `[deployment]` build and run commands, deployment
  type, `[[ports]]`.
- **Database** (production): engine, driver, size, tables and row counts.
- **Files:** App Storage buckets, folders, file count, total size.
- **Secrets:** names in Replit's Secrets tool against the names the code
  reads. Names only.
- **Replit-only code:** run `replit-scan.sh` on the repository. Each finding is
  work for Phase 3.
- **Scheduled work, outside services** that call or redirect to the Replit
  address, and the exact DNS record that points at Replit today (the
  rollback value).
- **Server:** free memory and disk; `git.detect` on the repository (xCloud has
  no Replit app type; Replit apps detect as Node).

**Check:** a written inventory, saved as `MIGRATION.md` on the migration branch
with no secret values. Counting first can turn a data migration into a fresh
start: in one real move, production held almost nothing.

## Phase 2: Choose the setup (owner decides)

| | Docker Compose site (app + Postgres) | Native Node site + the server's PostgreSQL |
|---|---|---|
| Runs | Your Dockerfile and compose file, Postgres as a private service | xCloud builds and runs the Node app; the database is the server's managed PostgreSQL |
| Fits | System packages (PDF, image, OCR tools), several processes, a pinned runtime | Plain Node apps with nothing beyond `npm install` |
| Create with | `git.compose-scan`, then `servers.sites.git.docker` | `servers.postgresql.install`, then `servers.sites.git.auto` with `site_database_engine: postgresql` (a database of its own, `DATABASE_URL` in the site's `.env`) |
| Backups | Docker backups: volumes (the database included), compose file, `.env`; the app stops briefly | Site backups include the PostgreSQL database |
| Zero-downtime deploys | Release Mode for a compose file with one web port (the `deploy` skill) | Release Mode for Node sites |
| Node version | Pinned in the Dockerfile | One default per server, shared by its Node sites |

If the app needs anything beyond `npm install`, use Docker Compose. Details and
templates: `references/domain/setup-paths.md`.

## Phase 3: Replace the Replit-only pieces

Full list: `references/domain/replit-replacements.md`. On a branch, with CI. The
scanner still lists code you kept for the Replit fallback (it cannot tell
guarded code from unguarded code): check that each remaining finding runs only
when its setting says Replit. Turn on `--strict` once the fallback is removed.


- **App Storage:** the code gets credentials from Replit's local helper at
  `127.0.0.1:1106`, which does not exist elsewhere. Use storage you own (a
  Docker volume, or an S3-compatible bucket with its own key), keeping object
  paths and access checks.
- **Addresses:** build OAuth callbacks from one explicit setting (for example
  `PUBLIC_URL`), never from `REPLIT_DOMAINS` or request headers.
- **Replit Auth** works only on Replit addresses: plan a replacement (Google,
  email or a provider) and map existing users by email.
- **Database driver:** replace `@neondatabase/serverless` with `pg` for a
  database on the server, selectable so Replit still runs.
- **Schema:** versioned migrations on start instead of `db:push`.
- **Build and run:** move the `.replit` commands into a Dockerfile or xCloud's
  build settings; bind to `0.0.0.0` and read `PORT`; drop `@replit/vite-plugin-*`
  from the production build.
- **Replit AI integrations:** your own provider keys.
- **Health:** a JSON liveness route and a readiness route that checks the
  database. Single-page apps answer every path with HTML and 200.
- **Hard-coded admins or seed passwords:** remove them.

**Check:** the app builds and passes its tests with no Replit environment,
against a throwaway Postgres.

## Phase 4: Put the app on staging

1. Create the site the way the `deploy` skill does: `git.detect` →
   (`git.compose-scan` for Compose) → create with `dry_run: true` → the owner's
   yes → create, on a staging hostname (`servers.staging-hostname.suggest`),
   from the migration branch. Leave push-to-deploy off on staging.
2. Staging gets **its own fresh secrets**: new session keys, a **test-mode**
   payment key, and no email keys, so staging cannot charge or email anyone.
3. Settings go in the site's environment: `env_file_content` at create, later
   `sites.deploy-config.update`. Every deploy resets the site folder from Git,
   so never upload a `.env` by hand. Saving the environment restarts the site;
   do not save while a deploy runs.
4. On a Docker site, Postgres stays on a private network with no published
   port. `/.well-known/` is always served; any other dot-path the app needs
   goes in `docker.allowed_dot_paths`.

**Check:** `check-live.sh https://<staging address>` passes, the homepage
loads its scripts, and the database is not reachable from outside the server.

## Phase 5: Copy the data (owner decides)

Full steps: `references/domain/data-copy.md`.

1. Record "before" numbers from the **production** database.
2. Decide what is worth copying: with no real users or records, a fresh
   database with the app's seed data is safer.
3. `pg_dump` (custom format) the production database from Replit's Shell;
   keep the dump encrypted, never in the repository or chat.
4. Restore on the server over SSH (the `sites` skill → SSH): xCloud has no
   dump-import tool, so run `pg_restore --no-owner --no-privileges` inside the
   database container (`docker compose exec -T postgres …`) or against the
   managed PostgreSQL.
5. Export App Storage with `export-app-storage.mjs` in the Replit Shell (the
   only place its credentials work), copy the files to the new storage with
   the same paths, and check them with `verify-manifest.mjs`.
6. Compare row counts, users, sign-in links, files and a sample of real
   records.

**Check:** numbers match, an existing user signs in on staging, and private
files open only for their owners.

## Phase 6: Keys, sign-in and email

- **Keys:** the agent cannot read secret values. The owner opens Replit →
  Secrets and the site's environment in xCloud side by side and pastes each
  value; use placeholders such as `PASTE_GOOGLE_CLIENT_SECRET` so they know
  which lines to replace.
- **Prove each key works.** Google answers `invalid_client` when a copied
  client secret is stale: create a new one in Google Cloud.
- **Google sign-in:** add the new callback and the staging callback to the
  OAuth client; keep the Replit one until Replit is retired, so a rollback
  still signs people in.
- **Payments:** test mode on staging; the live webhook moves at cutover.
- **Email:** off on staging; on in production with the sending domain's
  records. (the `billing` skill covers xCloud Mail Delivery.)
- **Logs:** sign-in and payment errors must never log keys or tokens.

**Check on staging, end to end:** each sign-in method, the main feature,
uploads and downloads, another user and logged-out visitors refused, a test
payment, webhooks, one run of each scheduled job.

## Phase 7: Switch over (owner decides)

Checklist: `references/domain/cutover-checklist.md`.

1. Create the production site from the default branch once the migration
   pull requests are merged (or point the staging site at it and the real
   domain), with production secrets.
2. Write down the DNS record that points at Replit; add it as a note on the
   record itself.
3. With data: pause writes on Replit, take a **final full** database and file
   export during the pause, replace the rehearsal copies with them, and
   compare counts and recently changed records. A delta of new rows misses
   updates, deletions and overwritten files.
4. Move the domain and `www` (`sites.domain.update`; with Cloudflare connected,
   xCloud writes the records and certificate), then `sites.dnsCheck` and the
   SSL check (the `ssl` skill).
5. Repoint OAuth, payment and email webhooks. Turn the new scheduled jobs on
   (site or server cron) and Replit's off. Never both.
6. Test the live domain like staging, with test accounts that delete
   themselves afterwards.

Users sign in once more after the switch.

**Rollback before xCloud takes real writes:** point the DNS record back and
turn Replit's jobs back on. **After real writes:** a DNS change alone would
hide them; pause writes on xCloud, copy its data back to Replit, then switch,
or fix forward. Agree which before the switch.

## Phase 8: After the switch

Details: `references/domain/after-cutover.md`.

- **Push-to-deploy** from the default branch (`sites.git.update`, then the
  owner adds the webhook in GitHub); prove it with a real merge. If the site's
  events show deploys for pushes to other branches, make the deploy skip when
  the running commit already matches.
- **Zero-downtime deploys:** Release Mode (the `deploy` skill). For a compose
  file it needs one web port, the default deploy script and the site's own
  compose project name, and it is turned on after the site exists. Keep
  migrations backward-compatible: old and new run together for a few seconds.
- **Reboots:** `restart: unless-stopped`, health checks, short `depends_on`
  chains; then reboot (with the owner's yes on a shared server) and time the
  site's return.
- **Backups:** Docker backups for a Compose site
  (`sites.docker.backupSettings.update`) or site backups for a native one,
  with an off-server destination; test one restore.
- **Monitoring** from outside, plus the readiness route. Delete staging when
  production is proven.

## Phase 9: Retire Replit (owner decides, after about two weeks)

Confirm nothing still calls the Replit address; remove its OAuth redirect URI
and webhook endpoints; keep a final copy of the Replit database and files;
unpublish the Replit app, and delete its database and storage only when sure;
remove Replit-only code in a last pull request.

## Troubleshooting

| Problem | Likely cause | Fix |
|---|---|---|
| Uploads or downloads fail with a credential or connection error | Code still calls Replit's storage helper | Replace the storage adapter |
| Google sends users back to `*.replit.app` | Callback built from `REPLIT_DOMAINS` or headers | Explicit `PUBLIC_URL`; add the new redirect URI |
| Google `invalid_client` | Client secret does not match | New client secret, pasted into the environment |
| Health returns 200 but the app is broken | Single-page app serves HTML for every path | JSON health and readiness routes |
| Database connection hangs on start | Neon WebSocket driver against a normal Postgres | Use `pg` |
| Tables missing on production | `db:push` instead of migrations | Versioned migrations; record the existing schema as the baseline |
| A deploy failed right when a key was saved | Saving the environment restarted the site mid-build | Redeploy; do not save during a deploy |
| Site down after a reboot | A container was not started again | `restart: unless-stopped`, health checks |
| AI features stop working | Replit AI integrations need Replit | Your own provider keys |
| Users cannot sign in at all | The app used Replit Auth | Replace sign-in, map users by email |

More: `references/domain/gotchas.md`.

## Guardrails

- Never call `update_app_using_prompt` or `publish_app` during a move.
- Never copy the development database as if it were production.
- Never call a phase done from a `deployed` status alone; check the page.
- At the end of the run, call `report_friction` once per real problem the run
  had to work around.

_via xCloud/migrate-replit_
