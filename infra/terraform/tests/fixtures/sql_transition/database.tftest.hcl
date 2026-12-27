mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = { tenant_id = "00000000-0000-0000-0000-000000000000" }
  }
  mock_data "azurerm_key_vault" {
    defaults = {
      id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/shared-rg/providers/Microsoft.KeyVault/vaults/example-shared"
      vault_uri = "https://example-shared.vault.azure.net/"
    }
  }
  mock_data "azurerm_mssql_server" {
    defaults = {
      id                          = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/shared-rg/providers/Microsoft.Sql/servers/example-shared"
      fully_qualified_domain_name = "example-shared.database.windows.net"
      location                    = "westus3"
    }
  }
  mock_resource "azurerm_log_analytics_workspace" {
    override_during = plan
    defaults        = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example-rg/providers/Microsoft.OperationalInsights/workspaces/example" }
  }
}
mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Sql/servers/example/databases/Identity" }
  }
}

variables {
  environment              = "development"
  subscription_id          = "00000000-0000-0000-0000-000000000000"
  database_name            = "Identity"
  location                 = "westus3"
  resource_group_name      = "example-rg"
  company_prefix           = "example"
  unique_suffix            = "1234"
  database_admin_name      = "example-admin"
  database_admin_object_id = "00000000-0000-0000-0000-000000000001"
  container_apps_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example-rg/providers/Microsoft.Network/virtualNetworks/example/subnets/apps"
}

run "managed_database" {
  command   = apply
  state_key = "database"
  module {
    source = "./tests/fixtures/managed_database"
  }
}

run "external_server_must_not_replace_managed_database" {
  command   = plan
  state_key = "database"
  variables {
    external_development_foundation = {
      workspace_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/shared-rg/providers/Microsoft.OperationalInsights/workspaces/example-shared"
      key_vault_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/shared-rg/providers/Microsoft.KeyVault/vaults/example-shared"
      sql_server_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/shared-rg/providers/Microsoft.Sql/servers/example-shared"
    }
  }
}
