# ---------------------------------------------------------------------------
# Deploy of the app repo dragan-savic-dev/shaiya-maps, branch main.
# Its .github/workflows/deploy.yml (job "production") builds and deploys both
# production Workers with the PRODUCTION_* repo secrets written here: nothing
# is typed by hand into GitHub or Cloudflare. A change here (new secret,
# rotated token, other active database) redeploys at once (terraform_data.deploy).
# Repo secrets, not a GitHub environment: environments need GitHub Pro on a
# private repo.
# ---------------------------------------------------------------------------

variable "GITHUB_PUBLISH_TOKEN" {
  description = "PAT shaiya-maps-publish (Actions write on shaiya-maps): the backoffice Publish button runs deploy.yml with it."
  type        = string
  sensitive   = true
}

# Existing Worker secrets whose value only the Workers hold. Empty = the
# Worker keeps its current one; set TF_VAR_<NAME> to replace it.
variable "BETTER_AUTH_SECRET" {
  type      = string
  sensitive = true
  default   = ""
}

variable "ANALYTICS_SALT" {
  type      = string
  sensitive = true
  default   = ""
}

variable "FCM_SERVICE_ACCOUNT" {
  type      = string
  sensitive = true
  default   = ""
}

variable "SENTRY_DSN" {
  type      = string
  sensitive = true
  default   = ""
}

variable "SENTRY_AUTH_TOKEN" {
  description = "Sentry token for the backoffice source maps (scripts/deploy-admin.mjs). Empty = no upload."
  type        = string
  sensitive   = true
  default     = ""
}

locals {
  repo   = "shaiya-maps"
  branch = "main"
  active = neon_project.db[local.active_database]
}

data "cloudflare_account_api_token_permission_groups_list" "account" {
  account_id = local.account_id
  scope      = "com.cloudflare.api.account"
}

locals {
  permission = { for g in data.cloudflare_account_api_token_permission_groups_list.account.result : g.name => g.id... }
}

# Token of the production deploys: wrangler/OpenNext deploy, R2 cache fill and
# prune (its id + sha256 are the R2 S3 keys), D1 schema.
# ponytail: account-wide, not per Worker/bucket; scope it if someone else deploys.
resource "cloudflare_account_token" "deploy" {
  account_id = local.account_id
  name       = "shaiya-maps-production-deploy"
  policies = [{
    effect            = "allow"
    permission_groups = [for name in ["Workers Scripts Write", "Workers R2 Storage Write", "D1 Write", "Account Settings Read"] : { id = local.permission[name][0] }]
    resources         = jsonencode({ "com.cloudflare.api.account.${local.account_id}" = "*" })
  }]
}

locals {
  # *_SECRETS: Worker secrets as JSON, for `wrangler secret bulk` (the workflow
  # drops empty values, so an unset one leaves the Worker's secret as it is).
  # ponytail: no STANDBY_DATABASE_URL until the standby is set up again
  # (`npm run db:peer -- setup`); the migrations then must reach it too.
  # No SENTRY_AUTH_TOKEN secret when unset: deploy-admin.mjs then skips the upload.
  github_secrets = merge(nonsensitive(var.SENTRY_AUTH_TOKEN != "") ? { SENTRY_AUTH_TOKEN = var.SENTRY_AUTH_TOKEN } : {}, {
    CLOUDFLARE_API_TOKEN = cloudflare_account_token.deploy.value
    R2_ACCESS_KEY_ID     = cloudflare_account_token.deploy.id
    R2_SECRET_ACCESS_KEY = sha256(cloudflare_account_token.deploy.value)
    DATABASE_URL         = local.active.connection_uri
    BACKOFFICE_SECRETS = jsonencode({
      ANALYTICS_DATABASE_URL = local.active.connection_uri_pooler
      GITHUB_PUBLISH_TOKEN   = var.GITHUB_PUBLISH_TOKEN
      BETTER_AUTH_SECRET     = var.BETTER_AUTH_SECRET
      FCM_SERVICE_ACCOUNT    = var.FCM_SERVICE_ACCOUNT
      SENTRY_DSN             = var.SENTRY_DSN
    })
    SITE_SECRETS = jsonencode({
      ANALYTICS_DATABASE_URL = local.active.connection_uri_pooler
      ANALYTICS_SALT         = var.ANALYTICS_SALT
    })
  })
}

resource "github_actions_secret" "this" {
  for_each    = local.github_secrets
  repository  = local.repo
  secret_name = "PRODUCTION_${each.key}"
  value       = each.value
}

# Runs deploy.yml on main whenever what it reads changes. GITHUB_TOKEN: the
# github context (Actions write on the app repos).
resource "terraform_data" "deploy" {
  triggers_replace = [sha256(jsonencode(local.github_secrets))]
  depends_on       = [github_actions_secret.this]

  provisioner "local-exec" {
    command = "curl -fsS -X POST -H \"Authorization: Bearer $GITHUB_TOKEN\" -H 'Accept: application/vnd.github+json' -d '{\"ref\":\"${local.branch}\"}' https://api.github.com/repos/dragan-savic-dev/${local.repo}/actions/workflows/deploy.yml/dispatches"
  }
}
