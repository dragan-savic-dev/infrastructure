# ---------------------------------------------------------------------------
# Zone. New: the domain is registered at Aruba, whose name servers have to be
# replaced by hand with the ones in the output below.
# ---------------------------------------------------------------------------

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

output "name_servers" {
  description = "To set at Aruba in place of its own."
  value       = cloudflare_zone.ryudoku.name_servers
}
