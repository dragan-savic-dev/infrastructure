# ryudoku

The game Ryudoku: app repo `dragan-savic-dev/ryudoku-app` (React Native) with its self-hosted
OTA updates, backend repo `dragan-savic-dev/ryudoku-backend` (Hono on Workers, D1) and site repo
`dragan-savic-dev/ryudoku` (Next.js).

| | `staging` | `production` |
| --- | --- | --- |
| OTA updates of the app | `updates.staging.ryudoku.com` | `updates.ryudoku.com` |
| Worker and R2 bucket | `ryudoku-updates-staging` | `ryudoku-updates` |
| Who gets them | release APKs installed by hand (EAS profile `production-apk`) | store builds |
| Published by | `staging.yml`: pull request into `main` | `production.yml`: push on `main` |
| Backend | `api.staging.ryudoku.com` | `api.ryudoku.com` |
| Worker and D1 database (EU) | `ryudoku-api-staging`, `ryudoku-staging` | `ryudoku-api`, `ryudoku` |
| Deployed by | `deploy.yml`: pull request into `main` | `deploy.yml`: push on `main` |
| Site | none | `ryudoku.com`, `www.ryudoku.com` (Worker `ryudoku-site`) |

`production` owns the zone `ryudoku.com` (registered at Aruba), the DNS records of the mail (`dns.tf`: Zoho Mail, free
plan, EU, `info@` and `privacy@`) and the values of the app repo
that are the same for both: `EXPO_TOKEN`, `OTA_PRIVATE_KEY`, `CLOUDFLARE_ACCOUNT_ID`.
`staging` writes only `STAGING_CLOUDFLARE_API_TOKEN` and `STAGING_OTA_BUCKET`. For the backend repo
each environment writes its own token, database id and `TOKEN_SECRET` (`backend.tf`).

Outside OpenTofu: the code of the Workers (site repo, backend repo, and `ota-server/` in the app repo), Firebase,
Play Console, EAS, the name servers at Aruba.

All of it fits the free plans (Workers Free, D1 Free up to 500 MB, R2 up to 10 GB, Analytics) up to about 1,800
players a day: with 20 levels each a player makes about 48 requests a day, and Workers Free gives 100,000 to the whole
account, the other sites included.

## First time

The order matters: a hostname needs its Worker, and a Worker needs its bucket and token.

1. Spacelift: space, contexts and the two stacks (`docs/spacelift.md`).
2. Cloudflare: add the zone by hand, and set its name servers at Aruba (done on 2026-12-22).
3. Confirm the first apply of `production`: it imports the zone and creates the bucket, the
   token, the GitHub variables and secrets.
4. Confirm the first apply of `staging`: bucket, token, GitHub variable and secret.
5. App repo: open the pull request `dev` into `main`. `staging.yml` deploys the staging Worker
   and publishes the first staging update.
6. Set `workers_deployed = true` in `staging/main.tf`, push, confirm the apply.
7. App repo: merge the pull request. `ota-server.yml` deploys the production Worker. Site repo:
   push `main`, `deploy.yml` deploys the site.
8. Cloudflare: delete the DNS record `www` (CNAME copied from Aruba), which blocks the hostname
   of the Worker. Set `workers_deployed = true` in `production/main.tf`, push, confirm the apply: the site is live.
9. Send the first store build with `eas submit` (done on 2026-12-23), then `PLAY_AUTO_SUBMIT = "true"`.

## First time of the backend

1. Cloudflare: add D1 (Edit) to the account token `spacelift-ryudoku`. GitHub: add the repo
   `ryudoku-backend` to the PAT `infrastructure`.
2. Push, confirm the applies of `production` and `staging`: databases, tokens, variables, secrets.
3. Backend repo: a pull request needs a `main` on GitHub, and everything pushed there goes to production. So `main`
   begins with an empty commit, before any `git add`: without `deploy.yml` in it nothing runs. The rest goes on `dev`.

   ```
   git commit --allow-empty -m "start"
   git push -u origin main
   git switch -c dev
   ```

   Commit everything on `dev`, push it, open the pull request into `main`. `deploy.yml` creates the tables and
   deploys staging.
4. Set `api_deployed = true` in `staging/main.tf`, push, confirm the apply: `api.staging.ryudoku.com` answers.
5. Merge the pull request, then the same in `production/main.tf`: `api.ryudoku.com` answers.
6. Only now a version of the app that uses it: the order is in `docs/release.md` of the app.

When nobody is testing, `api_deployed = false` in staging: it shares the daily limits with production, and anybody can call it.
The plan destroys only the hostname; its certificate is deleted by hand (SSL/TLS, Edge Certificates).
