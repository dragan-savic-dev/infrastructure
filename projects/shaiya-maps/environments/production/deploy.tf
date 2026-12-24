# ---------------------------------------------------------------------------
# Deploy of the app repo dragan-savic-dev/shaiya-maps, branch main.
# Its .github/workflows/deploy-production.yml builds and deploys both
# production Workers with the PRODUCTION_* repo variables and secrets written
# here: hostnames, Worker names, bindings, secrets. The app repo holds none of
# them, and nothing is typed by hand into GitHub or Cloudflare. A change here
# (rotated token, other active database...) redeploys at once (terraform_data.deploy).
# Repo variables/secrets, not a GitHub environment: environments need GitHub
# Pro on a private repo.
# ---------------------------------------------------------------------------

variable "GITHUB_PUBLISH_TOKEN" {
  description = "PAT shaiya-maps-publish (Actions write on shaiya-maps): the backoffice Publish button runs deploy-production.yml with it."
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
  # The app's deploy workflow of this environment (also run by its Pubblica button).
  dispatch_url = "https://api.github.com/repos/dragan-savic-dev/${local.repo}/actions/workflows/deploy-production.yml/dispatches"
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

locals {
  # WRANGLER_*: the per-environment part of the app's wrangler configs, laid
  # over them by deploy-production.yml (scripts/wrangler-env.mjs) before build and deploy.
  github_variables = {
    CLOUDFLARE_ACCOUNT_ID  = local.account_id
    NEXT_PUBLIC_SITE_URL   = "https://${local.hosts.site}"
    NEXT_PUBLIC_ASSETS_URL = "https://${local.hosts.assets}"
    BETTER_AUTH_URL        = "https://${local.hosts.studio}"
    R2_CACHE_BUCKET        = cloudflare_r2_bucket.cache.name
    # Umami Cloud site of this domain: production only, so staging visits never count.
    NEXT_PUBLIC_UMAMI_WEBSITE_ID = "3cb0b755-dbe5-4779-bf06-424456b46bac"
    WRANGLER_BACKOFFICE = jsonencode({
      name = local.workers.backoffice
      vars = {
        BETTER_AUTH_URL     = "https://${local.hosts.studio}"
        DEPLOY_REF          = local.branch
        DEPLOY_DISPATCH_URL = local.dispatch_url
        # Sender of the backoffice emails (Email Sending domain = the zone).
        EMAIL_FROM = "no-reply@${local.domain}"
      }
      r2_buckets = [
        { binding = "NEXT_INC_CACHE_R2_BUCKET", bucket_name = cloudflare_r2_bucket.cache.name },
        { binding = "STORAGE", bucket_name = cloudflare_r2_bucket.storage.name, jurisdiction = "eu" },
      ]
    })
    WRANGLER_SITE = jsonencode({
      name = local.workers.site
      d1_databases = [
        { binding = "HITS_DB", database_name = cloudflare_d1_database.buffer.name, database_id = cloudflare_d1_database.buffer.uuid },
      ]
      # The hourly drain updates the votes in data/sponsors.json.
      r2_buckets = [
        { binding = "STORAGE", bucket_name = cloudflare_r2_bucket.storage.name, jurisdiction = "eu" },
      ]
    })
  }
}

resource "github_actions_variable" "this" {
  for_each      = local.github_variables
  repository    = local.repo
  variable_name = "PRODUCTION_${each.key}"
  value         = each.value
}

resource "github_actions_secret" "this" {
  for_each    = local.github_secrets
  repository  = local.repo
  secret_name = "PRODUCTION_${each.key}"
  value       = each.value
}

# Runs deploy-production.yml on main whenever what it reads changes. GITHUB_TOKEN: the
# github context (Actions write on the app repos).
resource "terraform_data" "deploy" {
  triggers_replace = [sha256(jsonencode(local.github_secrets)), local.github_variables]
  depends_on       = [github_actions_secret.this, github_actions_variable.this]

  # 404: deploy-production.yml not on main yet. Not an error: the merge that brings it
  # deploys with these values.
  provisioner "local-exec" {
    command = <<-EOT
      code=$(curl -sS -o /dev/null -w '%%{http_code}' -X POST -H "Authorization: Bearer $GITHUB_TOKEN" -H 'Accept: application/vnd.github+json' -d '{"ref":"${local.branch}"}' ${local.dispatch_url})
      case "$code" in
        204) echo "deploy-production.yml started on ${local.branch}" ;;
        404) echo "WARNING: deploy-production.yml not on ${local.branch} yet (HTTP 404): the merge that brings it deploys" ;;
        *) echo "deploy-production.yml dispatch failed: HTTP $code" >&2; exit 1 ;;
      esac
    EOT
  }
}
