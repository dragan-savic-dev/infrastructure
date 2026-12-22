# ---------------------------------------------------------------------------
# Zone. Owned by this stack; staging only adds hostnames to it.
# ---------------------------------------------------------------------------

import {
  to = cloudflare_zone.shaiyamaps
  id = "1750cbd93fd68f51294fe17e23ba7fcb"
}

resource "cloudflare_zone" "shaiyamaps" {
  account = {
    id = local.account_id
  }
  name = local.domain
  type = "full"

  lifecycle {
    prevent_destroy = true
  }
}

# Zone settings changed from the defaults.
locals {
  zone_settings = {
    always_use_https = "on"
    security_level   = "essentially_off"
  }
}

import {
  for_each = local.zone_settings
  to       = cloudflare_zone_setting.this[each.key]
  id       = "${local.zone_id}/${each.key}"
}

resource "cloudflare_zone_setting" "this" {
  for_each = local.zone_settings

  zone_id    = local.zone_id
  setting_id = each.key
  value      = each.value
}

import {
  to = cloudflare_zone_setting.challenge_ttl
  id = "1750cbd93fd68f51294fe17e23ba7fcb/challenge_ttl"
}

resource "cloudflare_zone_setting" "challenge_ttl" {
  zone_id    = local.zone_id
  setting_id = "challenge_ttl"
  value      = 86400
}
