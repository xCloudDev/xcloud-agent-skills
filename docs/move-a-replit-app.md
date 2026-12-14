# Move a Replit app to xCloud

An app built on Replit, usually by Replit Agent, is a Node.js app: Express serves the API and the React client that Vite builds, with Drizzle on PostgreSQL. It runs on an xCloud server as a Node.js site, but a few parts of it work only on Replit. This page shows how to change each one, with the code before and after.

When you add the repository with **Deploy via Git** (or the **Replit** card in the app catalog), xCloud finds these parts and lists the fixes your app needs under **Before your Replit app runs here**. Each one links to its section below.

> **Let an AI agent do it.** The [`xcloud:migrate-replit`](../plugins/xcloud/skills/migrate-replit/SKILL.md) skill makes these changes in your code on a branch, moves your database and App Storage files, and switches the domain with a rollback plan. It works with Claude Code and other agents that load skills; see the [installation guide](SKILLS-GUIDE.md).

The examples use the files Replit Agent writes (`server/index.ts`, `server/db.ts`, `server/replitAuth.ts`, `server/objectStorage.ts`). Your file names can differ.

- [Replace Replit Auth](#replace-replit-auth)
- [Move files out of Replit App Storage](#move-files-out-of-replit-app-storage)
- [Switch the Neon driver to pg](#switch-the-neon-driver-to-pg)
- [Use versioned Drizzle migrations](#use-versioned-drizzle-migrations)
- [Listen on the port xCloud sets](#listen-on-the-port-xcloud-sets)
- [Replace settings only Replit sets](#replace-settings-only-replit-sets)

## Replace Replit Auth

Replit Auth signs users in with their Replit account, and it works only on Replit. Replit Agent's `server/replitAuth.ts` also stops the app at start when `REPLIT_DOMAINS` is not set, and only Replit sets it.

The code already uses `openid-client`, so the smallest change is to point it at another OpenID Connect provider (Google, Microsoft, Auth0, Clerk and others), with your own client and one callback address.

Before (`server/replitAuth.ts`):

```ts
if (!process.env.REPLIT_DOMAINS) {
  throw new Error("Environment variable REPLIT_DOMAINS not provided");
}

const getOidcConfig = memoize(
  async () => client.discovery(
    new URL(process.env.ISSUER_URL ?? "https://replit.com/oidc"),
    process.env.REPL_ID!,
  ),
  { maxAge: 3600 * 1000 },
);

// in setupAuth():
for (const domain of process.env.REPLIT_DOMAINS!.split(",")) {
  const strategy = new Strategy(
    {
      name: `replitauth:${domain}`,
      config,
      scope: "openid email profile offline_access",
      callbackURL: `https://${domain}/api/callback`,
    },
    verify,
  );
  passport.use(strategy);
}
```

After:

```ts
const getOidcConfig = memoize(
  async () => client.discovery(
    new URL(process.env.OIDC_ISSUER_URL!),   // for example https://accounts.google.com
    process.env.OIDC_CLIENT_ID!,
    process.env.OIDC_CLIENT_SECRET!,
  ),
  { maxAge: 3600 * 1000 },
);

// in setupAuth():
const strategy = new Strategy(
  {
    name: "oidc",
    config,
    scope: "openid email profile",
    callbackURL: `${process.env.PUBLIC_URL}/api/callback`,
  },
  verify,
);
passport.use(strategy);
```

Then:

1. In the `/api/login`, `/api/callback` and `/api/logout` routes, use the strategy name `"oidc"` instead of `` `replitauth:${req.hostname}` ``.
2. Register `https://<your domain>/api/callback` as the redirect address in your provider's console.
3. In xCloud, open the site's **Environment** and set `OIDC_ISSUER_URL`, `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET` and `PUBLIC_URL` (`https://<your domain>`).
4. Keep your users. A new provider gives each user a new id (`claims.sub`). In `verify`, find the existing user by verified email and keep their id in the session, so every route that reads `req.user.claims.sub` still works. Never let a visitor claim an account by typing an email that is not verified.
5. Tell your users before the switch that they will sign in a new way.

## Move files out of Replit App Storage

Replit App Storage is a Google Cloud Storage bucket. Replit apps get its keys from a helper at `127.0.0.1:1106` that runs only inside Replit, so the same code cannot reach the bucket on another server.

The smallest change keeps the Google Cloud Storage client and gives it a bucket and key of your own.

Before (`server/objectStorage.ts`):

```ts
const REPLIT_SIDECAR_ENDPOINT = "http://127.0.0.1:1106";

export const objectStorageClient = new Storage({
  credentials: {
    audience: "replit",
    subject_token_type: "access_token",
    token_url: `${REPLIT_SIDECAR_ENDPOINT}/token`,
    type: "external_account",
    credential_source: {
      url: `${REPLIT_SIDECAR_ENDPOINT}/credential`,
      format: { type: "json", subject_token_field_name: "access_token" },
    },
    universe_domain: "googleapis.com",
  },
  projectId: "",
});
```

After:

```ts
export const objectStorageClient = new Storage({
  projectId: process.env.GCS_PROJECT_ID,
  credentials: JSON.parse(process.env.GCS_SERVICE_ACCOUNT_JSON!),
});
```

Then:

1. Create a private bucket and a service account that can use only that bucket.
2. In xCloud, open the site's **Environment** and set `GCS_PROJECT_ID`, `GCS_SERVICE_ACCOUNT_JSON` (the key file's JSON on one line), and `PRIVATE_OBJECT_DIR` and `PUBLIC_OBJECT_SEARCH_PATHS` with your bucket's name in place of Replit's.
3. Copy the files. App Storage keys work only inside Replit, so the export runs in the Replit Shell: the skill's [`export-app-storage.mjs`](../plugins/xcloud/skills/migrate-replit/scripts/) downloads every file with its path and metadata, and `verify-manifest.mjs` checks the copy. Keep the same paths, so database rows that point at files still work.

To use an S3-compatible bucket (Cloudflare R2, Backblaze B2, AWS S3) or a folder on the server instead, see [File storage](../plugins/xcloud/skills/migrate-replit/reference/replit-replacements.md#file-storage). Whichever you choose, keep private files private and keep the checks on who may read each file.

## Switch the Neon driver to pg

`@neondatabase/serverless` talks to the database over WebSockets, which Neon's hosted PostgreSQL needs. A PostgreSQL database on your xCloud server speaks the normal protocol, so use `pg`. If you keep your database on Neon, you can leave this driver as it is.

Before (`server/db.ts`):

```ts
import { Pool, neonConfig } from "@neondatabase/serverless";
import { drizzle } from "drizzle-orm/neon-serverless";
import ws from "ws";
import * as schema from "@shared/schema";

neonConfig.webSocketConstructor = ws;

export const pool = new Pool({ connectionString: process.env.DATABASE_URL });
export const db = drizzle({ client: pool, schema });
```

After:

```ts
import pg from "pg";
import { drizzle } from "drizzle-orm/node-postgres";
import * as schema from "@shared/schema";

export const pool = new pg.Pool({ connectionString: process.env.DATABASE_URL });
export const db = drizzle(pool, { schema });
```

Then:

```bash
npm uninstall @neondatabase/serverless ws
npm install pg
npm install --save-dev @types/pg
```

Choose **PostgreSQL** as the site's database when you add it in xCloud. xCloud puts `DATABASE_URL` in the site's environment.

## Use versioned Drizzle migrations

Replit Agent's `db:push` script runs `drizzle-kit push`, which compares your code with the live database and changes the database on the spot. On a live database, a renamed column can lose its data. Use migration files that you review and that run the same way every time.

Before (`package.json`):

```json
"scripts": {
  "db:push": "drizzle-kit push"
}
```

After:

```json
"scripts": {
  "db:generate": "drizzle-kit generate",
  "db:migrate": "drizzle-kit migrate"
}
```

Then:

1. Run `npm run db:generate` on your computer and commit the `migrations` folder it writes (the `out` folder in `drizzle.config.ts`). Do this again after every schema change.
2. In xCloud, turn on the site's **Build & deploy script** and add `npm run db:migrate` after the build, so each deploy applies new migrations before the app starts.
3. If you copy a database that `db:push` made on Replit, its tables already exist and the first migration would fail. Record that first migration as already applied: see [the baseline step](../plugins/xcloud/skills/migrate-replit/reference/data-copy.md).

## Listen on the port xCloud sets

xCloud gives each Node.js site its own port in the `PORT` setting. Replit's template always listens on port 5000, so the app does not answer on the port xCloud expects, and two such apps cannot run on one server.

Before (`server/index.ts`):

```ts
const port = 5000;
server.listen({ port, host: "0.0.0.0", reusePort: true }, () => {
  log(`serving on port ${port}`);
});
```

After:

```ts
const port = parseInt(process.env.PORT || "5000", 10);
server.listen({ port, host: "0.0.0.0" }, () => {
  log(`serving on port ${port}`);
});
```

Keep `host: "0.0.0.0"`. The app still uses 5000 on Replit, where `PORT` is not set.

## Replace settings only Replit sets

Replit sets `REPL_ID`, `REPL_SLUG`, `REPL_OWNER`, `REPLIT_DOMAINS`, `REPLIT_DEV_DOMAIN` and other `REPLIT_*` settings for every app. They do not exist on xCloud, so code that reads them gets nothing: it builds wrong links, or stops.

Give each use a setting of your own with a clear name, and set it in the site's **Environment** in xCloud. The most common one is the app's own address.

Before:

```ts
const baseUrl = `https://${process.env.REPLIT_DEV_DOMAIN}`;
```

After:

```ts
const baseUrl = process.env.PUBLIC_URL; // https://<your domain>, set in xCloud
```

To find every use, run the skill's [`replit-scan.sh`](../plugins/xcloud/skills/migrate-replit/scripts/) on your repository. It prints the name and file of each Replit-only setting and part, never their values.

Replit Agent also adds development tools for Replit's editor, such as `@replit/vite-plugin-cartographer` (loaded only when `REPL_ID` is set) and `@replit/vite-plugin-runtime-error-modal`. They do not stop the app on xCloud. You can remove them.
