# STAGING of the app and of its backend: own OTA updates, own API and database. Free tier only.
# The site has no staging: ryudoku.com is production only. The zone is owned by the
# production stack: staging only adds hostnames to it.
#
# Hostname: environment as its own subdomain level, never hyphens. A Worker custom
# domain gets its own certificate for the exact hostname (free).
#   updates.staging.ryudoku.com   OTA server -> Worker ryudoku-updates-staging
#   api.staging.ryudoku.com       backend -> Worker ryudoku-api-staging

locals {
  account_id   = "3165766ba4fab384d399fbd8c096f77f"
  app_repo     = "ryudoku-app"
  backend_repo = "ryudoku-backend"

  # Same zone as production (its stack owns it): change it there too. The staging
  # builds have the hostnames inside (ota.json and src/constants/config.ts of the app repo).
  domain = "ryudoku.com"
  hosts = {
    updates = "updates.staging.${local.domain}"
    api     = "api.staging.${local.domain}"
  }
  # Deployed by the app repo (ota-server/wrangler.jsonc) and by the backend repo
  # (api/wrangler.jsonc), env staging.
  workers = {
    updates = "ryudoku-updates-staging"
    api     = "ryudoku-api-staging"
  }

  # The hostname needs the zone (production stack) and the Worker, and the Worker
  # needs the token and the bucket of this stack. First apply with false, then let
  # staging.yml of the app repo run, then set true and apply again (README of the project).
  workers_deployed = true
  # The same for the backend: true once its deploy.yml has run on a pull request.
  api_deployed = false
}
