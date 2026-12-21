# ---------------------------------------------------------------------------
# Deploy of the app repo dragan-savic-dev/shaiya-maps, branch dev.
# Its .github/workflows/deploy.yml (job "staging") builds and deploys both
# staging Workers with the STAGING_* repo secrets written here: nothing is
# typed by hand into GitHub or Cloudflare. A change here (new secret, rotated
# token) redeploys staging at once (terraform_data.deploy).
# Repo secrets, not a GitHub environment: environments need GitHub Pro on a
# private repo.
# ---------------------------------------------------------------------------

variable "GITHUB_PUBLISH_TOKEN" {
  description = "PAT shaiya-maps-publish (Actions write on shaiya-maps): the backoffice Publish button runs deploy.yml with it."
  type        = string
  sensitive   = true
}

locals {
  repo   = "shaiya-maps"
  branch = "dev"
}

data "cloudflare_account_api_token_permission_groups_list" "account" {
  account_id = local.account_id
  scope      = "com.cloudflare.api.account"
}

locals {
  permission = { for g in data.cloudflare_account_api_token_permission_groups_list.account.result : g.name => g.id... }
}

# Token of the staging deploys: wrangler/OpenNext deploy, R2 cache fill and
# prune (its id + sha256 are the R2 S3 keys), D1 schema.
# ponytail: account-wide, not per Worker/bucket; scope it if someone else deploys.
resource "cloudflare_account_token" "deploy" {
  account_id = local.account_id
  name       = "shaiya-maps-staging-deploy"
  policies = [{
    effect            = "allow"
    permission_groups = [for name in ["Workers Scripts Write", "Workers R2 Storage Write", "D1 Write", "Account Settings Read"] : { id = local.permission[name][0] }]
    resources         = jsonencode({ "com.cloudflare.api.account.${local.account_id}" = "*" })
  }]
}

# Staging has its own values: nothing of production is reused.
resource "random_password" "better_auth_secret" {
  length  = 48
  special = false
}

resource "random_password" "analytics_salt" {
  length  = 32
  special = false
}

locals {
  # *_SECRETS: Worker secrets as JSON, for `wrangler secret bulk` (the workflow
  # drops empty values, so an unset one leaves the Worker's secret as it is).
  github_secrets = {
    CLOUDFLARE_API_TOKEN = cloudflare_account_token.deploy.value
    R2_ACCESS_KEY_ID     = cloudflare_account_token.deploy.id
    R2_SECRET_ACCESS_KEY = sha256(cloudflare_account_token.deploy.value)
    DATABASE_URL         = neon_project.db.connection_uri
    BACKOFFICE_SECRETS = jsonencode({
      ANALYTICS_DATABASE_URL = neon_project.db.connection_uri_pooler
      BETTER_AUTH_SECRET     = random_password.better_auth_secret.result
      GITHUB_PUBLISH_TOKEN   = var.GITHUB_PUBLISH_TOKEN
    })
    SITE_SECRETS = jsonencode({
      ANALYTICS_DATABASE_URL = neon_project.db.connection_uri_pooler
      ANALYTICS_SALT         = random_password.analytics_salt.result
    })
  }
}

resource "github_actions_secret" "this" {
  for_each    = local.github_secrets
  repository  = local.repo
  secret_name = "STAGING_${each.key}"
  value       = each.value
}

# Runs deploy.yml on dev whenever what it reads changes. GITHUB_TOKEN: the
# github context (Actions write on the app repos).
resource "terraform_data" "deploy" {
  triggers_replace = [sha256(jsonencode(local.github_secrets))]
  depends_on       = [github_actions_secret.this]

  provisioner "local-exec" {
    command = "curl -fsS -X POST -H \"Authorization: Bearer $GITHUB_TOKEN\" -H 'Accept: application/vnd.github+json' -d '{\"ref\":\"${local.branch}\"}' https://api.github.com/repos/dragan-savic-dev/${local.repo}/actions/workflows/deploy.yml/dispatches"
  }
}
