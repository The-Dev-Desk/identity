mock_provider "azurerm" {}

variables {
  image_tag = "initial"
}

run "bootstrap_uses_configured_images" {
  command = apply

  assert {
    condition = (
      azurerm_container_app.api.template[0].container[0].image == "ghcr.io/example/api:initial" &&
      azurerm_container_app.web.template[0].container[0].image == "ghcr.io/example/web:initial" &&
      azurerm_container_app.worker.template[0].container[0].image == "ghcr.io/example/worker:initial"
    )
    error_message = "Bootstrap must use the configured images."
  }
}

run "existing_images_remain_owned_by_deployment" {
  command = plan

  variables {
    image_tag = "stale"
  }

  assert {
    condition = (
      azurerm_container_app.api.template[0].container[0].image == "ghcr.io/example/api:initial" &&
      azurerm_container_app.web.template[0].container[0].image == "ghcr.io/example/web:initial" &&
      azurerm_container_app.worker.template[0].container[0].image == "ghcr.io/example/worker:initial"
    )
    error_message = "Existing deployment images must be preserved."
  }
}

run "registry_precondition_is_preserved" {
  command = plan

  variables {
    registry_allowed = false
  }

  expect_failures = [azurerm_container_app.api]
}
