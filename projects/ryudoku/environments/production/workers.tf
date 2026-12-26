# ---------------------------------------------------------------------------
# Hostnames of the Workers. Their code and bindings live in the app repo, in the site
# repo and in the backend repo, whose wrangler files declare no route: the hostnames live only here.
# ---------------------------------------------------------------------------

resource "cloudflare_workers_custom_domain" "this" {
  for_each = merge(
    local.workers_deployed ? {
      site    = local.workers.site
      www     = local.workers.site
      updates = local.workers.updates
    } : {},
    local.api_deployed ? { api = local.workers.api } : {},
  )

  account_id = local.account_id
  zone_id    = cloudflare_zone.ryudoku.id
  hostname   = local.hosts[each.key]
  service    = each.value
}
