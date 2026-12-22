# CLAUDE.md — rules of the `infrastructure` repo

OpenTofu platform for personal projects. Providers: Cloudflare, Neon, GitHub
(Hetzner optional). Full plan: Notion page "Personal Infrastructure".

## Absolute constraints

- **Import, never recreate.** The existing Cloudflare/Neon/GitHub resources are in
  production: they are imported into the state, not redefined from scratch.
- **Never `tofu apply`** if the plan shows `destroy`, `replace` or unwanted changes.
  Stop and report.
- **Never credentials in the repo.** Auth only via environment variables. No tokens,
  passwords, `.env` or `.tfvars` with real values committed.
- **No automatic costs.** No paid resource (e.g. a Hetzner VM) without the user's
  explicit approval, with the estimated cost shown first.
- **No** AWS, Azure, GCP, Kubernetes, self-hosted Vault.

## Execution, state and secrets (Spacelift)

- **Spacelift** runs plan/apply and holds the **state** and the **secrets** (free tier:
  2 users, 1 public worker). Deliberate override of the exclusion in the Notion plan.
- **No `backend` block** in the environments: Spacelift holds the state.
- **No GitHub Actions** for the infra: runs start from Spacelift via VCS.
- Secrets only in Spacelift (context/stack env), never in the repo. No R2 state.
  GitHub Secrets and Variables only written by OpenTofu (deploy of the app repos,
  prefix `STAGING_`/`PRODUCTION_`), never by hand. Details: `docs/spacelift.md`.
- **Deploy of the app repos**: OpenTofu creates the token, the variables (hosts, names,
  bindings) and the secrets; the app repo's `deploy-<env>.yml` workflow builds and deploys
  (`deploy.tf` of each environment). The app repos hold no hosts, Worker names or resource
  ids: they live in the `.tf` files of each environment (hosts and Worker names in `main.tf`).

## Conventions

- One environment = one folder = one separate state
  (`projects/<name>/environments/<env>/`).
- Provider authentication: `CLOUDFLARE_API_TOKEN`, `NEON_API_KEY`,
  `GITHUB_TOKEN` + `GITHUB_OWNER`.
- Use `import {}` blocks (not the `tofu import` command) to track imports.
- One file per feature inside the environment folder (`main.tf` = shared locals only;
  `zone.tf`, `dns.tf`, `rulesets.tf`, `storage.tf`, `workers.tf`, `database.tf`, `app.tf`,
  `deploy.tf`): a new resource goes in its feature's file, with its `import {}` and the
  locals only it uses. Layout: `README.md`.
- No modules/abstractions until there is a second real consumer.
- No empty folders or files "for later".

## Environments

Configurable **per project**: a project can have PROD only, or
STAGING+PROD, etc. DEV is normally local (no remote infra). OpenTofu
manages only the remote environments declared in `project.yaml`.

## ShaiyaMaps

First real project. PRODUCTION imported, STAGING new (`staging.shaiyamaps.com`).
Inventory, what stays outside OpenTofu, Neon multi-DB and rebuild order:
`projects/shaiya-maps/README.md`.
