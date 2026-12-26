locals {
  account_id   = "3165766ba4fab384d399fbd8c096f77f"
  app_repo     = "ryudoku-app"
  site_repo    = "ryudoku"
  backend_repo = "ryudoku-backend"

  # The one place the domain is written: every hostname below derives from it.
  domain = "ryudoku.com"
  hosts = {
    site = local.domain
    www  = "www.${local.domain}"
    # OTA manifests of the store builds. Staging has its own (staging/main.tf).
    updates = "updates.${local.domain}"
    # Accounts, saves and leaderboard. The app has it in src/constants/config.ts.
    api = "api.${local.domain}"
  }
  # Deployed by the site repo (wrangler.jsonc), by the app repo (ota-server/wrangler.jsonc) and
  # by the backend repo (api/wrangler.jsonc).
  workers = {
    site    = "ryudoku-site"
    updates = "ryudoku-updates"
    api     = "ryudoku-api"
  }

  # A hostname needs its Worker, and the Workers need the token and the bucket of
  # this stack. First apply with false, then deploy the Workers, then set true and
  # apply again (README of the project).
  workers_deployed = true
  # The same for the backend: true once its deploy.yml has run on main.
  api_deployed = false
}
