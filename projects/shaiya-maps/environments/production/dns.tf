# Records Cloudflare creates itself (Worker/R2 custom domains, cf-bounce email)
# are read-only and not managed here.

# Manual DNS records: Zoho Mail + site verifications. TXT content is stored
# quoted by Cloudflare, so it is quoted here too.
locals {
  dns = {
    mx_zoho_1 = { id = "65dcf49e18cee2dc94b7f9ead8553f39", type = "MX", name = local.domain, content = "mx.zoho.eu", priority = 10, ttl = 600 }
    mx_zoho_2 = { id = "6aa0aa01398107f77aafa2a70d0ca190", type = "MX", name = local.domain, content = "mx2.zoho.eu", priority = 20, ttl = 600 }
    mx_zoho_3 = { id = "28161df6e344c88a2a75ac9b0ecaf725", type = "MX", name = local.domain, content = "mx3.zoho.eu", priority = 50, ttl = 600 }
    spf       = { id = "5ef4ec5753f8b81ecc0a1eacfd8c478f", type = "TXT", name = local.domain, content = "\"v=spf1 include:zohomail.eu ~all\"", priority = null, ttl = 3600 }
    google    = { id = "abd60455cf64095ef158e435d1643d31", type = "TXT", name = local.domain, content = "\"google-site-verification=z8Ekr6FimE3DvmUIICIDZU7wo7qSeTbE0-IifKmldtQ\"", priority = null, ttl = 3600 }
    zoho      = { id = "84bf99e02c22f644e015803e67eb8e76", type = "TXT", name = local.domain, content = "\"zoho-verification=zb63267233.zmverify.zoho.eu\"", priority = null, ttl = 600 }
    dmarc     = { id = "46d46b23b8356b7912a43ef32d95f805", type = "TXT", name = "_dmarc.${local.domain}", content = "\"v=DMARC1; p=reject;\"", priority = null, ttl = 1 }
    dkim_zoho = { id = "2fbc4e79f68b8d5d48a1d25f554c0592", type = "TXT", name = "zmail._domainkey.${local.domain}", content = "\"v=DKIM1; k=rsa; p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCfUoVMwqHjTAfalNYE6GyW3ZqmHRtkHb4CPmUtnexlaDrvmqhlqS+tHCaUvoT5kI8V4PMnDfYZrRqFA1T5nlHGxXW1QPcDRxVT9jmpsNsg1yAduzFkNECBMSHkIViuQ1YOLq0MJllBfuUDWXtYWJom4K9J0olR120+Th63wjYZtQIDAQAB\"", priority = null, ttl = 600 }
  }
}

import {
  for_each = local.dns
  to       = cloudflare_dns_record.this[each.key]
  id       = "${local.zone_id}/${each.value.id}"
}

resource "cloudflare_dns_record" "this" {
  for_each = local.dns

  zone_id  = local.zone_id
  type     = each.value.type
  name     = each.value.name
  content  = each.value.content
  priority = each.value.priority
  ttl      = each.value.ttl
  proxied  = false
}

# Cloudflare Email Service (send_email binding EMAIL_SENDER of the backoffice).
import {
  to = cloudflare_email_sending_subdomain.shaiyamaps
  id = "1750cbd93fd68f51294fe17e23ba7fcb/cacc19b25aca47128e0851dc24dc7a14"
}

resource "cloudflare_email_sending_subdomain" "shaiyamaps" {
  zone_id = local.zone_id
  name    = local.domain
}
