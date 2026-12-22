# infrastructure

IaC platform with **OpenTofu** for personal projects.
Providers: **Cloudflare**, **Neon**, **GitHub** (Hetzner optional, later).

Source of truth for the plan: Notion page *"Personal Infrastructure — OpenTofu & Cloudflare/Neon"*.

## Non-negotiable rules

- **Import, never recreate** existing resources.
- **No apply** if the `plan` proposes `destroy` / `replace` / unexpected changes.
- **No secrets** in the repo (tokens, passwords, `.env`, `.tfvars` with real values).
- No automatic switch to paid plans.
- No AWS/Azure/GCP/Kubernetes/Vault.

## Prerequisites

- [OpenTofu](https://opentofu.org) >= 1.8 (Spacelift runs 1.13).
- Provider credentials (`CLOUDFLARE_API_TOKEN`, `NEON_API_KEY`, `GITHUB_TOKEN`,
  `GITHUB_OWNER`) live only in Spacelift contexts, never in versioned files.
  Local `fmt` / `validate` need none of them.

## Structure

```txt
infrastructure/
  docs/
    spacelift.md                  # spaces, contexts, stacks, ID discovery, secrets
  projects/
    <project>/
      project.yaml                # environments declared for this project
      README.md                   # inventory, what stays outside OpenTofu (if any)
      environments/
        <env>/                    # one folder = one Spacelift stack = one state
```

Projects: `ryudoku` (staging + production), `savic-service` (production) and `shaiya-maps` (staging + production).
An environment is one flat folder of `.tf` files split by feature, no modules. In
`shaiya-maps`:

```txt
environments/production/
  main.tf        # shared locals: account, zone, domain, hosts, Worker names, noindex hosts
  zone.tf        # zone and zone settings
  dns.tf         # manual DNS records, Email Sending
  rulesets.tf    # cache, tiered cache, firewall, response headers (noindex)
  storage.tf     # R2 cache/storage, assets domain, CORS, D1 buffer
  workers.tf     # site and studio custom domains
  database.tf    # Neon projects, active_database
  app.tf         # app CI (shaiya-maps-app), OTA bucket and updates custom domain
  deploy.tf      # deploy of the app repo: token, GitHub variables and secrets
  providers.tf, versions.tf
environments/staging/
  main.tf, storage.tf, workers.tf, database.tf, deploy.tf, providers.tf, versions.tf
```

The structure grows only when needed: modules, templates, other providers and
environments are added only with a real consumer (no empty folders).

## State

**Spacelift** holds the state and the secrets of every stack: no `backend` block in
the environments, no state file in the repo or on R2. Details: `docs/spacelift.md`.

## Workflow

Plan and apply run in Spacelift, from the VCS integration:

- a push / PR touching a stack's folder → Spacelift runs `plan`;
- `apply` only after manual confirmation in the Spacelift UI.

Local checks only (no state, no credentials):

```powershell
tofu fmt -check -recursive
cd projects/shaiya-maps/environments/production
tofu init -backend=false -lockfile=readonly
tofu validate
```

Import procedure (one resource at a time):

1. Collect the real IDs of the resource (`docs/spacelift.md`, "ID discovery").
2. Write the HCL resource + an `import {}` block in the environment's feature file
   (e.g. `dns.tf` for a DNS record).
3. Spacelift `plan` → check there is no destroy/replace.
4. `apply` **only after explicit approval**.
