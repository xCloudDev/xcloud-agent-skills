# Database paths

## A. Self-hosted Supabase (recommended when the app has real users)

What you keep: users' passwords and Google identities, row-level security, storage URLs and policies, the Supabase client code, and OAuth/MCP connector login.

How to run it:
- One xCloud Git Docker Compose site (`servers.sites.git.docker`) from a repository holding your own compose file, based on Supabase's official `docker/` self-hosting files.
- Its own subdomain on the app's domain, e.g. `db.example.com`, because the browser calls it directly.
- Services: db, auth, rest, realtime (only if used), storage, imgproxy (only if used), meta, kong gateway, studio (locked down). Skip edge-runtime when there are no edge functions; skip analytics/vector to save memory.
- Same key style as the app expects (classic JWT `anon` and `service_role` keys for Lovable-era apps), generated from your own JWT secret.
- Auth settings in the site environment (`env_file_content`, then `sites.deploy-config.update`): `SITE_URL`, `ADDITIONAL_REDIRECT_URLS`, SMTP, Google provider, OAuth server if needed.
- PostgREST returns at most 1000 rows per request by default. Pages that load "everything" must page through results.

xCloud's one-click Supabase: its Environment tab sets `SITE_URL`, redirect URLs and SMTP, but its auth service has no Google-provider or OAuth-server settings and its compose file can't be edited. Fine for email sign-in only; otherwise use the compose site. If you delete one, first move anything stored with it (keys or files kept in its folder are lost with it).

## B. Plain Postgres

What you gain: one simpler site, no public database address, fewer containers.

What it costs: you replace Supabase auth, storage and client-side data access with server routes. Existing users can't keep their logins unless you port `auth.users.encrypted_password` (bcrypt) and `auth.identities` into your own auth. Good for small or new apps. With few users, a fresh sign-in system (for example Google, emailed codes and passkeys, no passwords) can be simpler than porting old logins.

How to run it:
- xCloud's managed PostgreSQL on the server (`servers.postgresql.install`, then a database for the app, linked to the app site), or Postgres as a service in the app's compose file. Private network only.
- Migrations run on app start, in order, idempotent.
- Test the data layer against a real Postgres in CI, not mocks.

## Choosing

Pick A if any of these is true: more than a handful of users sign in, the app uses RLS for security, the browser calls Supabase directly, or the app is an OAuth/MCP provider. Otherwise B is simpler to run long term.
