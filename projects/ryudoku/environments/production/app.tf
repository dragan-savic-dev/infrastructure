# ---------------------------------------------------------------------------
# CI of the app repo dragan-savic-dev/ryudoku-app: production.yml (push on main:
# store build, production OTA) and ota-server.yml (OTA server Worker). Repo
# secrets and variables, written here, never by hand. staging.yml uses EXPO_TOKEN,
# OTA_PRIVATE_KEY and CLOUDFLARE_ACCOUNT_ID too; the rest it needs is in the staging stack.
# ---------------------------------------------------------------------------

# OTA bundles of the store builds, behind updates. (workers.tf).
resource "cloudflare_r2_bucket" "updates" {
  account_id = local.account_id
  name       = "ryudoku-updates"

  lifecycle {
    prevent_destroy = true
  }
}

# Values only their owner has. Empty = the repo keeps the secret it already has.
variable "EXPO_TOKEN" {
  description = "Expo access token of the project owner (EAS build/update/submit in the app CI)."
  type        = string
  sensitive   = true
  default     = ""
}

# Base64 because a Spacelift variable is one line: a PEM would lose its newlines.
variable "OTA_PRIVATE_KEY_BASE64" {
  description = "Base64 of the PEM of the OTA code-signing key. Its certificate (cert.pem) is in every installed app: never a new key here."
  type        = string
  sensitive   = true
  default     = ""
}

data "cloudflare_account_api_token_permission_groups_list" "account" {
  account_id = local.account_id
  scope      = "com.cloudflare.api.account"
}

locals {
  permission = { for g in data.cloudflare_account_api_token_permission_groups_list.account.result : g.name => g.id... }
}

# Token of the app CI and of the site CI: OTA bundles to R2 (scripts/publish-ota.mjs)
# and deploy of the two Workers.
# ponytail: account-wide, not per bucket/Worker; scope it if someone else publishes.
resource "cloudflare_account_token" "app_ci" {
  account_id = local.account_id
  name       = "ryudoku-app-ci"
  policies = [{
    effect            = "allow"
    permission_groups = [for name in ["Workers Scripts Write", "Workers R2 Storage Write", "Account Settings Read"] : { id = local.permission[name][0] }]
    resources         = jsonencode({ "com.cloudflare.api.account.${local.account_id}" = "*" })
  }]
}

locals {
  app_variables = {
    CLOUDFLARE_ACCOUNT_ID = local.account_id
    OTA_BUCKET            = cloudflare_r2_bucket.updates.name
    # production.yml: store builds go to the Play internal track by themselves. EAS has
    # the Google service account, and the first build (1.1.0) is on Play since 2026-12-23.
    PLAY_AUTO_SUBMIT = "true"
  }
  app_secrets = merge(
    { CLOUDFLARE_API_TOKEN = cloudflare_account_token.app_ci.value },
    nonsensitive(var.EXPO_TOKEN != "") ? { EXPO_TOKEN = var.EXPO_TOKEN } : {},
    nonsensitive(var.OTA_PRIVATE_KEY_BASE64 != "") ? { OTA_PRIVATE_KEY = base64decode(var.OTA_PRIVATE_KEY_BASE64) } : {},
  )
}

resource "github_actions_variable" "app" {
  for_each      = local.app_variables
  repository    = local.app_repo
  variable_name = each.key
  value         = each.value
}

resource "github_actions_secret" "app" {
  for_each    = local.app_secrets
  repository  = local.app_repo
  secret_name = each.key
  value       = each.value
}

# CI of the site repo dragan-savic-dev/ryudoku: deploy.yml (push on main) deploys the
# Worker ryudoku-site. Nothing else goes there: no Expo token, no OTA key.
resource "github_actions_variable" "site_account" {
  repository    = local.site_repo
  variable_name = "CLOUDFLARE_ACCOUNT_ID"
  value         = local.account_id
}

resource "github_actions_secret" "site_token" {
  repository  = local.site_repo
  secret_name = "CLOUDFLARE_API_TOKEN"
  value       = cloudflare_account_token.app_ci.value
}
