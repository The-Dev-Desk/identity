terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

resource "azurerm_mssql_server" "database" {
  count                         = 1
  name                          = "exampledev1234-sql"
  resource_group_name           = "example-rg"
  location                      = "westus3"
  version                       = "12.0"
  minimum_tls_version           = "1.2"
  public_network_access_enabled = true

  azuread_administrator {
    login_username              = "example-admin"
    object_id                   = "00000000-0000-0000-0000-000000000001"
    tenant_id                   = "00000000-0000-0000-0000-000000000000"
    azuread_authentication_only = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

output "id" {
  value = azurerm_mssql_server.database[0].id
}
