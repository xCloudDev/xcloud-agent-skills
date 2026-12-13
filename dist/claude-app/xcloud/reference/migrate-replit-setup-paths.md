# Setup paths on xCloud

## A. Docker Compose site: app + Postgres (default for most Replit apps)

What you get: the app built from your own Dockerfile, Postgres beside it on a private network, a pinned runtime, and room for system packages (PDF, image and OCR tools, fonts) that Replit installed through Nix.

How to run it:
- An xCloud server with Docker (an NGINX server; xCloud installs Docker with the first Docker site).
- `docker-compose.yml` in the repo with an `app` service and a `postgres` service. Publish only the app's port, bound to `127.0.0.1`, and let xCloud's Nginx proxy to it. Never publish Postgres.
- Data in named volumes (`pgdata`, plus a files volume if storage is local). xCloud's Docker app backups capture named volumes, the compose file and `.env`.
- Run `git compose-scan` (xCloud MCP: search "deploy docker compose app from git") before creating the site, so the port is checked and not guessed.
- Settings go in the site's Environment. Every deploy resets the site folder from Git, so never upload a `.env` by hand.
- xCloud's managed PostgreSQL isn't used for Compose apps: Postgres runs inside your Compose file.

Starter files: see "Templates" below.

## B. Native Node site + the server's PostgreSQL

What you get: xCloud builds and runs the Node app without Docker, and the database is the server's managed PostgreSQL. xCloud's site backups include the PostgreSQL database.

Fits: plain Node apps (Express, Next.js, Vite + Express) with no system packages beyond what `npm install` brings.

Watch out:
- Node is installed per server, shared by every Node site on it. Check the version the app needs (`modules` in `.replit`, `engines` in `package.json`).
- Start command and port come from xCloud's build settings; the app must read `PORT`.
- Create the site with `site_database_engine: postgresql`. The managed PostgreSQL (a recent major, 17 when tested; restoring Replit's 16 into it works) runs in a Docker container listening on `127.0.0.1` only; the site's `DATABASE_URL` points there.
- A private repository added through a deploy key is not inspected: pass `site_type: nodejs`, the build command and the start command (`.replit` `[deployment]` has them).

## Choosing

Pick A when any of these is true: the app needs system packages, runs more than one process, needs a pinned Node version that other sites on the server don't share, or you want zero-downtime release mode for Compose. Otherwise B is simpler.

## Templates

Minimal Dockerfile for a Node app that builds with `npm run build` and starts with `node dist/index.js`. Adjust the build and start lines to match the `[deployment]` section of `.replit`.

```dockerfile
FROM node:22-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
RUN npm run build

FROM node:22-bookworm-slim AS runtime
# Add the system packages replit.nix provided, e.g.:
# RUN apt-get update && apt-get install -y --no-install-recommends graphicsmagick ghostscript && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV NODE_ENV=production PORT=5000
# Storage folder for the files volume, owned by the app user (a fresh volume copies this ownership).
RUN mkdir -p /data/files && chown node:node /data/files && chmod 700 /data/files
COPY package.json package-lock.json ./
COPY --from=build /app/node_modules ./node_modules
COPY --from=build --chown=node:node /app/dist ./dist
COPY --from=build --chown=node:node /app/migrations ./migrations
USER node
EXPOSE 5000
CMD ["node", "dist/index.js"]
```

Pin the Node major version the app was tested with. Replit apps often ran Node 20; test before moving to a newer one, especially with native modules (`sharp`, `argon2`, `bcrypt`, `canvas`).

Minimal `docker-compose.yml`:

```yaml
services:
  postgres:
    image: postgres:16-bookworm
    restart: unless-stopped
    environment:
      POSTGRES_DB: ${POSTGRES_DB:-app}
      POSTGRES_USER: ${POSTGRES_USER:-app}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?Set a strong database password}
    volumes:
      - pgdata:/var/lib/postgresql/data
    networks: [data]
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U \"$$POSTGRES_USER\" -d \"$$POSTGRES_DB\""]
      interval: 5s
      timeout: 5s
      retries: 12
  app:
    build: .
    restart: unless-stopped
    init: true
    env_file: .env
    environment:
      NODE_ENV: production
      PORT: "5000"
      DATABASE_URL: ${DATABASE_URL:?Set the app database URL}
    volumes:
      - files:/data/files
    depends_on:
      postgres:
        condition: service_healthy
    ports:
      - "127.0.0.1:${APP_HOST_PORT:-18080}:5000"
    networks: [data, web]
    healthcheck:
      test: ["CMD", "node", "-e", "fetch('http://127.0.0.1:5000/api/readyz').then(r=>{if(!r.ok)process.exitCode=1}).catch(()=>{process.exitCode=1})"]
      interval: 10s
      timeout: 5s
      retries: 6
      start_period: 60s
networks:
  data:
    internal: true
  web:
volumes:
  pgdata:
  files:
```

`DATABASE_URL` for the app is `postgres://<user>:<password>@postgres:5432/<db>`, saved in the site's Environment with the other secrets. Pick a host port that's free on the server; the compose scan confirms it.

Postgres version: match the major version the Replit database runs (PostgreSQL 16 at the time of writing) so a dump restores cleanly.
