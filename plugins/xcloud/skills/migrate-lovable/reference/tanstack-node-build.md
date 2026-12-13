# Lovable TanStack Start: build a Node server for xCloud

Lovable's TanStack Start template builds through `@lovable.dev/vite-tanstack-config`.
Before 2.6.0 that build writes a Cloudflare Worker, which Node cannot run, and
`git.detect` warns "This Lovable project does not build a Nitro Node server".
From 2.6.0 the config runs Nitro, and `NITRO_PRESET=node-server` writes
`.output/server/index.mjs`, a Node server that listens on `PORT`.

Tested on a real Lovable project (config 1.5.1, TanStack Start 1.167, Supabase)
moved to an xCloud lab server.

## On the migration branch

1. In `package.json`:
   - `@lovable.dev/vite-tanstack-config` → the current 2.x (`^2.31.0` was tested).
   - Add `nitro` at **exactly** the version that config's peer range names
     (`npm view @lovable.dev/vite-tanstack-config peerDependencies`; for 2.31.0
     it is `3.0.260603-beta`). npm matches a prerelease range only on the same
     version, so a newer `nitro` release does not satisfy it.
   - Remove `@cloudflare/vite-plugin`; delete `wrangler.jsonc`.
2. **Keep the TanStack versions the app was built with.** A newer config pulls
   newer `@tanstack/router-plugin` and `start-plugin-core`; mixed versions build
   but break server functions at runtime (`...inputValidator is not a function`).
   Read every `@tanstack/*` start and router package from Lovable's lockfile
   (`bun.lock`), then set the direct dependencies to those exact versions and
   list all of them under `"overrides"` with the same versions.
3. Install with npm and commit `package-lock.json` (delete `bun.lock`): xCloud
   installs with npm unless it detected another package manager, and a
   deploy-key repository is never inspected. The install must pass with plain
   `npm install`, without `--legacy-peer-deps`.
4. Stop tracking `.env`; the xCloud site environment holds the Supabase values.

## Prove it on the server first

As a non-root user in a scratch folder on the target server:

```bash
npm install --no-audit --no-fund
printf 'NODE_ENV=production\n' > .env          # xCloud writes this too
NITRO_PRESET=node-server npm run build
PORT=3999 node .output/server/index.mjs &      # then: curl -I http://127.0.0.1:3999/
```

## The xCloud site

`servers.sites.git.auto` with `site_type: lovable`, `serving_mode: ssr`,
build `NITRO_PRESET=node-server npm run build`, start
`node .output/server/index.mjs`, and the `SUPABASE_*` and `VITE_SUPABASE_*`
values in `env_file_content`. Change a command later with
`sites.deploy-config.update`, then `sites.git.deploy` (or
`sites.provision-retry` after a failed first deploy).

**Check:** sign in as a copied user in a browser, see that user's rows, and
save one change.
