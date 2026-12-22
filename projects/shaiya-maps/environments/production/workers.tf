# ---------------------------------------------------------------------------
# Workers: code and crons live in the app repo (wrangler.jsonc /
# wrangler.site.jsonc); names, bindings, vars and secrets come from deploy.tf,
# laid over those files by its deploy-production.yml. Here their hostnames. A fresh
# rebuild needs the Workers deployed before these apply (see project README).
# ---------------------------------------------------------------------------

import {
  to = cloudflare_workers_custom_domain.site
  id = "3165766ba4fab384d399fbd8c096f77f/e331f847418d27768edb4ffc034555593e046385"
}

resource "cloudflare_workers_custom_domain" "site" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.site
  service    = local.workers.site
}

import {
  to = cloudflare_workers_custom_domain.studio
  id = "3165766ba4fab384d399fbd8c096f77f/445d630c85ce64f29670e36ce6645008b6c49a46"
}

resource "cloudflare_workers_custom_domain" "studio" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.studio
  service    = local.workers.backoffice
}
