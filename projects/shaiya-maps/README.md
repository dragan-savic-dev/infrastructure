# ShaiyaMaps — infrastructure

Three pieces, one project:

- **Site** `shaiyamaps.com` → Worker `shaiya-maps-site` (repo `shaiya-maps`, `wrangler.site.jsonc`)
- **Backoffice** `studio.shaiyamaps.com` → Worker `shaiya-maps` (repo `shaiya-maps`, `wrangler.jsonc`)
- **App** Android/Expo (repo `shaiya-maps-app`): static data exported from the DB, no
  backend calls. It uses only the OTA `updates.shaiyamaps.com` (Worker `shaiya-maps-updates`
  + R2 `shaiya-maps-updates`), the site's deep links and the FCM pushes sent by the backoffice.
  Same zone, same stack: no runtime link to add.

## What OpenTofu manages

| | production (import) | staging (new) |
| --- | --- | --- |
| Zone `shaiyamaps.com`, Zoho/verification DNS, zone settings, cache ruleset + WAF, Email Sending | ✓ | shared (the zone's) |
| R2 cache / storage EU + custom domain + CORS | ✓ | `-staging`, `assets.staging.shaiyamaps.com` |
| R2 updates (app OTA) | ✓ | shared: the app already has the `/staging` channel |
| D1 impression buffer | ✓ | `database-shaiya-buffer-staging` |
| Worker custom domains | `shaiyamaps.com`, `studio.`, `updates.` (app OTA) | `staging.`, `studio.staging.` |
| Neon | 2 Free projects (active + standby) | project `Shaiya Maps Staging` |
| Deploy (`deploy.tf`): Cloudflare token, GitHub variables and secrets | `PRODUCTION_*` ← `main` | `STAGING_*` ← `staging` |
| Noindex studio + staging (zone rule `response_headers`) | ✓ (staging hosts too) | — |
| App CI `shaiya-maps-app` (`app.tf`): OTA token, repo variables and secrets | ✓ (both OTA channels) | — |

## Deploy of site and backoffice

Hosts and Worker names are `local.hosts` / `local.workers` in `main.tf` of each environment:
the custom domains (`storage.tf`, `workers.tf`, `app.tf`) and `deploy.tf` use them. The app
repo holds none of them.

`deploy.tf` writes into the `shaiya-maps` repo (prefix `STAGING_`/`PRODUCTION_`; no
GitHub environment: on private repos it needs Pro) everything
`.github/workflows/deploy-<env>.yml` needs:
- **variables**: account, public URLs (`NEXT_PUBLIC_SITE_URL`, `NEXT_PUBLIC_ASSETS_URL`,
  `BETTER_AUTH_URL`), cache bucket, and `WRANGLER_BACKOFFICE` / `WRANGLER_SITE`: Worker name,
  vars, R2/D1 bindings, which the workflow lays over `wrangler*.jsonc` (`scripts/wrangler-env.mjs`;
  in the repo those files hold only local development values);
- **secrets**: Cloudflare deploy token (created here, one per environment), DB URL for build and
  migrations, and the Worker secrets as JSON (`BACKOFFICE_SECRETS`, `SITE_SECRETS`) that the
  workflow passes to `wrangler secret bulk`.

If one of these values changes, the apply starts the workflow at once (`terraform_data.deploy`).
A 404 there is not an error: `deploy-<env>.yml` is not on `main` yet (GitHub requires it for the
dispatch), and the push that brings it there does the deploy. The workflow also runs on every push to
`staging`/`main` and from the backoffice "Pubblica" button; a job is skipped until its variables
exist.

Production secrets that only the Workers hold (`BETTER_AUTH_SECRET`, `ANALYTICS_SALT`,
`FCM_SERVICE_ACCOUNT`, `SENTRY_DSN`): if `TF_VAR_<NAME>` is empty the Worker keeps its own.
To replace one, put it in the Spacelift context `shaiya-maps-production`. Staging generates
its own (`random_password`) and has neither FCM nor Sentry.

## App CI (`shaiya-maps-app`)

`production/app.tf` writes the repo secrets and variables used by `staging.yml` and
`production.yml` (no prefix: one OTA bucket for both channels): `CLOUDFLARE_API_TOKEN`
(token `shaiya-maps-app-ota`, R2 only), `CLOUDFLARE_ACCOUNT_ID`, `OTA_BUCKET`, `PLAY_AUTO_SUBMIT`.
`EXPO_TOKEN` and `OTA_PRIVATE_KEY` only the user has: `TF_VAR_EXPO_TOKEN` and
`TF_VAR_OTA_PRIVATE_KEY_BASE64` (base64 of the PEM: a Spacelift variable is a single line) in the
context `shaiya-maps-production`; empty, the repo keeps its own. The OTA key never
changes (its `cert.pem` is in every installed app). What ends up in the binary
(App Links host, `ota.json` URLs) is evaluated by EAS on its servers: it stays in the app repo.

## What stays outside (and where it lives)

- **Worker code, crons, observability**: `wrangler*.jsonc` in the app repo (names, bindings
  and vars come from `deploy.tf` instead).
  Staging has no crons: `staging/deploy.tf` turns them off.
  App: `npm run ota:deploy` (OTA Worker; its custom domain is in `production/app.tf`).
- **Schema**: Drizzle (`npm run db:migrate`) on each Neon project; D1 from `src/edge/d1-schema.sql`.
- **Data** (Neon/D1 rows, R2 files): backups, not infrastructure.
- **Expo/EAS, Play Console, Firebase (FCM), Zoho Mail, Sentry, Umami**: config already in the app
  repos (`eas.json`, `app.config.ts`) or no OpenTofu provider.

## Cache

Only the R2 domains `assets.` / `assets.staging.` go through the zone cache: the Workers (site,
studio, updates) and their static assets answer before the zone cache. Ruleset
`cache` in production: versioned files (`?v=`, random names) 1 year edge + browser, JSON
rewritten in place 60 s, 4xx 60 s, 5xx never. Smart Tiered Cache on (Free). The site already
has `_headers` (`/_next/static/*` immutable) and the service worker (cache-first on assets).

## Multi-DB (failover)

`local.databases` in `production/database.tf`: one Neon Free project per line, each with its own
quota. The active one is `local.active_database`: it goes to build, migrations and the
Workers' `ANALYTICS_DATABASE_URL`. Switch: `npm run db:peer -- sync` (repo `shaiya-maps`,
see its CLAUDE.md "Standby database"), then change that line and apply (it redeploys).
The standby (`shaiya-maps`) has been stopped by its quota since 2026-12-09 and is not linked: no
`STANDBY_DATABASE_URL` until you run `npm run db:peer -- setup` again. One more DB = one more line.

## Rebuild from scratch (or first staging run)

1. Spacelift: apply the stack. It creates zone/storage/Neon/GitHub variables and secrets and starts
   `deploy-<env>.yml` (migrations, D1 schema, deploy); if `deploy-<env>.yml` is not on `main` yet, the
   deploy starts with the branch's next push (`staging` or `main`). The Worker custom domains
   fail until that deploy has created the Workers: expected.
2. Data: restore the backups (staging: copy of production, below).
3. Spacelift: apply again → custom domains.

If the zone is recreated, check that the domain's nameservers are the assigned ones.

## Staging: copy of the production DB

Before the first deploy of the staging site: with an empty DB `next build` (static export) fails,
"missing generateStaticParams()". Running it again realigns staging with prod. Then "Pubblica" or a
push to `staging` rebuilds the site with the data.
Needs Docker. `PROD_DATABASE_URL` (active) and `STAGING_DATABASE_URL` (project
`Shaiya Maps Staging`, Neon console) are in the `.env` of the `shaiya-maps` repo; for staging the
**direct** connection string (without `-pooler`).

Schema and data, not only data: part of the prod schema came with `db:push`, not with the
migrations. Only the `public` and `drizzle` schemas: the standby's `peer` server and its
credentials stay out. Login sessions and tokens are not copied. One transaction:
if it fails, staging stays as it was.

```sh
docker run --rm -i -e SRC="$PROD_DATABASE_URL" -e DST="$STAGING_DATABASE_URL" postgres:18-alpine sh <<'EOF'
set -e
pg_dump "$SRC" -Fc -n public -n drizzle --no-owner --no-privileges \
  --exclude-table-data=auth_session --exclude-table-data=auth_verification -f /tmp/db.dump
{ echo 'drop schema if exists public cascade; drop schema if exists drizzle cascade;'
  pg_restore -f - --no-owner --no-privileges /tmp/db.dump; } | psql "$DST" -q -v ON_ERROR_STOP=1 -1 -f -
EOF
```
