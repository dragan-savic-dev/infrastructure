resource "cloudflare_r2_bucket" "cache" {
  account_id = local.account_id
  name       = "shaiya-maps-staging-cache"
}

resource "cloudflare_r2_bucket" "storage" {
  account_id   = local.account_id
  name         = "shaiya-maps-staging-storage"
  jurisdiction = "eu"
}

resource "cloudflare_r2_custom_domain" "assets" {
  account_id   = local.account_id
  bucket_name  = cloudflare_r2_bucket.storage.name
  jurisdiction = "eu"
  domain       = local.hosts.assets
  zone_id      = local.zone_id
  enabled      = true
}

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

# Created with wrangler, then imported. deploy.tf gives its id to the site Worker.
import {
  to = cloudflare_d1_database.buffer
  id = "3165766ba4fab384d399fbd8c096f77f/5f1f6a2f-60eb-42d4-9ab7-423a768cc7cc"
}

resource "cloudflare_d1_database" "buffer" {
  account_id = local.account_id
  name       = "database-shaiya-buffer-staging"
  read_replication = {
    mode = "disabled"
  }
}
