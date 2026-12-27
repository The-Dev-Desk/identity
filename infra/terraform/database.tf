locals {
  development                 = var.environment == "development"
  database_server_resource_id = local.external_foundation ? var.external_development_foundation.sql_server_id : "/subscriptions/${var.subscription_id}/resourceGroups/${var.resource_group_name}/providers/Microsoft.Sql/servers/${local.names.database}"
  database_resource_id        = "${local.database_server_resource_id}/databases/${var.database_name}"
}

resource "azapi_resource" "database" {
  count     = 1
  type      = "Microsoft.Sql/servers/databases@2025-01-01"
  parent_id = local.sql_server_id
  name      = var.database_name
  location  = var.location

  # The Azure schema describes minCapacity as an integer, but Azure accepts
  # fractional vCores such as 0.5 for serverless databases.
  schema_validation_enabled = false
  body = {
    sku = {
      # Azure returns the serverless SKU family without the vCore suffix.
      name     = local.development ? "GP_S_Gen5" : "GP_Gen5_2"
      tier     = "GeneralPurpose"
      family   = "Gen5"
      capacity = 2
    }
    properties = merge(
      { requestedBackupStorageRedundancy = local.development ? "Local" : "Geo" },
      local.development ? { useFreeLimit = true } : {},
      local.development ? { freeLimitExhaustionBehavior = "AutoPause" } : {},
      local.development ? {
        autoPauseDelay = 60
        minCapacity    = 0.5
        maxSizeBytes   = 34359738368
      } : {}
    )
  }

  lifecycle {
    prevent_destroy = true

    postcondition {
      condition     = lower(self.id) == lower(local.database_resource_id)
      error_message = "The managed database ID differs from the configured Identity database; migrate it separately before changing servers."
    }
  }
}
