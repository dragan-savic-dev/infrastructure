resource "cloudflare_workers_custom_domain" "site" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.site
  service    = local.workers.site
}

resource "cloudflare_workers_custom_domain" "studio" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.studio
  service    = local.workers.backoffice
}
