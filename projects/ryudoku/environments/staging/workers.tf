data "cloudflare_zone" "ryudoku" {
  count = local.workers_deployed ? 1 : 0

  filter = {
    name = local.domain
  }
}

resource "cloudflare_workers_custom_domain" "updates" {
  count = local.workers_deployed ? 1 : 0

  account_id = local.account_id
  zone_id    = data.cloudflare_zone.ryudoku[0].zone_id
  hostname   = local.hosts.updates
  service    = local.workers.updates
}

resource "cloudflare_workers_custom_domain" "api" {
  count = local.api_deployed ? 1 : 0

  account_id = local.account_id
  zone_id    = data.cloudflare_zone.ryudoku[0].zone_id
  hostname   = local.hosts.api
  service    = local.workers.api
}
