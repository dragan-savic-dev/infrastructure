locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  zone_id    = "1750cbd93fd68f51294fe17e23ba7fcb"

  # The one place the domain is written: every hostname below derives from it.
  domain = "shaiyamaps.com"

  # This environment's hostnames and Worker names: the custom domains below,
  # and what the app is built and deployed with (deploy.tf). The app repo
  # holds none of them.
  hosts = {
    site   = local.domain
    studio = "studio.${local.domain}"
    assets = "assets.${local.domain}"
    # OTA manifests of the app (both channels: /staging, /production).
    updates = "updates.${local.domain}"
  }
  workers = {
    site       = "shaiya-maps-site"
    backoffice = "shaiya-maps"
    updates    = "shaiya-maps-updates"
  }
  # Hosts that stay out of search engines: the backoffices, and staging (a
  # copy of production). The zone is this stack's, so staging's are listed here.
  noindex_hosts = ["studio.${local.domain}", "staging.${local.domain}", "studio.staging.${local.domain}"]
}

# ---------------------------------------------------------------------------
# Zone. Owned by this stack; staging only adds hostnames to it.
# Records Cloudflare creates itself (Worker/R2 custom domains, cf-bounce email)
# are read-only and not managed here.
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

# ---------------------------------------------------------------------------
# Storage. Content (map art, OTA bundles, D1 rows) is data, not infra:
# it is not recreated by OpenTofu.
# ---------------------------------------------------------------------------

import {
  to = cloudflare_r2_bucket.cache
  id = "3165766ba4fab384d399fbd8c096f77f/shaiya-maps-cache/default"
}

resource "cloudflare_r2_bucket" "cache" {
  account_id = local.account_id
  name       = "shaiya-maps-cache"

  lifecycle {
    prevent_destroy = true
  }
}

import {
  to = cloudflare_r2_bucket.storage
  id = "3165766ba4fab384d399fbd8c096f77f/shaiya-maps-storage/eu"
}

resource "cloudflare_r2_bucket" "storage" {
  account_id   = local.account_id
  name         = "shaiya-maps-storage"
  jurisdiction = "eu"

  lifecycle {
    prevent_destroy = true
  }
}

import {
  to = cloudflare_r2_custom_domain.assets
  id = "3165766ba4fab384d399fbd8c096f77f/shaiya-maps-storage/assets.shaiyamaps.com/eu"
}

resource "cloudflare_r2_custom_domain" "assets" {
  account_id   = local.account_id
  bucket_name  = cloudflare_r2_bucket.storage.name
  jurisdiction = "eu"
  domain       = local.hosts.assets
  zone_id      = local.zone_id
  enabled      = true
  min_tls      = "1.0"
}

# No import support: the first apply rewrites the same CORS rule (plan: create).
resource "cloudflare_r2_bucket_cors" "storage" {
  account_id   = local.account_id
  bucket_name  = cloudflare_r2_bucket.storage.name
  jurisdiction = "eu"

  rules = [
    {
      allowed = {
        methods = ["GET", "HEAD"]
        origins = ["https://${local.hosts.site}"]
      }
      max_age_seconds = 86400
    },
  ]
}

# OTA bundles of the app (shaiya-maps-app). Its Worker is deployed by wrangler
# (ota-server/wrangler.jsonc there); its hostname is below (updates).
import {
  to = cloudflare_r2_bucket.updates
  id = "3165766ba4fab384d399fbd8c096f77f/shaiya-maps-updates/default"
}

resource "cloudflare_r2_bucket" "updates" {
  account_id = local.account_id
  name       = "shaiya-maps-updates"

  lifecycle {
    prevent_destroy = true
  }
}

# Sponsor impression buffer of the site Worker (drained to Neon hourly).
# Schema: src/edge/d1-schema.sql in the app repo (wrangler d1 execute).
import {
  to = cloudflare_d1_database.buffer
  id = "3165766ba4fab384d399fbd8c096f77f/afb65df0-5cdb-4d96-9308-64c552edabcb"
}

resource "cloudflare_d1_database" "buffer" {
  account_id = local.account_id
  name       = "database-shaiya-buffer"
  read_replication = {
    mode = "disabled"
  }

  lifecycle {
    prevent_destroy = true
  }
}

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

# OTA server of the app repo shaiya-maps-app (ota-server/, `npm run ota:deploy`).
# Its wrangler config declares no route: the hostname lives only here.
import {
  to = cloudflare_workers_custom_domain.updates
  id = "3165766ba4fab384d399fbd8c096f77f/b17b6101d7c9b1cd189fe57df3c2c25affddb610"
}

resource "cloudflare_workers_custom_domain" "updates" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.updates
  service    = local.workers.updates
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

# Cloudflare Email Service (send_email binding EMAIL_SENDER of the backoffice).
import {
  to = cloudflare_email_sending_subdomain.shaiyamaps
  id = "1750cbd93fd68f51294fe17e23ba7fcb/cacc19b25aca47128e0851dc24dc7a14"
}

resource "cloudflare_email_sending_subdomain" "shaiyamaps" {
  zone_id = local.zone_id
  name    = local.domain
}

# ---------------------------------------------------------------------------
# Neon: active + standby projects (two Free projects = two separate quotas).
# The live one is `active_database`: deploy.tf hands it to the build, the
# migrations and the Workers' ANALYTICS_DATABASE_URL. Switching = sync it
# (`npm run db:peer -- sync` in the app repo), change that line, apply: the
# apply redeploys. Add a line to add a database.
# ---------------------------------------------------------------------------

locals {
  neon_org = "org-ancient-wildflower-08031098"

  databases = {
    shaiya-maps   = { id = "odd-salad-37355061", name = "Shaiya Maps" }
    shaiya-maps-2 = { id = "super-shape-36043264", name = "Shaiya Maps 2" }
  }

  # Live since 2026-12-09, when shaiya-maps hit its Free quota.
  active_database = "shaiya-maps-2"
}

import {
  for_each = local.databases
  to       = neon_project.db[each.key]
  id       = each.value.id
}

resource "neon_project" "db" {
  for_each = local.databases

  name                      = each.value.name
  org_id                    = local.neon_org
  region_id                 = "aws-eu-central-1"
  pg_version                = 18
  history_retention_seconds = 21600

  branch {
    name          = "production"
    database_name = "neondb"
    role_name     = "neondb_owner"
  }

  lifecycle {
    prevent_destroy = true
  }
}
