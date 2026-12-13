# Copying the data and files

Copy from the **production** database and the storage your **published** app uses. Replit keeps a separate development database for the workspace and Replit Agent; it is not your real data.

## 0. Decide whether to copy at all  🟡 Owner's decision

Count first (step 1). If production holds no real users or records, start fresh: create the schema with migrations and the app's default seed data. One real move did this: production held only a built-in starter admin account, the default text templates unchanged, anonymous trials that would expire anyway, and no stored files. Starting fresh was simpler and safer than importing a starter account.

## 1. Before numbers

From the Replit Database tool (or a read-only query in Replit's Shell against production):

```sql
select relname, n_live_tup from pg_stat_user_tables order by n_live_tup desc;
select count(*) from users;            -- adjust table names
select pg_size_pretty(pg_database_size(current_database()));
select extname, extversion from pg_extension;
```

Exact `count(*)` on the tables that matter; `n_live_tup` is an estimate.

## 2. Export the database

Replit's docs describe browsing and querying data, not a bulk export, so use a standard dump. Options, in order of preference:

1. From Replit's **Shell**, with the production database's connection string from its connection details in Replit's Database tool, run:
   ```bash
   pg_dump --format=custom --no-owner --no-privileges "$PROD_DATABASE_URL" -f app.dump
   ```
   Use a `pg_dump` at least as new as the server's major version. Type the URL into a shell variable, never into chat or a file in the repo.
2. If the production database can't be reached from the Shell, ask Replit support or use Replit's database tools to get a copy.

Move the dump straight to the xCloud server (or a private, encrypted location). Delete working copies when done.

## 3. Restore on staging

```bash
docker compose exec -T postgres pg_restore --no-owner --no-privileges --exit-on-error \
  -U "$POSTGRES_USER" -d "$POSTGRES_DB" < app.dump
```

On the native path (xCloud's managed PostgreSQL), stop the app first (`pm2 stop all` as the site user), empty the site's database, and restore inside the PostgreSQL container as the superuser **with the site's role**, so the tables stay owned by the app:

```bash
docker cp app.dump <postgresql container>:/tmp/app.dump
docker exec <postgresql container> pg_restore -U postgres --no-owner --no-privileges \
  --role=<site database role> --exit-on-error -d <site database> /tmp/app.dump </dev/null
docker exec <postgresql container> rm -f /tmp/app.dump
```

The container is `postgresql-*` in `docker ps`; the database and role names are `DB_DATABASE` and `DB_USERNAME` in the site's `.env`. Without `--role` the tables belong to `postgres` and the app gets "permission denied".

Then:
- If the app runs versioned migrations on start, make sure the restored schema matches the latest migration, or record it as the baseline. Never run `db:push` against the restored copy. With Drizzle, a database made by `db:push` has no `drizzle.__drizzle_migrations` table: generate migration `0000` from the schema as Replit ran it, and on start, when `users` exists but that table does not, insert one row for `0000` (its SQL file's sha256 and the journal's `when`) before calling the migrator. Only the newer migrations then run.
- Reset sequences if you copied rows with explicit ids.
- Recreate any extensions the source used.

## 4. Export the files

App Storage credentials only work inside Replit, so the export runs there. `${CLAUDE_PLUGIN_ROOT}/skills/migrate-replit/scripts/export-app-storage.mjs` lists every object in a bucket and downloads it with its path, size, checksum, content type and custom metadata into a folder plus `manifest.json`.

```bash
# In the Replit Shell of the same app
npm install --no-save @google-cloud/storage
node export-app-storage.mjs --bucket <BUCKET_ID> --out ./storage-export --dry-run   # list only
# --out must be a new or empty folder; the script refuses otherwise
node export-app-storage.mjs --bucket <BUCKET_ID> --out ./storage-export
tar czf storage-export.tgz storage-export
```

The bucket id is in App Storage → Settings. Check it is the bucket the published app uses. Copy the archive to the server, unpack it into an **empty** storage folder (same paths), make the files owned by the app's user (in the official Node image that is `node`, uid 1000, e.g. `docker compose exec -u root app chown -R node:node /data/files`), and check it:

```bash
node verify-manifest.mjs --manifest storage-export/manifest.json --dir /path/to/new/storage/root
```

`verify-manifest.mjs` also fails on files that are in the folder but not in the manifest, so leftovers from an earlier copy show up.

Keep any per-object metadata the app relies on for access rules (for example an owner or ACL policy in custom metadata). The manifest records it.

## 5. After numbers

Run the same queries on the new database and compare. Every difference needs a reason (for example, expired sessions you chose to leave). Check:
- users and how each signs in
- a sample of real records, opened in the app
- files: count and bytes per folder, and that a few real files open for their owner and are refused for others

## 6. The delta at cutover

Between the first export and the switch, Replit keeps taking writes: new rows, but also updates, deletions and overwritten files. Copying only what was created after `<EXPORT_TIME>` leaves edited records stale and brings deleted ones back, while row counts can still match.

So pause writes for the switch (a maintenance page, or turning off sign-ups and uploads) and take the real copy. The first export was the rehearsal. With the owner's yes, replace the rehearsal data rather than layering on top of it:

```bash
docker compose stop app                                   # nothing writes while the data is replaced
docker compose exec -T postgres dropdb -U "$POSTGRES_USER" --if-exists "$POSTGRES_DB"
docker compose exec -T postgres createdb -U "$POSTGRES_USER" "$POSTGRES_DB"
docker compose exec -T postgres pg_restore --no-owner --no-privileges --exit-on-error \
  -U "$POSTGRES_USER" -d "$POSTGRES_DB" < app-final.dump
```

Restoring over the rehearsal copy without that reset fails on existing tables (and `--exit-on-error` stops it part-way). `pg_restore --clean --if-exists` is the alternative when you can't drop the database.

For files, run a fresh export into a new folder (`--out ./storage-export-final`), move the old storage folder aside, unpack into an empty one, fix ownership and run `verify-manifest.mjs`. Overlaying the new export on the old files would keep files that were deleted since the rehearsal. Then start the app again. Compare counts and open a few records changed in the last days. For a large database where a full export is too slow for the pause, use a delta method that captures updates and deletions too (for example `updated_at` columns plus a deleted-ids list), and test it during the rehearsal.

Don't point traffic at a database that is missing recent writes.

## 7. Rolling back after real writes

Once xCloud has accepted real writes, Replit's copy is behind. Rolling back by DNS alone would hide those writes and split the data. Pause writes on xCloud, export its database and files, restore them into Replit's production database and storage with the same steps in reverse, then switch DNS back. Agree with the owner before cutover whether a late problem means rolling back this way or fixing forward on xCloud.

Never restore over the only copy of the data, and never run write queries against Replit's production database during the move.
