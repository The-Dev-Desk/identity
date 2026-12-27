resource "azurerm_container_app" "api" {
  lifecycle {
    ignore_changes = [template[0].container[0].image]
  }
}

resource "azurerm_container_app" "web" {
  lifecycle {
    ignore_changes = [template[0].container[0].image]
  }
}

resource "azurerm_container_app" "worker" {
  lifecycle {
    ignore_changes = [template[0].container[0].image]
  }
}
