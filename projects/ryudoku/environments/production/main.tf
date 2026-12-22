locals {
  account_id = "3165766ba4fab384d399fbd8c096f77f"
  app_repo   = "ryudoku-app"

  # The one place the domain is written: every hostname below derives from it.
  domain = "ryudoku.com"
  hosts = {
    site = local.domain
    www  = "www.${local.domain}"
    # OTA manifests of the store builds. Staging has its own (staging/main.tf).
    updates = "updates.${local.domain}"
  }
  # Deployed by the app repo (website/wrangler.jsonc, ota-server/wrangler.jsonc).
  workers = {
    site    = "ryudoku-site"
    updates = "ryudoku-updates"
  }

  # A hostname needs its Worker, and the Workers need the token and the bucket of
  # this stack. First apply with false, then run the workflow `website` of the app
  # repo, then set true and apply again (README of the project).
  workers_deployed = false
}
