# Common problems and how to avoid them

**Lovable side**
- Lovable syncs with the repo's default branch. Migration changes merged there flow back into the Lovable project (and edits there flow into the repo). Keep them on a branch until Lovable is retired, then disconnect the sync.
- Secret values can't be read back from Lovable. Re-issue them; some names the code reads were never set at all.
- Database exports are emailed to the owner and rate-limited.
- Lovable's SQL tool (MCP) runs on production and accepts writes. SELECT only.
- Lovable's domain-verification DNS records are needed for rollback; delete them only when Lovable is retired.
- Other apps, bots or agents may still read the Lovable database. Find them before shutting it down.
- Code and images may reference `/lovable-uploads/`, `*.supabase.co`, the Lovable preview URL or Lovable packages. Grep the code and the built output.

**xCloud side**
- The one-click Supabase reads no Google-provider or OAuth-server settings, and its compose file can't be edited. Use your own compose file as a Docker site when the app needs either. Edit its environment in the dashboard, not over SSH: the copy in the site folder is for display only.
- Saving a site's environment restarts the site. A front end's `VITE_*` values change only after a redeploy.
- `/.well-known/` is always served. Other dot-paths on a Docker site (for example `/.vite/`) must be listed in `docker.allowed_dot_paths`.
- On older xCloud releases, a push to any branch redeployed the configured branch once push-to-deploy was on. Check the site's events after a feature-branch push.
- A private repository added through a deploy key is not inspected: xCloud cannot detect the template or the package manager, so it installs with npm. Commit a `package-lock.json` that installs cleanly with `npm install`, and pass `site_type`, `serving_mode` and the commands.
- `sites.git.update` changes the branch, push-to-deploy and scripts, not the install, build or start command. Use `sites.deploy-config.update` for those.
- xCloud writes `NODE_ENV=production` into a Node site's `.env`. Vite prints a warning about it and still builds for production.
- A Node or Docker site's repository can't be changed after a repo rename; GitHub redirects the old name meanwhile. Rename only after Phase 9, or plan a new site.
- Docker backups copy volumes (the database included) with the app stopped briefly. They are file copies, so keep a nightly `pg_dump` off the server too.
- Nightly backups and automatic security-update reboots restart containers. A long `depends_on` chain can leave the last service stopped; a short proxy restart can trigger a container-down alert that clears itself. Use `restart: unless-stopped`, health checks and short dependency chains.
- Keep secrets and keys with the app's own site, not with a site you may delete.

**Database**
- `pg_restore` errors about missing roles silently drop API grants. Re-apply and compare.
- PostgREST caps responses (1000 rows by default). Page through big lists.
- Old sessions don't carry over; users and AI connector users sign in once more.
- Reset sequences after copying rows.
- The app's `on_auth_user_created` trigger creates a profile row when you copy a user. Copy `profiles` after the users with an upsert (`on conflict (id) do update`), or the copy fails on duplicate keys.
- `docker exec -i` reads standard input. In a script that is itself sent on standard input (an SSH heredoc, a remote runner), give every `docker exec` that needs no input `</dev/null`, or it swallows the rest of the script.
