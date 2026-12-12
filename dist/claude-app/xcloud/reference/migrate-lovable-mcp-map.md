# MCP map: which server does each step

Tool names change over time. Before you rely on a name below, list the server's tools (Lovable) or run xCloud `search` with the job in plain words, and use what it returns. Never invent an xCloud operation id.

## Lovable MCP (source)

| Job | Tool (at time of writing) | Notes |
|---|---|---|
| Find the project | `list_projects`, `get_project` | Note the latest commit SHA and the connected GitHub repo. |
| Read app context | `get_project_knowledge`, `get_workspace_knowledge` | Often lists integrations and rules the code doesn't show. |
| Read code | `list_files`, `read_file`, `grep_files` | Grep for env names, `lovable`, `supabase.co`, `/lovable-uploads/`. |
| Check the database | `get_database_status` | Confirms the project has a Lovable Cloud database. |
| Inspect the database | `query_database` | SELECT only. It can also write to production: never run INSERT/UPDATE/DELETE/DDL here except the agreed cutover step. |
| See connected services | `list_connectors` | Shows integrations that may need repointing. |
| Pause Lovable's jobs at cutover | `query_database` | `UPDATE cron.job SET active = false ...` only with the owner's yes. Reversible. |

Useful read-only queries:

```sql
-- Row counts per table (estimate; run exact count(*) on the tables that matter)
select schemaname, relname, n_live_tup from pg_stat_user_tables order by n_live_tup desc;

-- Auth users and how they sign in
select count(*) from auth.users;
select provider, count(*) from auth.identities group by provider;

-- Storage
select bucket_id, count(*), sum((metadata->>'size')::bigint) as bytes from storage.objects group by bucket_id;

-- Row-level security, policies, grants
select tablename, rowsecurity from pg_tables where schemaname = 'public';
select schemaname, tablename, policyname from pg_policies order by 1,2,3;
select grantee, table_name, privilege_type from information_schema.role_table_grants where table_schema = 'public' order by 2,1;

-- Functions and extensions
select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public';
select extname, extversion from pg_extension;

-- Scheduled jobs
select jobid, jobname, schedule, active from cron.job;
```

If a query on `auth`, `storage` or `cron` is refused, note it and get those numbers from the export instead.

## xCloud MCP (target)

Always start with `search` (plain words), follow its `guidance` in order, then `execute`. Destructive operations return a preview first; show it to the owner, then repeat with confirm and the preview's fingerprint. `accepted: true` means started, not finished: poll the matching read.

| Job | Search for | Typical operations |
|---|---|---|
| Pick the server | "list servers" | `servers.index`, `servers.show`, `servers.monitoring` (free RAM, disk) |
| Check the repo | "analyse a git repository" | `git.detect` (recognises both Lovable templates), `git.compose-scan` |
| Create the backend site | "deploy docker compose app from git" | `servers.sites.git.docker` (dry run first) |
| Create the app site | "deploy a Lovable app from git" | `servers.sites.git.auto` (dry run first) |
| Plain Postgres | "install postgresql on a server" | `servers.postgresql.install`, then search "create a postgresql database" |
| Staging hostname | "suggest staging hostname" | `servers.staging-hostname.suggest` |
| Environment values | "change a site's environment" | `env_file_content` at create; later `sites.deploy-config` / `sites.deploy-config.update` (saving restarts the site; a front end needs a redeploy for `VITE_*`) |
| Allow another dot-path | "allowed dot paths docker" | `docker.allowed_dot_paths` in `sites.deploy-config.update` (`/.well-known/` is always allowed) |
| Deploy / redeploy | "redeploy site from git" | `sites.git.deploy`, then `sites.events.show` |
| Diagnose a failed deploy | "deploy diagnosis" | `sites.deploy-diagnosis`, `sites.provision-retry` |
| Domain and SSL | "change primary domain", "check dns" | `sites.domain.update`, `sites.dnsCheck`, `integrations.cloudflare.index` |
| Push to deploy | "enable push to deploy" | `sites.git.update`, `sites.git.push-deploy-url.regenerate` |
| Commands on the server | "run command on site" | `sites.commands.store` (destructive; owner's yes) or SSH |
| Backups | "docker site backups" | `sites.docker.backupSettings.update`, `sites.docker.backup` |

At the end of a run, call `report_friction` once per real problem the run had to work around.

## Manual steps (no MCP)

- Request and download Lovable's full database export (the link goes to the owner's email; exports are rate-limited).
- Bulk-copy storage files (script on the server reading the source bucket, or from the export).
- Secret values: re-issue at each provider; the owner saves them in xCloud.
- Google Cloud OAuth client, payment webhook endpoint, bot webhooks.
- GitHub webhook for push-to-deploy (GitHub may ask the owner to confirm access).
- DNS at a provider not connected to xCloud.
