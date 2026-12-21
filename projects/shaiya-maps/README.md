# ShaiyaMaps — infrastruttura

Tre pezzi, un solo progetto:

- **Sito** `shaiyamaps.com` → Worker `shaiya-maps-site` (repo `shaiya-maps`, `wrangler.site.jsonc`)
- **Backoffice** `studio.shaiyamaps.com` → Worker `shaiya-maps` (repo `shaiya-maps`, `wrangler.jsonc`)
- **App** Android/Expo (repo `shaiya-maps-app`): dati statici esportati dal DB, nessuna
  chiamata al backend. Usa solo l'OTA `updates.shaiyamaps.com` (Worker `shaiya-maps-updates`
  + R2 `shaiya-maps-updates`), i deep link del sito e le push FCM mandate dal backoffice.
  Stessa zona, stesso stack: nessun collegamento runtime da aggiungere.

## Cosa gestisce OpenTofu

| | production (import) | staging (nuovo) |
| --- | --- | --- |
| Zona `shaiyamaps.com`, DNS Zoho/verifiche, zone settings, ruleset cache + WAF, Email Sending | ✓ | condivisi (della zona) |
| R2 cache / storage EU + custom domain + CORS | ✓ | `-staging`, `assets.staging.shaiyamaps.com` |
| R2 updates (OTA app) | ✓ | condiviso: l'app ha già il canale `/staging` |
| D1 buffer impression | ✓ | `database-shaiya-buffer-staging` |
| Custom domain Worker | `shaiyamaps.com`, `studio.`, `updates.` (OTA app) | `staging.`, `studio.staging.` |
| Neon | 2 progetti Free (attivo + standby) | progetto `Shaiya Maps Staging` |
| Deploy (`deploy.tf`): token Cloudflare, variables e secrets GitHub | `PRODUCTION_*` ← `main` | `STAGING_*` ← `staging` |
| Noindex studio + staging (zone rule `response_headers`) | ✓ (anche gli host staging) | — |
| CI app `shaiya-maps-app` (`app.tf`): token OTA, variables e secrets di repo | ✓ (entrambi i canali OTA) | — |

## Deploy di sito e backoffice

Host e nomi dei Worker sono `local.hosts` / `local.workers` in `main.tf` di ogni ambiente: li
usano i custom domain e `deploy.tf`. Il repo app non ne contiene nessuno.

`deploy.tf` scrive nel repo `shaiya-maps` (prefisso `STAGING_`/`PRODUCTION_`; niente
environment GitHub: su repo privati serve Pro) tutto quello che serve a
`.github/workflows/deploy-<env>.yml`:
- **variables**: account, URL pubblici (`NEXT_PUBLIC_SITE_URL`, `NEXT_PUBLIC_ASSETS_URL`,
  `BETTER_AUTH_URL`), bucket cache, e `WRANGLER_BACKOFFICE` / `WRANGLER_SITE`: nome Worker,
  vars, binding R2/D1, che il workflow sovrappone a `wrangler*.jsonc` (`scripts/wrangler-env.mjs`;
  nel repo quei file hanno solo valori di sviluppo locale);
- **secrets**: token di deploy Cloudflare (creato qui, uno per ambiente), URL del DB per build e
  migrazioni, e i secrets dei Worker come JSON (`BACKOFFICE_SECRETS`, `SITE_SECRETS`) che il
  workflow passa a `wrangler secret bulk`.

Se cambia uno di questi valori, l'apply lancia subito il workflow (`terraform_data.deploy`).
Un 404 lì non è errore: `deploy-<env>.yml` non è ancora su `main` (GitHub lo richiede per il
dispatch), e il push che ce lo porta fa il deploy. Il workflow parte anche a ogni push su
`staging`/`main` e dal pulsante "Pubblica" del backoffice; un job salta finché le sue variables
non esistono.

Secrets di produzione che hanno solo i Worker (`BETTER_AUTH_SECRET`, `ANALYTICS_SALT`,
`FCM_SERVICE_ACCOUNT`, `SENTRY_DSN`): se `TF_VAR_<NOME>` è vuota il Worker tiene il suo.
Per sostituirne uno, mettilo nel context Spacelift `shaiya-maps-production`. Staging genera i
suoi (`random_password`) e non ha FCM né Sentry.

## CI dell'app (`shaiya-maps-app`)

`production/app.tf` scrive i secrets e le variables di repo usati da `staging.yml` e
`production.yml` (senza prefisso: un solo bucket OTA per i due canali): `CLOUDFLARE_API_TOKEN`
(token `shaiya-maps-app-ota`, solo R2), `CLOUDFLARE_ACCOUNT_ID`, `OTA_BUCKET`, `PLAY_AUTO_SUBMIT`.
`EXPO_TOKEN` e `OTA_PRIVATE_KEY` li ha solo l'utente: `TF_VAR_EXPO_TOKEN` e
`TF_VAR_OTA_PRIVATE_KEY_BASE64` (base64 del PEM: una variabile Spacelift è una riga sola) nel
context `shaiya-maps-production`; vuote, il repo tiene i suoi. La chiave OTA non
si cambia mai (il suo `cert.pem` è in ogni app installata). Quello che finisce nel binario
(host App Links, URL di `ota.json`) lo valuta EAS sui suoi server: resta nel repo app.

## Cosa resta fuori (e dove vive)

- **Codice, cron, observability dei Worker**: `wrangler*.jsonc` nel repo app (nomi, binding
  e vars invece da `deploy.tf`).
  App: `npm run ota:deploy` (Worker OTA; il suo hostname è in `main.tf`).
- **Schema**: Drizzle (`npm run db:migrate`) su ogni progetto Neon; D1 da `src/edge/d1-schema.sql`.
- **Dati** (righe Neon/D1, file R2): backup, non infrastruttura.
- **Expo/EAS, Play Console, Firebase (FCM), Zoho Mail, Sentry, Umami**: config già nei repo
  app (`eas.json`, `app.config.ts`) o nessun provider OpenTofu.

## Cache

Passano dalla cache di zona solo i domini R2 `assets.` / `assets.staging.`: i Worker (sito,
studio, updates) e i loro static assets rispondono prima della cache di zona. Ruleset
`cache` in production: file versionati (`?v=`, nomi random) 1 anno edge + browser, JSON
riscritti sul posto 60 s, 4xx 60 s, 5xx mai. Smart Tiered Cache attivo (Free). Il sito ha
già `_headers` (`/_next/static/*` immutable) e il service worker (cache-first sugli asset).

## Multi-DB (failover)

`local.databases` in `production/main.tf`: un progetto Neon Free per riga, ognuno con la sua
quota. Quello attivo è `local.active_database`: va a build, migrazioni e
`ANALYTICS_DATABASE_URL` dei Worker. Cambio: `npm run db:peer -- sync` (repo `shaiya-maps`,
vedi il suo CLAUDE.md "Standby database"), poi cambia quella riga e fai apply (ridistribuisce).
Lo standby (`shaiya-maps`) è fermo per quota dal 2026-12-09 e non è collegato: niente
`STANDBY_DATABASE_URL` finché non rifai `npm run db:peer -- setup`. Un DB in più = una riga in più.

## Rebuild da zero (o primo giro di staging)

1. Spacelift: apply dello stack. Crea zona/storage/Neon/variables e secrets GitHub e lancia
   `deploy-<env>.yml` (migrazioni, schema D1, deploy); se `deploy-<env>.yml` non è ancora su `main`, il
   deploy parte col prossimo push del branch (`staging` o `main`). I custom domain dei Worker
   falliscono finché quel deploy non ha creato i Worker: atteso.
2. Dati: restore dei backup (staging: copia di produzione, sotto).
3. Spacelift: apply di nuovo → custom domain.

Se la zona viene ricreata, controlla che i nameserver del dominio siano quelli assegnati.

## Staging: copia del DB di produzione

Prima del primo deploy del sito di staging: con il DB vuoto `next build` (static export) fallisce,
"missing generateStaticParams()". Rifarla riallinea staging a prod. Poi "Pubblica" o un push su
`staging` rifà il sito con i dati.
Serve Docker. `PROD_DATABASE_URL` (attivo) e `STAGING_DATABASE_URL` (progetto
`Shaiya Maps Staging`, console Neon) sono nel `.env` del repo `shaiya-maps`; per staging la
connection string **diretta** (senza `-pooler`).

Schema e dati, non solo dati: parte dello schema di prod è arrivata con `db:push`, non con le
migrazioni. Solo gli schemi `public` e `drizzle`: il server `peer` dello standby e le sue
credenziali restano fuori. Sessioni e token di login non vengono copiati. Una transazione:
se fallisce, staging resta com'era.

```sh
docker run --rm -i -e SRC="$PROD_DATABASE_URL" -e DST="$STAGING_DATABASE_URL" postgres:18-alpine sh <<'EOF'
set -e
pg_dump "$SRC" -Fc -n public -n drizzle --no-owner --no-privileges \
  --exclude-table-data=auth_session --exclude-table-data=auth_verification -f /tmp/db.dump
{ echo 'drop schema if exists public cascade; drop schema if exists drizzle cascade;'
  pg_restore -f - --no-owner --no-privileges /tmp/db.dump; } | psql "$DST" -q -v ON_ERROR_STOP=1 -1 -f -
EOF
```
