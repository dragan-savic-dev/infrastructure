# ---------------------------------------------------------------------------
# Backend of the game: accounts, saves, leaderboard. Repo dragan-savic-dev/ryudoku-backend,
# Worker ryudoku-api. Its deploy.yml (push on main) applies the migrations and deploys it.
# Repo secrets and variables, written here, never by hand. Staging has its own of everything.
# ---------------------------------------------------------------------------

resource "cloudflare_d1_database" "game" {
  account_id = local.account_id
  name       = "ryudoku"
  # The players' data stays in the EU: it can only be decided when the database is created.
  jurisdiction = "eu"
  read_replication = {
    mode = "disabled"
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Signs the token every phone keeps. With another one the guests lose their account.
resource "random_password" "token_secret" {
  length  = 64
  special = false

  lifecycle {
    prevent_destroy = true
  }
}

# ponytail: account-wide, not per Worker/database; scope it if someone else deploys.
resource "cloudflare_account_token" "backend_ci" {
  account_id = local.account_id
  name       = "ryudoku-backend-ci"
  policies = [{
    effect            = "allow"
    permission_groups = [for name in ["Workers Scripts Write", "D1 Write", "Account Settings Read"] : { id = local.permission[name][0] }]
    resources         = jsonencode({ "com.cloudflare.api.account.${local.account_id}" = "*" })
  }]
}

# CLOUDFLARE_ACCOUNT_ID is for staging too.
resource "github_actions_variable" "backend" {
  for_each = {
    CLOUDFLARE_ACCOUNT_ID = local.account_id
    D1_ID                 = cloudflare_d1_database.game.uuid
  }
  repository    = local.backend_repo
  variable_name = each.key
  value         = each.value
}

resource "github_actions_secret" "backend" {
  for_each = {
    CLOUDFLARE_API_TOKEN = cloudflare_account_token.backend_ci.value
    TOKEN_SECRET         = random_password.token_secret.result
  }
  repository  = local.backend_repo
  secret_name = each.key
  value       = each.value
}
