# Spacelift

Spacelift esegue plan/apply e gestisce **state** e **secrets** per questa
piattaforma. Free tier: 2 utenti, 1 public worker, OpenTofu supportato.

Non c'è `backend` negli ambienti: lo state lo gestisce Spacelift.
Non c'è workflow GitHub Actions: i run li fa Spacelift via integrazione VCS.

## Setup (una volta)

1. Account Spacelift free → collega l'account GitHub e il repo `infrastructure`.
2. **Context** `cloudflare`
   - env var **secret** `CLOUDFLARE_API_TOKEN`
   - (in futuro, altri provider: `NEON_API_KEY`, `GITHUB_TOKEN`, ecc.)
3. **Stack** `savic-service-production`
   - Repository: `infrastructure`, branch `main`
   - Project root: `projects/savic-service/environments/production`
   - Backend/vendor: OpenTofu
   - Attach context: `cloudflare`
   - Apply: manuale (approvazione), non auto-deploy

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

Vivono solo in Spacelift (Context o env var dello stack), mai nel repo.
Cambiano i requisiti rispetto al setup precedente: niente più bucket/token R2,
niente GitHub Secrets. Unico segreto iniziale: `CLOUDFLARE_API_TOKEN`.
