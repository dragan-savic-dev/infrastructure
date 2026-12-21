# Spacelift

Spacelift esegue plan/apply e gestisce **state** e **secrets** per questa
piattaforma. Free tier: 2 utenti, 1 public worker, OpenTofu supportato.
Account: `dragansavic.app.spacelift.io`.

Non c'è `backend` negli ambienti: lo state lo gestisce Spacelift.
Non c'è workflow GitHub Actions per l'infra: i run li fa Spacelift via integrazione VCS.

## Organizzazione

Uno **space per progetto** (figlio di `root`, eredita). Un context si aggancia da solo
agli stack che hanno la sua label (`autoattach:<label>` sul context, `<label>` sullo stack).

| Space | Context | Label | Contenuto |
| --- | --- | --- | --- |
| `root` | `github` | `autoattach:github` | `GITHUB_TOKEN` (PAT `infrastructure`: Actions, Secrets e Variables RW su `shaiya-maps`, `shaiya-maps-app`), `GITHUB_OWNER` |
| `savic-service` | `savic-service-cloudflare` | (attaccato allo stack) | `CLOUDFLARE_API_TOKEN` (token `spacelift-savic-service`) |
| `shaiya-maps` | `shaiya-maps-cloudflare` | `autoattach:shaiya-maps` | `CLOUDFLARE_API_TOKEN` (account token `spacelift-shaiya-maps`) |
| `shaiya-maps` | `shaiya-maps-neon` | `autoattach:shaiya-maps` | `NEON_API_KEY` (org key `spacelift-infrastructure`) |
| `shaiya-maps` | `shaiya-maps` | `autoattach:shaiya-maps` | `TF_VAR_GITHUB_PUBLISH_TOKEN` (PAT `shaiya-maps-publish`: Actions RW su `shaiya-maps`) |

In `root` solo ciò che è davvero condiviso. Nomi di token e context col nome del progetto.
Env var sempre MAIUSCOLE, anche dopo `TF_VAR_` (le `variable` sono dichiarate maiuscole).
Ciò che OpenTofu può generare (token di deploy, chiavi R2, connection string, secrets di
staging) non va nei context.

Solo produzione (non staging): context `shaiya-maps-production` nello space `shaiya-maps`,
attaccato a mano allo stack `shaiya-maps-production`. CI dell'app (`app.tf`):
`TF_VAR_EXPO_TOKEN` (token Expo `shaiya-maps-app-ci`), `TF_VAR_OTA_PRIVATE_KEY_BASE64`. Solo
se serve sostituire un secret di produzione che hanno solo i Worker:
`TF_VAR_BETTER_AUTH_SECRET`, `TF_VAR_ANALYTICS_SALT`,
`TF_VAR_FCM_SERVICE_ACCOUNT`, `TF_VAR_SENTRY_DSN`, `TF_VAR_SENTRY_AUTH_TOKEN`.

## Stack

Tutti: repo `dragan-savic-dev/infrastructure`, branch `main`, OpenTofu 1.13, apply manuale
(niente autodeploy), protect from deletion.

| Stack | Space | Label | Project root |
| --- | --- | --- | --- |
| `savic-service-production` | `savic-service` | `savic-service` | `projects/savic-service/environments/production` |
| `shaiya-maps-production` | `shaiya-maps` | `shaiya-maps`, `github` | `projects/shaiya-maps/environments/production` |
| `shaiya-maps-staging` | `shaiya-maps` | `shaiya-maps`, `github` | `projects/shaiya-maps/environments/staging` |

Token `spacelift-shaiya-maps` (account token, senza scadenza): account intero Workers
Scripts, Workers R2 Storage, D1, Account API Tokens, Email Sending (Edit), Account Settings
(Read); zona `shaiyamaps.com` Zone, DNS, Zone Settings, Zone WAF, Cache Settings, SSL,
Workers Routes (Edit). Account API Tokens serve a creare i token di deploy per ambiente.
Un permesso mancante esce come errore 403 nel plan.

## Flusso

- Push / PR che tocca la cartella dello stack → Spacelift fa `plan`.
- `apply` solo dopo conferma manuale nella UI (o via policy).

## Discovery degli ID (DNS + custom domains)

Serve a scrivere gli `import {}`. Da eseguire come **task** sullo stack
(usa il token del context, non va committato nulla):

```sh
curl -s "https://api.cloudflare.com/client/v4/zones/0d5fd37d001cad3d7c3bb64a94b80f65/dns_records?per_page=100" \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" | jq '.result[] | {id,type,name,content,proxied}'

curl -s "https://api.cloudflare.com/client/v4/accounts/3165766ba4fab384d399fbd8c096f77f/workers/domains" \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" | jq '.result[] | select(.service=="savic-service") | {id,hostname,zone_name}'
```

Gli ID (non segreti) finiscono poi negli `import {}` dei file HCL.

## Secrets

Vivono in Spacelift (context o env var dello stack), mai nel repo. Niente bucket/token R2
per lo state. GitHub riceve secrets e variables solo da OpenTofu (di repo, `STAGING_*` /
`PRODUCTION_*` dei repo app, per il deploy): mai scritti a mano in GitHub. Niente
environment GitHub: su repo privati richiedono GitHub Pro.
