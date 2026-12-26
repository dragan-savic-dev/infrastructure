# ---------------------------------------------------------------------------
# Staging of the backend: repo dragan-savic-dev/ryudoku-backend, Worker ryudoku-api-staging.
# Its deploy.yml (pull request into main) applies the migrations and deploys it. Repo
# variables and secrets with the prefix STAGING_, written here, never by hand.
# CLOUDFLARE_ACCOUNT_ID is in the production stack (backend.tf).
# ---------------------------------------------------------------------------

resource "cloudflare_d1_database" "game" {
  account_id = local.account_id
  name       = "ryudoku-staging"
  # As production: it can only be decided when the database is created.
  jurisdiction = "eu"
  read_replication = {
    mode = "disabled"
  }
}

resource "random_password" "token_secret" {
  length  = 64
  special = false
}

# ponytail: account-wide, not per Worker/database; scope it if someone else deploys.
resource "cloudflare_account_token" "backend_ci" {
  account_id = local.account_id
  name       = "ryudoku-backend-staging-ci"
  policies = [{
    effect            = "allow"
    permission_groups = [for name in ["Workers Scripts Write", "D1 Write", "Account Settings Read"] : { id = local.permission[name][0] }]
    resources         = jsonencode({ "com.cloudflare.api.account.${local.account_id}" = "*" })
  }]
}

resource "github_actions_variable" "backend" {
  repository    = local.backend_repo
  variable_name = "STAGING_D1_ID"
  value         = cloudflare_d1_database.game.uuid
}

resource "github_actions_secret" "backend" {
  for_each = {
    STAGING_CLOUDFLARE_API_TOKEN = cloudflare_account_token.backend_ci.value
    STAGING_TOKEN_SECRET         = random_password.token_secret.result
  }
  repository  = local.backend_repo
  secret_name = each.key
  value       = each.value
}
