# AGENTS.md — regole repo `infrastructure`

Piattaforma OpenTofu per progetti personali. Provider: Cloudflare, Neon, GitHub
(Hetzner opzionale). Piano completo: pagina Notion "Personal Infrastructure".

## Vincoli assoluti

- **Import, mai ricreare.** Le risorse Cloudflare/Neon/GitHub esistenti sono in
  produzione: vanno importate nello state, non ridefinite da zero.
- **Mai `tofu apply`** se il plan mostra `destroy`, `replace` o modifiche non volute.
  Fermati e segnala.
- **Mai credenziali nel repo.** Auth solo via variabili d'ambiente. Niente token,
  password, `.env` o `.tfvars` con valori reali committati.
- **Niente costi automatici.** Nessuna risorsa a pagamento (es. VM Hetzner) senza
  approvazione esplicita dell'utente, con costo stimato mostrato prima.
- **No** AWS, Azure, GCP, Kubernetes, Vault self-hosted.

## Esecuzione, state e secrets (Spacelift)

- **Spacelift** esegue plan/apply e gestisce **state** e **secrets** (free tier:
  2 utenti, 1 public worker). Override consapevole dell'esclusione nel piano Notion.
- **Niente blocco `backend`** negli ambienti: lo state lo gestisce Spacelift.
- **Niente GitHub Actions** per l'infra: i run partono da Spacelift via VCS.
- Secrets solo in Spacelift (Context/stack env), mai nel repo. Niente state R2.
  GitHub Secrets e Variables solo scritti da OpenTofu (deploy dei repo app,
  prefisso `STAGING_`/`PRODUCTION_`), mai a mano. Dettagli: `docs/spacelift.md`.
- **Deploy dei repo app**: OpenTofu crea token, variables (host, nomi, binding) e secrets; il workflow
  `deploy-<env>.yml` del repo app builda e deploya (`deploy.tf` di ogni ambiente). I repo app
  non contengono host, nomi Worker o id di risorse: stanno in `main.tf` di ogni ambiente.

## Convenzioni

- Un ambiente = una cartella = uno state separato
  (`projects/<nome>/environments/<env>/`).
- Autenticazione provider: `CLOUDFLARE_API_TOKEN`, `NEON_API_KEY`,
  `GITHUB_TOKEN` + `GITHUB_OWNER`.
- Usa i blocchi `import {}` (non il comando `tofu import`) per tracciare gli import.
- Niente moduli/astrazioni finche non c'e un secondo consumatore reale.
- Niente cartelle o file vuoti "per dopo".

## Ambienti

Configurabili **per progetto**: un progetto puo avere solo PROD, oppure
STAGING+PROD, ecc. DEV e normalmente locale (nessuna infra remota). OpenTofu
gestisce solo gli ambienti remoti dichiarati in `project.yaml`.

## ShaiyaMaps

Primo progetto reale. PRODUCTION importato, STAGING nuovo (`staging.shaiyamaps.com`).
Inventario, cosa resta fuori da OpenTofu, multi-DB Neon e ordine di rebuild:
`projects/shaiya-maps/README.md`.
