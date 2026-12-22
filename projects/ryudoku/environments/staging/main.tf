# STAGING of the app: its own OTA updates, separate from production. Free tier only.
# The site has no staging: ryudoku.com is production only. The zone is owned by the
# production stack: staging only adds a hostname to it.
#
# Hostname: environment as its own subdomain level, never hyphens. A Worker custom
# domain gets its own certificate for the exact hostname (free).
#   updates.staging.ryudoku.com   OTA server -> Worker ryudoku-updates-staging

locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  app_repo   = "ryudoku-app"

  # Same zone as production (its stack owns it): change it there too. The staging
  # builds have the hostname inside (ota.json of the app repo).
  domain = "ryudoku.com"
  hosts = {
    updates = "updates.staging.${local.domain}"
  }
  # Deployed by the app repo (ota-server/wrangler.jsonc, env staging).
  workers = {
    updates = "ryudoku-updates-staging"
  }

  # The hostname needs the zone (production stack) and the Worker, and the Worker
  # needs the token and the bucket of this stack. First apply with false, then let
  # staging.yml of the app repo run, then set true and apply again (README of the project).
  workers_deployed = false
}
