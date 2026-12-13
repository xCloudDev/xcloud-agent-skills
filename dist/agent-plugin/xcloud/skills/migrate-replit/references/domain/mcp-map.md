# MCP map: which server does each step

Tool names change over time. List the server's tools (Replit) or run xCloud `search` with the job in plain words before relying on a name below. Never invent an xCloud operation id.

## Replit MCP (source, read-only during a move)

| Job | Tool (at time of writing) | Notes |
|---|---|---|
| Find the app | `search_apps` | By title, or pass the app's URL. Gives the `replId`. |
| Live URL and publish state | `get_publish_status` | `success`, `failed`, `in_progress` or `suspended`, and the URL it serves. A `failed` latest publish means production runs an older build. |
| Read the run setup | `list_app_files`, `read_app_file` | `.replit`, `replit.nix`, `package.json`, server code. Workspace files as they are now, not the published build. May wake the app's machine. |
| Ask about the code | `ask_question` | Replit Agent answers in plain language without changing the app. The question shows in the app's history. |
| Do not use during a move | `update_app_using_prompt`, `publish_app` | They change or republish the live app and replace your rollback. |

The Replit MCP doesn't read Secrets, the database or App Storage. Use the Replit dashboard for those (Secrets names, Database tool, App Storage), with the owner.

## xCloud MCP (target)

Always start with `search` (plain words), follow its `guidance` in order, then `execute`. Destructive operations return a preview first: show it to the owner, then repeat with `confirm: true` and the preview's fingerprint. `accepted: true` means started, not finished: poll the matching read.

| Job | Search for | Notes |
|---|---|---|
| Pick the server | "list servers" | `servers.index`, `servers.show`, `servers.monitoring`: free RAM and disk. |
| Check the repo | "analyse a git repository" | `git.detect`; no Replit type, Replit apps detect as Node. |
| Check the Compose port | "compose scan" | `git.compose-scan`. Never guess the port. |
| Create staging | "deploy docker compose app from git" or "deploy a Node app from GitHub" | `servers.sites.git.docker` or `servers.sites.git.auto`, dry run first. |
| Managed PostgreSQL (native path) | "install postgresql on a server" | `servers.postgresql.install` (poll `servers.postgresql.show` until `ready`), then create the site with `site_database_engine: postgresql`: xCloud makes the database and its own role and writes `DATABASE_URL` and `DB_*` into the site's `.env`. |
| Staging hostname | "suggest staging hostname" | `servers.staging-hostname.suggest` |
| Environment | "change a site's environment" | `env_file_content` at create; later `sites.deploy-config.update`. Saving restarts the site. |
| Allow another dot-path | "allowed dot paths docker" | `docker.allowed_dot_paths`; `/.well-known/` is always served. |
| Deploy / redeploy | "redeploy site from git" | `sites.git.deploy`, then `sites.status` and `sites.events.show`. |
| Failed deploy | "deploy diagnosis" | `sites.deploy-diagnosis`, then `sites.provision-retry` on the same site. |
| Domain and SSL | "change primary domain", "check dns" | `sites.domain.update`, `sites.dnsCheck`. Cloudflare integration writes DNS and SSL itself. |
| Push to deploy | "enable push to deploy" | `sites.git.update`, `sites.git.push-deploy-url.regenerate`. The GitHub webhook is a manual step. |
| Zero-downtime deploys | "release mode" | Release Mode; for a compose file: one web port, default deploy script, the site's own compose project name. |
| Docker backups | "docker app backups" | `sites.docker.backupSettings.update`, `sites.docker.backup`. Off-server destination. |
| Commands on the site | "run command on site" | `sites.commands.store` (destructive), or SSH. Owner's yes on shared servers. |

At the end of a run, call `report_friction` once per real problem the run had to work around.

## Manual steps (no MCP)

- Pasting secret values from Replit → Secrets into xCloud → Environment (the owner)
- Database dump and App Storage export from the Replit Shell
- Google Cloud OAuth client settings and new client secrets
- Payment and email webhook endpoints
- GitHub webhook for push-to-deploy, and merging pull requests when the agent can't
- DNS at a provider not connected to xCloud
