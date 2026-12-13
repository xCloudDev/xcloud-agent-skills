# Replit-only pieces and what replaces them

Run `${CLAUDE_PLUGIN_ROOT}/skills/migrate-replit/scripts/replit-scan.sh <repo>` to find these in your code. Make each change on a branch with its own issue and pull request. Where you can, keep the Replit path working behind a setting, so the same code still runs on Replit during the rollback window.

| Replit piece | How to spot it | Replace with |
|---|---|---|
| App Storage through the sidecar | `127.0.0.1:1106`, `@replit/object-storage`, `replit-object-storage`, `PRIVATE_OBJECT_DIR`, `PUBLIC_OBJECT_SEARCH_PATHS`, `REPLIT_DEFAULT_BUCKET_ID` | Private storage you own (see below) |
| OAuth callback from Replit domains | `REPLIT_DOMAINS`, `REPLIT_DEV_DOMAIN`, `*.replit.app`, `*.replit.dev` | One explicit setting, e.g. `PUBLIC_URL` |
| Replit Auth | `ISSUER_URL`, `replit.com/oidc`, `REPL_ID` used as a client id, `openid-client` with Replit | Your own sign-in, users mapped by email |
| Neon serverless driver | `@neondatabase/serverless`, `neonConfig.webSocketConstructor` | `pg` (node-postgres) or `postgres` for a server database |
| Schema push | `drizzle-kit push`, `db:push`, `prisma db push` | Versioned migrations run on start |
| Replit Key-Value Database | `REPLIT_DB_URL`, `@replit/database`, `replit.db` | A table in Postgres, or Redis |
| Run config | `.replit` `[deployment]`, `replit.nix`, `[[ports]]` | Dockerfile + `docker-compose.yml`, or xCloud build settings |
| Dev-only build plugins | `@replit/vite-plugin-cartographer`, `@replit/vite-plugin-runtime-error-modal`, `@replit/vite-plugin-*` | Load them only when `REPL_ID` is set, or remove |
| Replit AI integrations | AI calls with no key of your own, Replit-managed base URLs | Your own provider keys |
| Replit-set variables | `REPL_ID`, `REPL_SLUG`, `REPL_OWNER`, `REPLIT_*` | Your own settings with clear names |
| Scheduled deployments | Replit → Publishing → Scheduled | xCloud cron (site or server) or an in-app scheduler with a single runner |

## File storage

Replit's App Storage runs on Google Cloud Storage, and Replit apps get credentials from a local helper that only exists inside Replit. Off Replit, pick one:

1. **A private Docker volume** on the xCloud server (simplest for small apps). Write files under a directory only the app user can read (`0700` directory, `0600` files), write atomically, and keep any per-file access rules next to the file (for example as a small metadata file). Back up the volume off the server.
2. **An S3-compatible bucket** (Cloudflare R2, Backblaze B2, AWS S3...). Private bucket, a key scoped to that bucket, signed URLs for downloads.
3. **Your own Google Cloud Storage bucket** with a service account key. Closest to Replit's model, so the least code changes if the code already uses the GCS client.

Whichever you pick:
- Use the **same object paths**, so database rows that refer to files still work.
- Carry over the **access checks**: who may read each file. Test that another user and a logged-out visitor are refused.
- Don't make anything public that was private on Replit.
- Direct browser uploads to signed URLs may not have an equivalent on a local volume; route uploads through the app.

One real move used option 1: a `local` storage provider selected by an environment setting, with the original GCS-style path layout and access metadata kept, and Replit's sidecar still the default when the setting is unset.

## Sign-in addresses

Code generated on Replit often builds the OAuth callback from `REPLIT_DOMAINS` or from the request's host header. Off Replit, neither is right: `REPLIT_DOMAINS` doesn't exist, and trusting forwarded headers lets anyone steer the callback.

- Add one setting, e.g. `PUBLIC_URL=https://<APP_DOMAIN>`, and build callbacks from it.
- Add the new callback to the OAuth client before the switch. Leave the Replit one in place until Replit is retired.

## Replit Auth

With Replit Auth, users sign in with their Replit account. Replit's docs list support for Replit dev addresses, `replit.app` and custom domains of published Replit apps, and say manual implementation is not supported. So plan for it to stop working on xCloud.

- Choose the replacement: Google sign-in, email codes or magic links, passkeys, or a provider such as Clerk (Replit publishes a guide for moving from Replit Auth to Clerk).
- Existing user rows and their ids stay as they are. Match returning users by verified email on their first new sign-in.
- Tell users before the switch that they'll sign in a new way.

## Database driver

`@neondatabase/serverless` talks to Postgres over WebSockets. A Postgres on your server speaks the normal protocol, so use `pg`. Choose the driver from a setting (e.g. `DATABASE_DRIVER=postgres`) and keep Neon as the default until Replit is retired. Set short connection and query timeouts, and log pool errors without the connection string.

## Schema changes

`drizzle-kit push` compares the code with the live database and changes it on the spot. That's fine in a sandbox and risky on production.

- Generate versioned SQL migrations (`drizzle-kit generate`) and review them in pull requests.
- Run pending migrations on start, under a database lock, before the app serves requests. Stop the start if one fails.
- For a database created by `push` before migrations existed, record its schema as the baseline on first start instead of running DDL.
- Add a CI check that fails when the schema changes without a migration.
- During zero-downtime deploys the old version still runs while the new one migrates, so keep migrations additive (no renames or drops in the same release).

## Health and readiness

- `GET /api/health`: JSON, 200 while the process runs.
- `GET /api/readyz`: JSON, 200 only when the database answers and required tables exist (and, with local storage, the storage folder is writable); 503 otherwise.
- Make sure unknown `/api/*` paths return 404 JSON, not the app's HTML page. Many Replit apps send HTML with status 200 for every path, which hides failures from every check.
