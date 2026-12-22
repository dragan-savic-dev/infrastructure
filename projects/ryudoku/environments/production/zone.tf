# ---------------------------------------------------------------------------
# Zone. Added by hand in the dashboard, so it is imported. The domain is
# registered at Aruba and already uses the Cloudflare name servers.
# ---------------------------------------------------------------------------

import {
  to = cloudflare_zone.ryudoku
  id = "3bb83318d45da3e8d2f5a26e5f783721"
}

resource "cloudflare_zone" "ryudoku" {
  account = {
    id = local.account_id
  }
  name = local.domain
  type = "full"

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_zone_setting" "always_use_https" {
  zone_id    = cloudflare_zone.ryudoku.id
  setting_id = "always_use_https"
  value      = "on"
}
