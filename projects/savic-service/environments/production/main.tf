locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  zone_id    = "0d5fd37d001cad3d7c3bb64a94b80f65"
}

# DNS zone. Aruba email records in this zone are intentionally left unmanaged.
import {
  to = cloudflare_zone.savicservice
  id = "0d5fd37d001cad3d7c3bb64a94b80f65"
}

resource "cloudflare_zone" "savicservice" {
  account = {
    id = local.account_id
  }
  name = "savicservice.it"
  type = "full"
}

# Worker custom domains (site). Worker script + bindings are managed by the app
# repo (wrangler). Aruba email DNS is intentionally left unmanaged.

import {
  to = cloudflare_workers_custom_domain.apex
  id = "3165766ba4fab384d399fbd8c096f77f/c1f3d6486d4aab0739abc118416918e9d2b507ec"
}

resource "cloudflare_workers_custom_domain" "apex" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = "savicservice.it"
  service    = "savic-service"
}

import {
  to = cloudflare_workers_custom_domain.www
  id = "3165766ba4fab384d399fbd8c096f77f/d842dedf83e83be5e32af26e0e9f852d11137661"
}

resource "cloudflare_workers_custom_domain" "www" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = "www.savicservice.it"
  service    = "savic-service"
}
