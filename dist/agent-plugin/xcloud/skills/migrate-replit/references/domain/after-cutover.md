# After the switch

## Auto-deploy from main

1. Turn on push-to-deploy for the site (xCloud MCP: search "enable push to deploy"). xCloud gives a deploy URL.
2. Add it as a webhook in GitHub: repo → Settings → Webhooks → Add webhook, content type `application/json`, just the push event. An agent often can't add webhooks, so the owner may have to. Treat the URL like a password.
3. Prove it: merge a small pull request and confirm xCloud deployed that exact commit and readiness stayed 200.

## Pushes to other branches

With push-to-deploy on, a push to another branch can redeploy the site's deploy branch, restarting the live app with no new code. Check the site's events after a feature-branch push; if it redeployed and your agents push feature branches often, make the deploy skip when the running commit already matches:

```sh
SHA=$(git -c safe.directory="$PWD" rev-parse HEAD)
MARK=/var/tmp/<site>.deployed-sha
if [ -f "$MARK" ] && [ "$(cat "$MARK")" = "$SHA" ] && [ -n "$(docker compose ps -q --status running app)" ]; then
  echo "already running $SHA; no restart"; exit 0
fi
# ... normal deploy ...
printf '%s\n' "$SHA" > "$MARK"
```

To rebuild the same commit on purpose, delete the marker first.

## Zero-downtime deploys

A plain Compose deploy stops the app, builds and starts again, so visitors get errors during the build.

- **xCloud Release Mode** (Site → Git → "Release mode (zero-downtime deploys)", or through the MCP): works for a compose file with one web service built from the repo plus a database and supporting services. It needs one public web port, the default deploy script, the site's own compose project name (do not set a different `name:`), a Git site on an Nginx server, and it is turned on after the site exists. The current version keeps serving until the new one is healthy.
- **Your own rollout:** build while the old app serves, start the new app beside it, wait for its readiness check, then drain and stop the old one. One real move used a small HAProxy service that owns the port and routes only to ready app containers.

Either way, keep migrations backward-compatible with the previous release, because both run for a few seconds.

## Coming back after a reboot

Servers reboot for security updates. `restart: unless-stopped` is not always enough: on one production server, a reboot stopped the proxy container before Docker's own shutdown reached it, and Docker didn't start it again at boot. The site stayed down until the next deploy.

- Health checks on every service and short `depends_on` chains.
- A keepalive: a systemd timer that runs a minute after boot and every minute after, and starts any stopped container of the project whose restart policy says it should run. It never builds, recreates or removes anything, and it waits while a deploy holds the deploy lock.
- Test it: reboot (with the owner's yes if other sites share the server) and time how long the site takes to return.
- Container-down alerts from xCloud may not see every Compose container; watch the site from outside too.

## Backups

- Docker Compose sites: xCloud Docker app backups capture named volumes, bind mounts, the compose file and `.env`, on demand or daily, weekly or monthly, stored locally or on an S3-compatible or SFTP destination. The app stops briefly while the snapshot is taken. Store copies off the server.
- Native sites: xCloud site backups include the PostgreSQL database.
- Test one restore before you rely on it.
- Before a migration that drops or rewrites data, take a backup first.

## Logs

- Turn off logging of request and response bodies in production.
- Make sure sign-in and payment errors never log keys, tokens or full provider responses.

## Clean up

- Delete the staging site and its database once production is proven.
- Remove temporary test accounts (have them delete themselves on a timer, then check).
- Put any temporary deploy scripts back to normal.
