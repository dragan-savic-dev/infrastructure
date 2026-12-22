# ---------------------------------------------------------------------------
# CI of the app repo dragan-savic-dev/shaiya-maps-app: staging.yml (PR into
# main: dev client build, EAS preview, staging OTA) and production.yml (push
# on main: store build, production OTA). Both channels publish to the same R2
# bucket behind updates. (below), so it belongs to this stack: one token and
# one set of repo secrets/variables, written here, never by hand.
# What is baked into the native binary at the EAS build (App Links host,
# ota.json URLs) is evaluated on Expo's servers: not from here.
# ---------------------------------------------------------------------------

# OTA bundles of the app (shaiya-maps-app). Its Worker is deployed by wrangler
# (ota-server/wrangler.jsonc there); its hostname is below (updates).
import {
  to = cloudflare_r2_bucket.updates
  id = "3165766ba4fab384d399fbd8c096f77f/shaiya-maps-updates/default"
}

resource "cloudflare_r2_bucket" "updates" {
  account_id = local.account_id
  name       = "shaiya-maps-updates"

  lifecycle {
    prevent_destroy = true
  }
}

# OTA server of the app repo shaiya-maps-app (ota-server/, `npm run ota:deploy`).
# Its wrangler config declares no route: the hostname lives only here.
import {
  to = cloudflare_workers_custom_domain.updates
  id = "3165766ba4fab384d399fbd8c096f77f/b17b6101d7c9b1cd189fe57df3c2c25affddb610"
}

resource "cloudflare_workers_custom_domain" "updates" {
  account_id = local.account_id
  zone_id    = local.zone_id
  hostname   = local.hosts.updates
  service    = local.workers.updates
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

locals {
  app_repo = "shaiya-maps-app"
}

# Token of the app CI: OTA bundles and manifests to R2 (scripts/publish-ota.mjs,
# wrangler r2 object get/put, r2 bulk put).
# ponytail: account-wide R2, not only the updates bucket; scope it if someone else publishes.
resource "cloudflare_account_token" "app_ota" {
  account_id = local.account_id
  name       = "shaiya-maps-app-ota"
  policies = [{
    effect            = "allow"
    permission_groups = [for name in ["Workers R2 Storage Write", "Account Settings Read"] : { id = local.permission[name][0] }]
    resources         = jsonencode({ "com.cloudflare.api.account.${local.account_id}" = "*" })
  }]
}

locals {
  app_variables = {
    CLOUDFLARE_ACCOUNT_ID = local.account_id
    OTA_BUCKET            = cloudflare_r2_bucket.updates.name
    # production.yml: store builds go to the Play internal track by themselves.
    PLAY_AUTO_SUBMIT = "true"
  }
  app_secrets = merge(
    { CLOUDFLARE_API_TOKEN = cloudflare_account_token.app_ota.value },
    nonsensitive(var.EXPO_TOKEN != "") ? { EXPO_TOKEN = var.EXPO_TOKEN } : {},
    nonsensitive(var.OTA_PRIVATE_KEY_BASE64 != "") ? { OTA_PRIVATE_KEY = base64decode(var.OTA_PRIVATE_KEY_BASE64) } : {},
  )
}

# Set by hand before: adopted, not created again (GitHub refuses a duplicate
# variable). Secrets need no import: writing one replaces it.
import {
  for_each = toset(["CLOUDFLARE_ACCOUNT_ID", "PLAY_AUTO_SUBMIT"])
  to       = github_actions_variable.app[each.key]
  id       = "${local.app_repo}:${each.key}"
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
