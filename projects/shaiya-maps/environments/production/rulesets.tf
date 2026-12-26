# ---------------------------------------------------------------------------
# Zone rulesets (one per phase per zone: staging hostnames fall under these).
# Imported as they are live.
# ---------------------------------------------------------------------------

import {
  to = cloudflare_ruleset.cache
  id = "zones/1750cbd93fd68f51294fe17e23ba7fcb/6b0ab5e2f74f4583b9ea240092bdc3a0"
}

# Only the R2 assets domains go through the zone cache: Worker responses and
# Workers static assets (site, studio, updates) are served before it, cached by
# Cloudflare's assets layer and the site's service worker. So the rules match
# the assets hosts only. Images get a new URL per version (?v= / random name):
# cached for a year. JSON is rewritten in place (sponsors list, read with a
# per-minute ?m= key): 60 s. Errors are never kept long, so a 404 for a file
# uploaded a moment later clears within a minute.
locals {
  assets_hosts = "{\"${local.hosts.assets}\" \"assets.staging.${local.domain}\"}"
  error_ttls = [
    { status_code_range = { from = 400, to = 499 }, value = 60 },
    { status_code_range = { from = 500, to = 599 }, value = -1 },
  ]
}

resource "cloudflare_ruleset" "cache" {
  zone_id = local.zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_request_cache_settings"

  rules = [
    {
      ref         = "assets_immutable"
      description = "R2 assets: versioned files, cache 1 year"
      expression  = "http.host in ${local.assets_hosts} and not ends_with(http.request.uri.path, \".json\")"
      action      = "set_cache_settings"
      action_parameters = {
        cache = true
        edge_ttl = {
          mode            = "override_origin"
          default         = 31536000
          status_code_ttl = local.error_ttls
        }
        browser_ttl = {
          mode    = "override_origin"
          default = 31536000
        }
      }
      enabled = true
    },
    {
      ref         = "assets_json"
      description = "R2 assets: JSON rewritten in place, cache 60 s"
      expression  = "http.host in ${local.assets_hosts} and ends_with(http.request.uri.path, \".json\")"
      action      = "set_cache_settings"
      action_parameters = {
        cache = true
        edge_ttl = {
          mode            = "override_origin"
          default         = 60
          status_code_ttl = local.error_ttls
        }
        browser_ttl = {
          mode    = "override_origin"
          default = 60
        }
      }
      enabled = true
    },
  ]
}

# Smart Tiered Cache (Free): one upper tier near the R2 bucket, fewer R2 reads.
# Already on: imported (creating it fails, "zone setting already exists");
# declared so a rebuild turns it back on.
import {
  to = cloudflare_tiered_cache.smart
  id = local.zone_id
}

resource "cloudflare_tiered_cache" "smart" {
  zone_id = local.zone_id
  value   = "on"
}

import {
  to = cloudflare_ruleset.firewall
  id = "zones/1750cbd93fd68f51294fe17e23ba7fcb/fa7fa2e4c8b04090940a0fbc84115edf"
}

resource "cloudflare_ruleset" "firewall" {
  zone_id = local.zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_request_firewall_custom"

  rules = [
    {
      ref         = "61498e56e42649aca9bdd7633ea346d8"
      description = "Block direct/hotlink access to map assets (allow only ${local.domain})"
      expression  = "(http.host eq \"${local.hosts.assets}\") and not (starts_with(http.referer, \"https://${local.domain}/\") or starts_with(http.referer, \"https://www.${local.domain}/\"))"
      action      = "block"
      enabled     = true
    },
    {
      ref         = "ba48b6e9b0cf40e7a3fd46d123cb2f3a"
      description = "Block cloud bots"
      expression  = "(http.host in {\"${local.domain}\" \"${local.hosts.assets}\"} and ip.src.asnum in {16509 14618 396982 8075 31898 14061 63949 20473 16276 24940 45102 37963 132203 45090 136907 55990 55967 38365 396986 62610} and not cf.client.bot and not http.user_agent contains \"Discordbot\" and not http.user_agent contains \"facebookexternalhit\" and not http.user_agent contains \"Facebot\" and not http.user_agent contains \"Twitterbot\" and not http.user_agent contains \"Slackbot\" and not http.user_agent contains \"TelegramBot\" and not http.user_agent contains \"WhatsApp\" and not http.user_agent contains \"LinkedInBot\" and not http.user_agent contains \"Mastodon\" and not http.user_agent contains \"Bluesky\")"
      action      = "block"
      enabled     = true
    },
    {
      ref         = "95e638e0e5f5460a83b2b8b7fe56f24b"
      description = "Challenge direct map entries"
      expression  = "(http.host eq \"${local.domain}\" and starts_with(http.request.uri.path, \"/maps/\") and not http.request.uri.path contains \"opengraph-image\" and not cf.client.bot and not any(http.request.headers[\"sec-fetch-site\"][*] in {\"same-origin\" \"cross-site\"}) and not (ip.src.asnum eq 32934 and (http.user_agent contains \"facebookexternalhit\" or http.user_agent contains \"Facebot\")) and not http.user_agent contains \"Discordbot\" and not http.user_agent contains \"Twitterbot\" and not http.user_agent contains \"Slackbot\" and not http.user_agent contains \"TelegramBot\" and not http.user_agent contains \"WhatsApp\" and not http.user_agent contains \"LinkedInBot\" and not http.user_agent contains \"Mastodon\" and not http.user_agent contains \"Bluesky\")"
      action      = "challenge"
      enabled     = true
    },
    {
      ref         = "9fc43fd7167a4ca0bebf8f71f4199818"
      description = "Protect search index"
      expression  = "(http.host eq \"${local.domain}\" and http.request.uri.path eq \"/search-index.json\" and not cf.client.bot and not any(http.request.headers[\"sec-fetch-site\"][*] eq \"same-origin\"))"
      action      = "block"
      enabled     = true
    },
  ]
}

# The one rate limiting rule of the free plan: by address, 10 seconds, and only
# the path in the expression, so it covers every host of the zone. A burst here
# would use up the daily requests and D1 rows of the whole account (Ryudoku and
# the other sites too) and the R2 reads, the only ones that can cost money.
# A visit counts about 45 of these for the home page, 10 for a map.
resource "cloudflare_ruleset" "rate_limit" {
  zone_id = local.zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_ratelimit"

  rules = [
    {
      ref         = "burst_per_address"
      description = "Block an address for 10 s after 100 requests in 10 s"
      expression  = "not starts_with(http.request.uri.path, \"/_next/\") and not cf.bot_management.verified_bot"
      action      = "block"
      enabled     = true
      ratelimit = {
        characteristics     = ["cf.colo.id", "ip.src"]
        period              = 10
        requests_per_period = 100
        mitigation_timeout  = 10
      }
    },
  ]
}

# X-Robots-Tag on every response of the noindex hosts, Worker and static
# assets alike (replaces the per-host rules of the app's public/_headers).
resource "cloudflare_ruleset" "response_headers" {
  zone_id = local.zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_response_headers_transform"

  rules = [
    {
      ref         = "noindex"
      description = "Backoffices and staging: noindex"
      expression  = "http.host in {${join(" ", formatlist("\"%s\"", local.noindex_hosts))}}"
      action      = "rewrite"
      action_parameters = {
        headers = {
          "X-Robots-Tag" = {
            operation = "set"
            value     = "noindex, nofollow"
          }
        }
      }
      enabled = true
    },
  ]
}
