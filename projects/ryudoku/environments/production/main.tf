locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  app_repo   = "ryudoku-app"
  site_repo  = "ryudoku"

  # The one place the domain is written: every hostname below derives from it.
  domain = "ryudoku.com"
  hosts = {
    site = local.domain
    www  = "www.${local.domain}"
    # OTA manifests of the store builds. Staging has its own (staging/main.tf).
    updates = "updates.${local.domain}"
  }
  # Deployed by the site repo (wrangler.jsonc) and by the app repo (ota-server/wrangler.jsonc).
  workers = {
    site    = "ryudoku-site"
    updates = "ryudoku-updates"
  }

  # A hostname needs its Worker, and the Workers need the token and the bucket of
  # this stack. First apply with false, then deploy the Workers, then set true and
  # apply again (README of the project).
  workers_deployed = true
}
