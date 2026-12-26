# ---------------------------------------------------------------------------
# Deploy of the app repo dragan-savic-dev/shaiya-maps, branch staging
# (flow: dev, local only -> PR into staging -> PR into main).
# Its .github/workflows/deploy-staging.yml builds and deploys both
# staging Workers with the STAGING_* repo variables and secrets written here:
# hostnames, Worker names, bindings, secrets. The app repo holds none of them,
# and nothing is typed by hand into GitHub or Cloudflare. A change here
# redeploys staging at once (terraform_data.deploy).
# Repo variables/secrets, not a GitHub environment: environments need GitHub
# Pro on a private repo.
# ---------------------------------------------------------------------------

variable "GITHUB_PUBLISH_TOKEN" {
  description = "PAT shaiya-maps-publish (Actions write on shaiya-maps): the backoffice Publish button runs deploy-staging.yml with it."
  type        = string
  sensitive   = true
}

locals {
  repo   = "shaiya-maps"
  branch = "staging"
  # The app's deploy workflow of this environment (also run by its Pubblica button).
  dispatch_url = "https://api.github.com/repos/dragan-savic-dev/${local.repo}/actions/workflows/deploy-staging.yml/dispatches"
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

locals {
  # WRANGLER_*: the per-environment part of the app's wrangler configs, laid
  # over them by deploy-staging.yml (scripts/wrangler-env.mjs) before build and deploy.
  github_variables = {
    CLOUDFLARE_ACCOUNT_ID  = local.account_id
    NEXT_PUBLIC_SITE_URL   = "https://${local.hosts.site}"
    NEXT_PUBLIC_ASSETS_URL = "https://${local.hosts.assets}"
    BETTER_AUTH_URL        = "https://${local.hosts.studio}"
    R2_CACHE_BUCKET        = cloudflare_r2_bucket.cache.name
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
      # No crons on staging: the free plan has five for the whole account. So the views
      # and clicks of the sponsors stay in the D1 buffer.
      triggers = { crons = [] }
      r2_buckets = [
        { binding = "STORAGE", bucket_name = cloudflare_r2_bucket.storage.name, jurisdiction = "eu" },
      ]
    })
  }
}

resource "github_actions_variable" "this" {
  for_each      = local.github_variables
  repository    = local.repo
  variable_name = "STAGING_${each.key}"
  value         = each.value
}

resource "github_actions_secret" "this" {
  for_each    = local.github_secrets
  repository  = local.repo
  secret_name = "STAGING_${each.key}"
  value       = each.value
}

# Runs deploy-staging.yml on staging whenever what it reads changes. GITHUB_TOKEN: the
# github context (Actions write on the app repos).
resource "terraform_data" "deploy" {
  triggers_replace = [sha256(jsonencode(local.github_secrets)), local.github_variables]
  depends_on       = [github_actions_secret.this, github_actions_variable.this]

  # 404: deploy-staging.yml not dispatchable yet (it must be on the default branch,
  # main). Not an error: the push that brings it deploys with these values.
  provisioner "local-exec" {
    command = <<-EOT
      code=$(curl -sS -o /dev/null -w '%%{http_code}' -X POST -H "Authorization: Bearer $GITHUB_TOKEN" -H 'Accept: application/vnd.github+json' -d '{"ref":"${local.branch}"}' ${local.dispatch_url})
      case "$code" in
        204) echo "deploy-staging.yml started on ${local.branch}" ;;
        404) echo "WARNING: deploy-staging.yml not dispatchable yet (HTTP 404): the next push to ${local.branch} deploys" ;;
        *) echo "deploy-staging.yml dispatch failed: HTTP $code" >&2; exit 1 ;;
      esac
    EOT
  }
}
