# Manual DNS records: Zoho Mail (free plan, EU) for info@ and privacy@ryudoku.com, and the
# verification of Google. TXT content is stored quoted by Cloudflare, so it is quoted here too.
# With an id: the record was already there. `mx_zoho_1` was the dead mail server copied from Aruba.
locals {
  dns = {
    mx_zoho_1 = { id = "3886bea393f334e7dba8e46236c540ae", type = "MX", name = local.domain, content = "mx.zoho.eu", priority = 10, ttl = 600 }
    mx_zoho_2 = { id = null, type = "MX", name = local.domain, content = "mx2.zoho.eu", priority = 20, ttl = 600 }
    mx_zoho_3 = { id = null, type = "MX", name = local.domain, content = "mx3.zoho.eu", priority = 50, ttl = 600 }
    spf       = { id = null, type = "TXT", name = local.domain, content = "\"v=spf1 include:zohomail.eu ~all\"", priority = null, ttl = 3600 }
    google    = { id = "880aa2790c493b285d1f898ae33d25ca", type = "TXT", name = local.domain, content = "\"google-site-verification=aiEjB1kYxM50zMN2Jlf0WpDcf1NTlCc3XjvTo-KvcHw\"", priority = null, ttl = 3600 }
    zoho      = { id = null, type = "TXT", name = local.domain, content = "\"zoho-verification=zb94191289.zmverify.zoho.eu\"", priority = null, ttl = 600 }
    dmarc     = { id = null, type = "TXT", name = "_dmarc.${local.domain}", content = "\"v=DMARC1; p=reject;\"", priority = null, ttl = 1 }
    dkim_zoho = { id = null, type = "TXT", name = "zmail._domainkey.${local.domain}", content = "\"v=DKIM1; k=rsa; p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDlkSQ8nLOXwecX3fU+k+qU9MbdShNh7chdCqV3cxDYUw6D+C0IA+q1qVgFVVzRHq4ZZ0N8OvEAFzKVgKg3pMqMvLCOVT9uZI/q/kO5v+oW+PrLmFWAP0BEEBIsCc+bxVHSj0YI6vbBE5pRU5gKsd5x3fXro8wXvEEav78QNjKtQQIDAQAB\"", priority = null, ttl = 600 }
  }
}

import {
  for_each = { for key, record in local.dns : key => record.id if record.id != null }
  to       = cloudflare_dns_record.this[each.key]
  id       = "${cloudflare_zone.ryudoku.id}/${each.value}"
}

resource "cloudflare_dns_record" "this" {
  for_each = local.dns

  zone_id  = cloudflare_zone.ryudoku.id
  type     = each.value.type
  name     = each.value.name
  content  = each.value.content
  priority = each.value.priority
  ttl      = each.value.ttl
  proxied  = false
}
