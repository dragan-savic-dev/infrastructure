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
# (workers.tf) need them: on the first run they fail until that deploy is done;
# then apply again. Their noindex header is a zone rule of the production stack.

locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  zone_id    = "1750cbd93fd68f51294fe17e23ba7fcb"

  # Same zone as production (its stack owns it): change it there too.
  domain = "shaiyamaps.com"

  # This environment's hostnames and Worker names: the custom domains
  # (storage.tf, workers.tf), and what the app is built and deployed with
  # (deploy.tf).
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
