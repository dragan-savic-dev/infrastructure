# ---------------------------------------------------------------------------
# Neon: active + standby projects (two Free projects = two separate quotas).
# The live one is `active_database`: deploy.tf hands it to the build, the
# migrations and the Workers' ANALYTICS_DATABASE_URL. Switching = sync it
# (`npm run db:peer -- sync` in the app repo), change that line, apply: the
# apply redeploys. Add a line to add a database.
# ---------------------------------------------------------------------------

locals {
  neon_org = "org-ancient-wildflower-08031098"

  databases = {
    shaiya-maps   = { id = "odd-salad-37355061", name = "Shaiya Maps" }
    shaiya-maps-2 = { id = "super-shape-36043264", name = "Shaiya Maps 2" }
  }

  # Live since 2026-12-09, when shaiya-maps hit its Free quota.
  active_database = "shaiya-maps-2"
}

import {
  for_each = local.databases
  to       = neon_project.db[each.key]
  id       = each.value.id
}

resource "neon_project" "db" {
  for_each = local.databases

  name                      = each.value.name
  org_id                    = local.neon_org
  region_id                 = "aws-eu-central-1"
  pg_version                = 18
  history_retention_seconds = 21600

  branch {
    name          = "production"
    database_name = "neondb"
    role_name     = "neondb_owner"
  }

  lifecycle {
    prevent_destroy = true
  }
}
