---
name: migrate-lovable
description: Move a live app built with Lovable (its front end plus its Lovable Cloud / Supabase backend) onto the customer's own xCloud server with the database, users' logins, stored files, secrets, sign-in, email and scheduled jobs, staged first and switched over with a one-step rollback. Uses the Lovable MCP to read the old app and the xCloud MCP to build the new one. Use when the user wants to migrate, move, leave, export or self-host a Lovable app or a Lovable Cloud / Supabase backend. NOT a plain first deploy of a repository with no live data to keep (see deploy), NOT buying a server (see servers).
---

# xCloud Migrate Lovable

> **Packaged REST boundary:** `xcloud.sh` enforces GET-only requests with no body and has no write override. Non-GET examples below describe upstream API operations, not executable commands for this fallback. For mutations, use the corresponding connected xCloud MCP tool only after the required concrete user approval and server confirmation. If that tool/confirmation is unavailable, stop and direct the user to the dashboard; do not bypass this boundary with direct curl, SDKs, alternate scripts or by editing the wrapper. Configure REST credentials with read-only scopes.


Owns moving a **running Lovable app and its data** to xCloud without losing
users. Written from real migrations by M Asif Rahman
([original skill](https://github.com/Asif2BD/Lovable-to-xCloud-Skill), MIT).
Read the shared layer first for auth, conventions, and the MCP rules:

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
**Response format**): open with `☁️ **xCloud · Migrate Lovable** — <app>`, give
the trimmed result, and close with a `_via xCloud/migrate-lovable_` line.
Narrate each call with `xCloud` as the actor (`☁️ xCloud is checking the
server…`). On the **first** xcloud reply in a conversation, lead with the
startup banner, once.

## Sub-resources (load on demand)

| Sub-resource | Reference file |
|---|---|
| Lovable MCP tools, read-only inventory queries, the xCloud operations per phase, manual steps | `references/domain/mcp-map.md` |
| Self-hosted Supabase or plain Postgres: what each keeps and costs | `references/domain/database-paths.md` |
| Export, restore, grants, users, files, sequences, jobs, final copy | `references/domain/data-copy.md` |
| TanStack Start template: build a Node server instead of a Cloudflare Worker | `references/domain/tanstack-node-build.md` |
| The DNS switch and rollback | `references/domain/cutover-checklist.md` |
| What breaks on the Lovable side, the xCloud side and in the database | `references/domain/gotchas.md` |

## What moves

A Lovable app has two parts: the **front end** (Vite + React, kept in a GitHub
repository that Lovable syncs with) and the **backend**, Lovable Cloud, which
is a Supabase project: Postgres, users and their logins, file storage,
row-level security (RLS), and sometimes edge functions and `pg_cron` jobs.
Moving means both parts, plus every outside service that points at Lovable
(payments, Google sign-in, email, webhooks, the domain).

The live site stays on Lovable until the DNS switch, and the untouched Lovable
project is the rollback.

## Before you start

- **Lovable MCP** connected (the Lovable connector, signed in with the owner's
  Lovable account) and **xCloud MCP** connected at `https://app.xcloud.host/mcp`
  with Read & write. Without the Lovable MCP, every phase can still be done by
  hand; each step says what to look at.
- A Lovable project with its GitHub repository connected.
- An xCloud server on Nginx. For a small app plus its own Supabase, 8 GB RAM
  and 40 GB free disk are comfortable: check with `servers.show` /
  `servers.monitoring` before Phase 3.
- Access to the domain's DNS (easiest when Cloudflare is connected to xCloud).
- The owner's accounts at the outside services (payments, Google Cloud, email).

On MCP, call the search tool once with the job in plain words ("move a Lovable
app with its Supabase database to xCloud") and follow its guidance and notes:
they are current for the account and win over this file.

## Ground rules

1. **Live stays on Lovable until cutover.** Build and test on staging
   addresses only.
2. **Keep the Lovable project untouched** for about two weeks after cutover.
3. **Lovable syncs with the repository's default branch.** Do migration code
   changes on a separate branch and do not merge them into the default branch
   while Lovable is the rollback.
4. **Ask the owner first** for: the DNS switch, deleting anything, anything
   billable (a new server, a mailbox), rewriting git history, commands on a
   server other sites share, and any write through the Lovable MCP.
5. **Lovable's SQL tool runs on the live database and accepts writes.** Send it
   `SELECT` only, except the one agreed cutover step (pausing its jobs).
6. **Never put secrets in chat, commits, issues or logs.** They go into the
   site's environment in xCloud.
7. **Done means live and tested on the real domain**: sign-in, email,
   payments, and the site still up after one more deploy.

## Phase 1: Take stock

With the Lovable MCP (files, project knowledge, read-only SQL from
`references/domain/mcp-map.md`) and the xCloud MCP (the server):

- **Code:** repository, default branch, template (`git.detect` tells the
  standard static template from the TanStack Start one), Node version.
- **Database:** every table with its row count; mark real data and what can
  be rebuilt (logs and caches are often most of the size).
- **Users:** how many, and how they sign in (password, magic link, Google…).
- **Files:** storage buckets, file count, total size.
- **Edge functions** and **`cron.job`** entries.
- **Secrets:** the names the code reads (`import.meta.env`, `Deno.env`,
  `process.env`) against the names set in Lovable. Lovable never shows values.
- **Outside services** that point at Lovable: payment webhooks, Google
  sign-in, email sender, bots, AI-connector (MCP/OAuth) logins, other apps or
  scripts that read this database.
- **Domain:** DNS host, current records, Lovable's verification records.
- **Server:** free memory and disk.

**Check:** a written list with counts (users, rows, files, jobs, secrets) and
every service to repoint, saved as `MIGRATION.md` on the migration branch, no
secret values.

## Phase 2: Choose the database setup (owner decides)

| | Self-hosted Supabase | Plain Postgres |
|---|---|---|
| Users keep passwords and Google logins | Yes, copied as they are | Only if you port them |
| Code changes | Small | Large (sign-in, files, data access move server-side) |
| Public address for the database API | Yes, `db.<domain>` | No, private on the server |
| Good for | Apps with real users, RLS, Supabase sign-in or storage | Small or new apps with few users |

If real users sign in today, choose self-hosted Supabase. Details:
`references/domain/database-paths.md`.

## Phase 3: The new backend, on staging

**Self-hosted Supabase:** an xCloud Git **Docker Compose** site from a
repository holding the owner's compose file, based on Supabase's official
self-hosting files, with only the services the app uses.

1. `git.compose-scan` on that repository, then `servers.sites.git.docker` with
   `dry_run: true`, the owner's yes, and the real create (see the `deploy` skill
   for the create, poll and verify loop).
2. Put it on `db.<domain>` (the browser calls it, and Google's sign-in screen
   shows this address). A staging hostname from
   `servers.staging-hostname.suggest` is fine until Phase 6.
3. Secrets and auth settings go in the site's environment
   (`env_file_content` at create, later `sites.deploy-config.update`). Saving
   them restarts the site.
4. Use the key style the app already has (Lovable-era apps use the classic
   `anon` and `service_role` JWT keys), signed with a new JWT secret.
5. Keep Studio (the admin dashboard) off the public internet.

xCloud also has a one-click Supabase. Its Environment tab sets the site URL,
redirect URLs and SMTP, but its auth service reads no Google-provider or
OAuth-server settings, and a domain change rewrites its site URL. If the app
uses Google sign-in or is an AI connector, use the compose site.

**Plain Postgres:** xCloud's managed PostgreSQL on the server
(`servers.postgresql.install`, then a database for the app), linked to
the app site, or a Postgres service in the app's own compose file. Private to
the server either way.

**Check:** the backend answers on its staging address.

## Phase 4: The front end, on staging

1. On the migration branch: remove Lovable-only packages (`lovable-tagger`,
   the editor error reporter), read the Supabase URL and keys from the
   environment, stop tracking `.env`, and keep the Lovable build working.
2. **TanStack Start template:** `git.detect` warns "does not build a Nitro
   Node server" when `@lovable.dev/vite-tanstack-config` is older than 2.6.0:
   that build makes a Cloudflare Worker. Apply the recipe in
   `references/domain/tanstack-node-build.md` on the migration branch and prove the
   build on the server before you create the site.
3. Create the site the way the `deploy` skill does: `git.detect` →
   `servers.sites.git.auto` with `dry_run: true` → the owner's yes → create,
   on a staging hostname, from the migration branch. xCloud recognises Lovable
   repositories: the standard template builds a static site from `dist/`; the
   TanStack Start template runs as a Node server. Read every `warnings[]`
   entry. A private repository reached through a deploy key is **not
   inspected**: pass `site_type: lovable`, `serving_mode` and the build and
   start commands yourself, and expect npm as the package manager.
4. To change the install, build or start command later, use
   `sites.deploy-config.update`. `sites.git.update` does not change them.
5. **`VITE_*` values are built into the JavaScript.** Put them in
   `env_file_content` before the first build; after changing one, redeploy
   (`sites.git.deploy`), or the old value keeps serving.
6. When the front end and Supabase share a server, point the server-side
   `SUPABASE_URL` at `http://127.0.0.1:<kong port>` (the Supabase site's
   `.supabase-kong-http-port`) and keep `VITE_SUPABASE_URL` on the public
   address: server-side auth checks then never depend on DNS or the
   certificate.
7. `/.well-known/...` is always served. Any other dot-path the app needs on a
   Docker site (for example `/.vite/`) must be listed in
   `docker.allowed_dot_paths` (`sites.deploy-config.update`).

**Check:** the staging app loads and talks to the staging backend: sign in as
a real (copied) user and see that user's rows, then save one change.

## Phase 5: Copy the data

Full steps: `references/domain/data-copy.md`. In short: record "before" counts with
read-only SQL; request Lovable's database export (emailed to the owner,
about one a day); restore without owners and privileges; **put the grants
back**; copy users and identities, files, sequences; recreate jobs paused;
compare every count.

xCloud has no import tool for a Postgres dump into a Docker site: restores and
file copies run on the server over SSH (the `sites` skill → SSH), for example
`docker exec -i <db container> pg_restore …`.

**Check:** counts match, an existing user signs in on staging with their old
password, and real records and images show.

## Phase 6: Keys, sign-in and email

- **Keys:** Lovable will not show values. Re-issue them at each provider (new
  payment key and webhook, new bot token…) and save them in the environment.
  Add keys the code reads that were never set.
- **Google sign-in:** an OAuth client with redirect URI
  `https://db.<domain>/auth/v1/callback` and origin `https://<domain>`; in the
  Supabase auth settings, site URL `https://<domain>` plus the staging address
  as an allowed redirect.
- **Email:** an SMTP service for sign-up and reset emails from the domain,
  with its SPF and DKIM records, and the email templates copied over.
  (the `billing` skill covers xCloud Mail Delivery.)
- **AI-connector login (if the app is one):** turn on Supabase's OAuth server
  and check `/.well-known` answers.

**Check on staging, end to end:** sign-up email reaches a real inbox; email
and Google sign-in; password reset; the main feature; uploads and images; a
test payment; webhooks; one run of each job.

## Phase 7: Switch over (owner decides)

Checklist: `references/domain/cutover-checklist.md`.

1. Write down every current DNS record: that is the rollback.
2. Pause writes and take a **final full** database export and file copy during
   the pause (Lovable allows about one export a day, so plan it), replace the
   staged data with it, and compare counts again. Copying only rows created
   since the first export misses updates and deletions.
3. Move the app domain and `www` to the xCloud sites (`sites.domain.update`;
   with Cloudflare connected, xCloud writes the records and certificate), then
   `sites.dnsCheck` / `servers.dns.check` and the SSL check (the `ssl` skill).
4. Repoint payment webhooks, Google redirect URLs and bot webhooks.
5. With the owner's yes, pause Lovable's jobs (`UPDATE cron.job SET active =
   false …` through the Lovable MCP; reversible) and turn the new ones on.
   Never both.
6. Test the live domain like staging.

Users sign in once more (their sessions were issued by Lovable); AI-connector
users reconnect once. **Rollback:** restore the DNS records and turn Lovable's
jobs back on.

## Phase 8: After the switch

- **Push-to-deploy** from the default branch once Lovable is retired
  (`sites.git.update`; see the `deploy` skill). On older xCloud releases a push
  to any branch redeployed the configured branch: check the site's events
  after a feature-branch push.
- **Backups:** turn on Docker backups for the Supabase site (the `sites` skill →
  Docker backups). They copy the containers' volumes, including the database,
  with the app stopped briefly. They are file copies, so also keep a nightly
  `pg_dump` with a copy off the server.
- **Restarts:** `restart: unless-stopped`, health checks and short
  `depends_on` chains on every container, so a backup or security-update
  reboot does not leave a service stopped.
- **Zero-downtime deploys:** Release Mode where the site supports it.
- **Monitoring:** uptime checks on the app and the database API.

## Phase 9: Remove Lovable (owner decides, after about two weeks)

Merge the migration branch and deploy from it; remove Lovable references and
move files out of `/lovable-uploads/`; make sure nothing still reads the old
database; turn off Lovable's GitHub sync; delete its DNS verification records;
archive the Lovable project.

## Troubleshooting

| Problem | Likely cause | Fix |
|---|---|---|
| Tables empty or "permission denied" after restore | Restore dropped grants for a missing role | Re-apply Supabase's standard grants, then match the source |
| Lists stop at 1000 items | PostgREST returns at most 1000 rows | Page through results, or raise the limit |
| Google `redirect_uri_mismatch` | Redirect URI missing | Add `https://db.<domain>/auth/v1/callback` |
| Google screen shows a strange address | Backend on a temporary hostname | Move it to `db.<domain>` |
| A dot-path such as `/.vite/` refused on a Docker site | Only `/.well-known/` is allowed by default | Add it to `docker.allowed_dot_paths` |
| Front end still calls the old Supabase | `VITE_*` value changed without a rebuild | Redeploy the front end |
| Sign-up email never arrives | SMTP unset or SPF/DKIM missing | Set SMTP, add the records, check spam |
| A service is down after a backup or reboot | Container did not restart | `restart: unless-stopped`, health checks, short `depends_on` |
| Changes appear in the Lovable project | Lovable syncs from the default branch | Keep migration work on its branch |
| A job ran twice | Lovable's and the new job both active | Pause one side |

More: `references/domain/gotchas.md`.

## Guardrails

- Never run a restore against the live Lovable database or the only copy of
  the data.
- Never delete the Lovable project, its DNS verification records or its data
  before Phase 9 and the owner's yes.
- Never call a phase done from a `deployed` status alone; check the page.
- At the end of the run, call `report_friction` once per real problem the run
  had to work around.

_via xCloud/migrate-lovable_
