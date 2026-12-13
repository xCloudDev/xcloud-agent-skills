# Cutover checklist

Before (owner's yes for the whole switch):
- [ ] Staging passed every check in Phase 6
- [ ] Migration pull requests merged into `main`; production site deploys from `main`
- [ ] Production secrets pasted by the owner and each one proven (sign-in, payment, email)
- [ ] `<OLD_DNS>` written down, and added as a note on the DNS record
- [ ] Replit app still published and untouched
- [ ] New scheduled jobs created and off
- [ ] Owner knows users sign in once more

Switch:
- [ ] Write pause on Replit
- [ ] App stopped; rehearsal database dropped and recreated; final full export restored
- [ ] Final file export in a new folder, unpacked into an empty storage folder; `verify-manifest.mjs` passes (no missing, different or extra files)
- [ ] Counts and recently changed records match; app started again
- [ ] `<APP_DOMAIN>` (and `www`) point at the xCloud server; SSL issued; `www` redirects
- [ ] OAuth redirect URI for `<APP_DOMAIN>` present on the client (Replit's kept for rollback)
- [ ] Payment and email webhooks point at the new address, with their signing secrets set
- [ ] Replit's scheduled jobs off, new ones on (never both)

After (on the live domain):
- [ ] `${CLAUDE_PLUGIN_ROOT}/skills/migrate-replit/scripts/check-live.sh https://<APP_DOMAIN>` passes
- [ ] Sign-in with each method, by a real person at least once (Google included)
- [ ] Main feature end to end with temporary test accounts that delete themselves
- [ ] Another user and logged-out visitors refused on private pages and files
- [ ] A test payment or checkout page, webhooks received
- [ ] One run of each scheduled job
- [ ] Site still up after one more deploy

Rollback before real writes on xCloud: point the record back to `<OLD_DNS>` and turn Replit's jobs back on.

Rollback after real writes on xCloud: pause writes on xCloud, copy its database and files back to Replit, then switch DNS (see data-copy.md, step 7). Agree before the switch whether a late problem means this or fixing forward.

Keep Replit published for about two weeks either way.
