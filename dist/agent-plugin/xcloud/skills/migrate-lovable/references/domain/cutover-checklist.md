# Cutover checklist

Before (owner's yes for the whole switch):
- [ ] Staging passed every check in Phase 6
- [ ] Current DNS records written down (rollback values)
- [ ] Lovable project untouched; migration code not merged into the branch Lovable syncs from
- [ ] New scheduled jobs created and paused
- [ ] Owner knows users sign in once more

Switch:
- [ ] Writes paused on Lovable
- [ ] Final full export and file copy restored over the staged data (self-hosted Supabase: app data emptied, not the whole database); counts and recently changed records match
- [ ] Domain and `www` point at the xCloud sites (`sites.domain.update`; with Cloudflare connected, xCloud writes the records), DNS checked (`sites.dnsCheck`)
- [ ] SSL issued; `www` redirects to the main domain
- [ ] Payment webhooks, OAuth redirect URLs and bot webhooks point at the new addresses
- [ ] Lovable's scheduled jobs paused, new jobs on (never both)

After (on the live domain):
- [ ] Home, key pages, sign-up email in a real inbox, email and Google sign-in, password reset
- [ ] Core feature, uploads/images, a test payment or checkout page, webhooks, a scheduled job run
- [ ] `/.well-known` and MCP endpoints if used
- [ ] Whole site still up after one more deploy

Rollback: point DNS back to the old values, turn Lovable's jobs back on. Keep the rollback ready for about two weeks.
