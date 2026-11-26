# infrastructure

Piattaforma IaC con **OpenTofu** per i progetti personali.
Provider: **Cloudflare**, **Neon**, **GitHub** (Hetzner opzionale in futuro).

Fonte di verita del piano: pagina Notion *"Personal Infrastructure — OpenTofu & Cloudflare/Neon"*.

## Regole non negoziabili

- **Import, mai ricreare** le risorse esistenti.
- **Nessun apply** se il `plan` propone `destroy` / `replace` / modifiche inattese.
- **Nessun segreto** nel repo (token, password, `.env`, `.tfvars` con valori reali).
- Nessun passaggio automatico a piani a pagamento.
- No AWS/Azure/GCP/Kubernetes/Vault.

## Prerequisiti

- [OpenTofu](https://opentofu.org) >= 1.8
- Autenticazione via variabili d'ambiente (mai in file versionati):

```powershell
$env:CLOUDFLARE_API_TOKEN = "..."   # token Cloudflare con scope minimo
$env:NEON_API_KEY        = "..."    # API key Neon
$env:GITHUB_TOKEN        = "..."    # PAT GitHub
$env:GITHUB_OWNER        = "dragan-savic-dev"
```

## Struttura

```txt
infrastructure/
  projects/
    shaiyamaps/
      project.yaml                # ambienti dichiarati per questo progetto
      environments/
        production/               # ambiente reale — import delle risorse esistenti
```

La struttura cresce quando servono: moduli, template, altri provider e ambienti
vengono aggiunti solo con un consumatore reale (niente cartelle vuote).

## Stato (state)

State **locale** per il bootstrap iniziale (gitignorato). Il backend remoto cifrato
con locking **non e ancora scelto** (R2 non e dato per idoneo). Migrare prima di
qualsiasi apply da CI o uso condiviso. Finche e locale: non perdere il file di state
(altrimenti serve re-import).

## Workflow per ambiente

```powershell
cd projects/shaiyamaps/environments/production
tofu init
tofu plan     # deve mostrare ZERO destroy/replace prima di qualsiasi apply
```

Procedura di import (una risorsa alla volta):

1. Raccogli gli ID reali della risorsa.
2. Scrivi la risorsa HCL + un blocco `import {}` in `main.tf`.
3. `tofu plan` → verifica nessun destroy/replace.
4. `tofu apply` **solo dopo approvazione esplicita**.
