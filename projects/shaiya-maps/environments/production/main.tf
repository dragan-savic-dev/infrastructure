locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  zone_id    = "1750cbd93fd68f51294fe17e23ba7fcb"

  # The one place the domain is written: every hostname below derives from it.
  domain = "shaiyamaps.com"

  # This environment's hostnames and Worker names: the custom domains
  # (storage.tf, workers.tf, app.tf), and what the app is built and deployed
  # with (deploy.tf). The app repo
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
