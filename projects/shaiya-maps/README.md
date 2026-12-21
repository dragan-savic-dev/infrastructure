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
| Custom domain Worker | `shaiyamaps.com`, `studio.` | `staging.`, `studio.staging.` |
| Neon | 2 progetti Free (attivo + standby) | progetto `Shaiya Maps Staging` |
| Deploy (`deploy.tf`): token Cloudflare, secrets GitHub, secrets dei Worker | `PRODUCTION_*` ← `main` | `STAGING_*` ← `dev` |

## Deploy di sito e backoffice

`deploy.tf` scrive nei secrets del repo `shaiya-maps` (prefisso `STAGING_`/`PRODUCTION_`;
niente environment GitHub: su repo privati serve Pro) i valori segreti che servono a
`.github/workflows/deploy.yml`: token di deploy Cloudflare (creato qui, uno per ambiente),
URL del DB per build e migrazioni, e i secrets dei Worker come JSON (`BACKOFFICE_SECRETS`,
`SITE_SECRETS`) che il workflow passa a `wrangler secret bulk`. Gli URL pubblici e i nomi
dei bucket stanno nel workflow, come in `wrangler*.jsonc`.
Se cambia uno di questi valori, l'apply lancia subito il workflow (`terraform_data.deploy`).
Il workflow parte anche a ogni push su `dev`/`main` e dal pulsante "Pubblica" del backoffice.

Secrets di produzione che hanno solo i Worker (`BETTER_AUTH_SECRET`, `ANALYTICS_SALT`,
`FCM_SERVICE_ACCOUNT`, `SENTRY_DSN`): se `TF_VAR_<NOME>` è vuota il Worker tiene il suo.
Per sostituirne uno, mettilo nel context Spacelift `shaiya-maps-production`. Staging genera i
suoi (`random_password`) e non ha FCM né Sentry.

## Cosa resta fuori (e dove vive)

- **Codice, binding, vars, cron, observability dei Worker**: `wrangler*.jsonc` nel repo app.
  App: `npm run ota:deploy` e i workflow del repo `shaiya-maps-app`.
- **`updates.shaiyamaps.com`**: dichiarato in `ota-server/wrangler.jsonc` (`custom_domain: true`).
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

1. Il workflow `deploy.yml` deve essere già sul branch (`dev` o `main`) del repo `shaiya-maps`.
2. Spacelift: apply dello stack. Crea zona/storage/Neon/secrets GitHub e lancia il
   workflow, che fa migrazioni, schema D1 e deploy. I custom domain dei Worker falliscono
   finché quel deploy non ha creato i Worker: atteso.
3. Dati: restore dei backup (staging: copia di produzione, sotto).
4. Spacelift: apply di nuovo → custom domain.

Se la zona viene ricreata, controlla che i nameserver del dominio siano quelli assegnati.

## Staging: copia del DB di produzione

Dopo il primo apply di staging (`--clean` sostituisce le tabelle create dalle migrazioni del
primo deploy). Poi "Pubblica" o un push su `dev` rifà il sito con i dati.
Serve Docker. `PROD_DATABASE_URL` (attivo) è nel `.env` del
repo `shaiya-maps`; `STAGING_DATABASE_URL` è la connection string **diretta** (senza
`-pooler`) del progetto `Shaiya Maps Staging` dalla console Neon. Sessioni e token di login
non vengono copiati; il link `peer` dello standby viene tolto.

```sh
docker run --rm -e SRC="$PROD_DATABASE_URL" -e DST="$STAGING_DATABASE_URL" postgres:18-alpine sh -c '
  pg_dump "$SRC" -Fc --no-owner --no-privileges \
    --exclude-table-data=auth_session --exclude-table-data=auth_verification \
  | pg_restore -d "$DST" --no-owner --no-privileges --clean --if-exists &&
  psql "$DST" -c "drop server if exists peer cascade"'
```
