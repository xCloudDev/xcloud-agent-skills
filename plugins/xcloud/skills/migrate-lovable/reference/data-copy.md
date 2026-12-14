# Copying the data

1. **Before numbers:** run the read-only queries in mcp-map.md through Lovable's SQL tool and save the results.
2. **Export:** ask Lovable for the full database export. The download link goes to the owner's email, and a new export may only be allowed about a day later, so plan the final sync around it. Download it straight to the server.
3. **Restore into the new database** over SSH on the server (xCloud has no dump-import tool for Docker sites; run the client inside the database container with `docker exec -i`):
   ```bash
   pg_restore --no-owner --no-privileges --exit-on-error -d "$TARGET_URL" export.dump   # or psql -f for a SQL export
   ```
   Use a Postgres client at least as new as the source major version. Skip `supabase_*`-owned internals the self-hosted image already creates.
4. **Grants:** if the restore logged errors about a role that doesn't exist, the grants for `anon`, `authenticated` and `service_role` were dropped. Re-apply the standard Supabase grants, then compare with the source and tighten the tables and functions that were stricter on Lovable. Save the fix and a verify query in your import script so the final sync repeats it.
5. **Auth:** copy `auth.users` and `auth.identities` (and MFA tables if used), then upsert `profiles` (a signup trigger already made a row for each user). Passwords keep working: the bcrypt hashes are portable. Sessions and refresh tokens don't: users sign in once more after cutover.
6. **Storage:** copy bucket definitions and `storage.objects`, then the files themselves with the same bucket/path keys. Verify count and total bytes per bucket. Leave rebuildable caches behind.
7. **Sequences:** after inserts, reset sequences to `max(id)`.
8. **Scheduled jobs:** recreate them, paused, pointing at the new URLs.
9. **After numbers:** same queries on the new database. Every count must match, or the difference must be explained (for example, logs you chose to leave).
10. **Final copy at cutover:** pause writes, take a final full export and file copy during the pause, and restore it over the staged copy (files into an empty folder), then compare counts and a sample of recently changed records. Rows created since the first export are not enough: updates and deletions would be lost. Lovable allows about one export a day, so book the final one for the switch.
    - **Self-hosted Supabase: don't drop the database.** Supabase's start-up scripts created its internal schemas and functions (`auth`, `storage`, `auth.uid()` and others) that step 3 skips and your RLS policies use; an empty new database doesn't have them, so a restore that passed on staging can fail at cutover. Pick one:
      - **Data only** (when the app's schema hasn't changed since the first export): empty the app's data (the `public` tables, `auth.users` and `auth.identities`, `storage.objects`, then `storage.buckets`), then restore the data alone into the schema you kept: `pg_restore --data-only --disable-triggers` for the same tables. Include `storage.buckets`, because `storage.objects` points at it: emptying and reloading it brings over buckets added, changed or deleted since staging. Run it as a superuser role (on self-hosted Supabase, `supabase_admin`). `--disable-triggers` stops the signup trigger from making duplicate `profiles` rows. Repeating the full restore from step 3 would stop on objects that already exist and leave the tables empty during the write pause.
      - **Fresh start:** reset the Supabase site to a fresh database volume so its start-up scripts run again, then repeat the whole import from step 3, grants included. Use this when the schema changed, and rehearse it on staging first.
    - **Plain Postgres:** drop and recreate the database, then restore.

Never run a restore against the live Lovable database or the only copy of the data.
