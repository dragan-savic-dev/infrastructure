# Spacelift

Spacelift runs plan/apply and holds the **state** and the **secrets** of this
platform. Free tier: 2 users, 1 public worker, OpenTofu supported.
Account: `dragansavic.app.spacelift.io`.

There is no `backend` in the environments: Spacelift holds the state.
There is no GitHub Actions workflow for the infra: Spacelift runs it via the VCS integration.

## Organization

One **space per project** (child of `root`, inherits). A context attaches itself
to the stacks that carry its label (`autoattach:<label>` on the context, `<label>` on the stack).

| Space | Context | Label | Content |
| --- | --- | --- | --- |
| `root` | `github` | `autoattach:github` | `GITHUB_TOKEN` (PAT `infrastructure`: Actions, Secrets and Variables RW on `shaiya-maps`, `shaiya-maps-app`, `ryudoku-app`, `ryudoku`, `ryudoku-backend`), `GITHUB_OWNER` |
| `ryudoku` | `ryudoku` | `autoattach:ryudoku` | `CLOUDFLARE_API_TOKEN` (account token `spacelift-ryudoku`), `TF_VAR_EXPO_TOKEN` (Expo token `ryudoku-app-ci`), `TF_VAR_OTA_PRIVATE_KEY_BASE64` |
| `savic-service` | `savic-service-cloudflare` | (attached to the stack) | `CLOUDFLARE_API_TOKEN` (token `spacelift-savic-service`) |
| `shaiya-maps` | `shaiya-maps-cloudflare` | `autoattach:shaiya-maps` | `CLOUDFLARE_API_TOKEN` (account token `spacelift-shaiya-maps`) |
| `shaiya-maps` | `shaiya-maps-neon` | `autoattach:shaiya-maps` | `NEON_API_KEY` (org key `spacelift-infrastructure`) |
| `shaiya-maps` | `shaiya-maps` | `autoattach:shaiya-maps` | `TF_VAR_GITHUB_PUBLISH_TOKEN` (PAT `shaiya-maps-publish`: Actions RW on `shaiya-maps`) |

In `root` only what is really shared. Token and context names carry the project name.
Env vars always UPPERCASE, also after `TF_VAR_` (the `variable`s are declared uppercase).
What OpenTofu can generate (deploy tokens, R2 keys, connection strings, staging
secrets) does not go into the contexts.

Production only (not staging): context `shaiya-maps-production` in the `shaiya-maps` space,
attached by hand to the `shaiya-maps-production` stack. App CI (`app.tf`):
`TF_VAR_EXPO_TOKEN` (Expo token `shaiya-maps-app-ci`), `TF_VAR_OTA_PRIVATE_KEY_BASE64`. Only
when a production secret that only the Workers hold has to be replaced:
`TF_VAR_BETTER_AUTH_SECRET`, `TF_VAR_ANALYTICS_SALT`,
`TF_VAR_FCM_SERVICE_ACCOUNT`, `TF_VAR_SENTRY_DSN`, `TF_VAR_SENTRY_AUTH_TOKEN`.

## Stacks

All: repo `dragan-savic-dev/infrastructure`, branch `main`, OpenTofu 1.13, manual apply
(no autodeploy), protect from deletion.

| Stack | Space | Label | Project root |
| --- | --- | --- | --- |
| `ryudoku-production` | `ryudoku` | `ryudoku`, `github` | `projects/ryudoku/environments/production` |
| `ryudoku-staging` | `ryudoku` | `ryudoku`, `github` | `projects/ryudoku/environments/staging` |
| `savic-service-production` | `savic-service` | `savic-service` | `projects/savic-service/environments/production` |
| `shaiya-maps-production` | `shaiya-maps` | `shaiya-maps`, `github` | `projects/shaiya-maps/environments/production` |
| `shaiya-maps-staging` | `shaiya-maps` | `shaiya-maps`, `github` | `projects/shaiya-maps/environments/staging` |

Token `spacelift-ryudoku` (account token, no expiry): whole account Workers Scripts, Workers
R2 Storage, D1, Account API Tokens (Edit), Account Settings (Read); all zones Zone, DNS, Zone
Settings, SSL, Workers Routes (Edit). All zones because it creates its own.

Token `spacelift-shaiya-maps` (account token, no expiry): whole account Workers
Scripts, Workers R2 Storage, D1, Account API Tokens, Email Sending (Edit), Account Settings
(Read); zone `shaiyamaps.com` Zone, DNS, Zone Settings, Zone WAF, Cache Settings, SSL,
Workers Routes (Edit). Account API Tokens is needed to create the per-environment deploy tokens.
A missing permission shows up as a 403 error in the plan.

## Flow

- Push / PR touching the stack's folder → Spacelift runs `plan`.
- `apply` only after manual confirmation in the UI (or via policy).

## ID discovery (DNS + custom domains)

Needed to write the `import {}` blocks. Run it as a **task** on the stack
(it uses the context's token, nothing gets committed):

```sh
curl -s "https://api.cloudflare.com/client/v4/zones/0d5fd37d001cad3d7c3bb64a94b80f65/dns_records?per_page=100" \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" | jq '.result[] | {id,type,name,content,proxied}'

curl -s "https://api.cloudflare.com/client/v4/accounts/3165766ba4fab384d399fbd8c096f77f/workers/domains" \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" | jq '.result[] | select(.service=="savic-service") | {id,hostname,zone_name}'
```

The IDs (not secret) then go into the `import {}` blocks of the HCL files.

## Secrets

They live in Spacelift (context or stack env var), never in the repo. No R2 bucket/token
for the state. GitHub gets secrets and variables only from OpenTofu (repo-level,
`STAGING_*` / `PRODUCTION_*` of the app repos, for the deploy): never written by hand in
GitHub. No GitHub environments: on private repos they need GitHub Pro.
