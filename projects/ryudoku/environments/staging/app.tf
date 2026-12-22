# ---------------------------------------------------------------------------
# CI of the app repo dragan-savic-dev/ryudoku-app, staging.yml (PR into main):
# deploy of the staging OTA server and staging OTA update. Repo variables and
# secrets with the prefix STAGING_, written here, never by hand.
# Not here, because they are not per environment: EXPO_TOKEN, OTA_PRIVATE_KEY and
# CLOUDFLARE_ACCOUNT_ID (production stack, app.tf).
# ponytail: one OTA signing key for both; a second pair if someone else opens PRs.
# ---------------------------------------------------------------------------

# OTA bundles of the staging builds, behind updates.staging. (workers.tf).
resource "cloudflare_r2_bucket" "updates" {
  account_id = local.account_id
  name       = "ryudoku-updates-staging"
}

data "cloudflare_account_api_token_permission_groups_list" "account" {
  account_id = local.account_id
  scope      = "com.cloudflare.api.account"
}

locals {
  permission = { for g in data.cloudflare_account_api_token_permission_groups_list.account.result : g.name => g.id... }
}

# ponytail: account-wide, not per bucket/Worker; scope it if someone else publishes.
resource "cloudflare_account_token" "app_ci" {
  account_id = local.account_id
  name       = "ryudoku-app-staging-ci"
  policies = [{
    effect            = "allow"
    permission_groups = [for name in ["Workers Scripts Write", "Workers R2 Storage Write", "Account Settings Read"] : { id = local.permission[name][0] }]
    resources         = jsonencode({ "com.cloudflare.api.account.${local.account_id}" = "*" })
  }]
}

resource "github_actions_variable" "ota_bucket" {
  repository    = local.app_repo
  variable_name = "STAGING_OTA_BUCKET"
  value         = cloudflare_r2_bucket.updates.name
}

resource "github_actions_secret" "cloudflare_api_token" {
  repository  = local.app_repo
  secret_name = "STAGING_CLOUDFLARE_API_TOKEN"
  value       = cloudflare_account_token.app_ci.value
}
