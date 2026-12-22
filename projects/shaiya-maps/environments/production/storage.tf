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
