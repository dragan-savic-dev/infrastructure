locals {
  neon_org = "org-ancient-wildflower-08031098"
}

# Own Neon Free project: its quota is separate from the production pair.
# Data: a dump of production, restored by hand (see project README).
resource "neon_project" "db" {
  name                      = "Shaiya Maps Staging"
  org_id                    = local.neon_org
  region_id                 = "aws-eu-central-1"
  pg_version                = 18
  history_retention_seconds = 21600

  branch {
    name          = "staging"
    database_name = "neondb"
    role_name     = "neondb_owner"
  }
}
