# STAGING: new resources, separate from production. Free tier only.
# The zone shaiyamaps.com (and its rulesets, email sending) is owned by the
# production stack: staging only adds hostnames to it.
#
# Hostnames: environment as its own subdomain level, never hyphens. Universal SSL
# covers one level only: Worker custom domains get their own certificate for the
# exact hostname (free); for the R2 one check `ssl: active` after the first apply.
#   staging.shaiyamaps.com         site       -> Worker shaiya-maps-site-staging
#   studio.staging.shaiyamaps.com  backoffice -> Worker shaiya-maps-staging
#   assets.staging.shaiyamaps.com  R2 storage
#
# The Workers are deployed by the app repo's deploy-staging.yml with the names,
# bindings and vars of deploy.tf, started by deploy.tf. The custom domains
# below need them: on the first run they fail until that deploy is done; then
# apply again. Their noindex header is a zone rule of the production stack.

locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  zone_id    = "1750cbd93fd68f51294fe17e23ba7fcb"
  neon_org   = "org-ancient-wildflower-08031098"

  # Same zone as production (its stack owns it): change it there too.
  domain = "shaiyamaps.com"

  # This environment's hostnames and Worker names: the custom domains below,
  # and what the app is built and deployed with (deploy.tf).
  hosts = {
    site   = "staging.${local.domain}"
    studio = "studio.staging.${local.domain}"
    assets = "assets.staging.${local.domain}"
  }
  workers = {
    site       = "shaiya-maps-site-staging"
    backoffice = "shaiya-maps-staging"
  }
}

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

resource "cloudflare_workers_custom_domain" "site" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.site
  service    = local.workers.site
}

resource "cloudflare_workers_custom_domain" "studio" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.studio
  service    = local.workers.backoffice
}

# Own Neon Free project: its quota is separate from the production pair.
# Data: a dump of production, restored by hand (see project README).
resource "neon_project" "db" {
  name                      = "Shaiya Maps Staging"
  org_id                    = local.neon_org
  region_id                 = "aws-eu-central-1"
  pg_version                = 18
  history_retention_seconds = 21600

  branch {
    name          = "staging"
    database_name = "neondb"
    role_name     = "neondb_owner"
  }
}
