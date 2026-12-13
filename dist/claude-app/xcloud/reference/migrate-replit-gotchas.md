# Common problems and how to avoid them

**Replit side**
- Production and development are separate databases. Replit Agent and the workspace use development. Copy production.
- Replit may not show which commit production runs, and a failed latest publish means production runs an older build. Compare the last successful publish date with the repo history.
- The Replit MCP reads workspace files, not the published build.
- `update_app_using_prompt` changes the app and `publish_app` republishes it. Neither belongs in a move.
- Secret values can't be copied by an agent. The owner pastes them from Replit → Secrets.
- App Storage credentials come from a helper that only runs inside Replit, so file export runs in the Replit Shell.
- Replit Auth signs users in with their Replit accounts and is supported on Replit's own addresses and custom domains of published Replit apps. Plan a replacement.
- Replit AI integrations work without your own key only on Replit.
- `REPLIT_DOMAINS` and `REPL_ID` don't exist on xCloud. Code that reads them fails quietly or builds wrong URLs. Replit's generated `server/replitAuth.ts` throws at import when `REPLIT_DOMAINS` is unset, so the app crashes on start even with another sign-in: move that check inside its setup function.
- Replit-generated apps often hard-code a starter admin account or seed password. Don't carry it across.
- Health routes in single-page apps often return the HTML page with 200 for every path.

**xCloud side**
- Saving a site's Environment restarts it. Saving during a deploy can make that deploy fail; redeploy after.
- Every deploy resets the site folder from Git. Settings live in Environment, never in an uploaded `.env`.
- With push-to-deploy on, check the site's events after a push to another branch: if it redeployed, make the deploy skip when the running commit already matches.
- xCloud's repo detection has no "Replit" app type; Replit apps are usually Node.
- `/.well-known/` is always served. Other dot-paths on a Docker site (for example `/.vite/`) must be listed in `docker.allowed_dot_paths`.
- xCloud's managed PostgreSQL isn't used for Compose apps; run Postgres in the Compose file.
- Node is set per server for native sites.
- Container-down alerts may not cover every Compose container. Monitor the site from outside.
- An agent may not be allowed to merge pull requests or add GitHub webhooks. Plan for the owner to do those two clicks.

**Cutover**
- A delta of only new rows misses updates, deletions and overwritten files. Take a final full copy during a write pause.
- After xCloud takes real writes, a DNS-only rollback hides them. Copy the data back first, or fix forward.

**Sign-in**
- Build OAuth callbacks from one explicit setting, never from request headers.
- A copied client secret can be stale. Google answers `invalid_client`; create a new secret.
- Keep the Replit redirect URI until Replit is retired, so a rollback still signs people in.
- Old sessions don't carry over; users sign in once more.
- Keep the user ids. A replacement sign-in that puts the same shape in the session as Replit Auth (`req.user.claims.sub` = the existing id) leaves every route unchanged. Do not let a visitor claim an existing account by typing its email: verify the email (a code or link), or have the owner set the first password.

**Database**
- `@neondatabase/serverless` needs a Neon endpoint. Use `pg` for Postgres on your server.
- Never `db:push` a database with data. Versioned migrations, run on start under a lock.
- Match the Postgres major version (16 on Replit at the time of writing) for a clean restore.
- Reset sequences after copying rows with ids.
