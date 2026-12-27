terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 4.81.0"
    }
  }
}

variable "image_tag" {
  type = string
}

variable "registry_allowed" {
  type    = bool
  default = true
}

locals {
  environment_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.App/managedEnvironments/test"
}

resource "azurerm_container_app" "api" {
  name                         = "test-api"
  resource_group_name          = "test"
  container_app_environment_id = local.environment_id
  revision_mode                = "Single"
  template {
    container {
      name   = "api"
      image  = "ghcr.io/example/api:${var.image_tag}"
      cpu    = 0.25
      memory = "0.5Gi"
    }
  }
  lifecycle {
    precondition {
      condition     = var.registry_allowed
      error_message = "The registry is not allowed."
    }
  }
}

resource "azurerm_container_app" "web" {
  name                         = "test-web"
  resource_group_name          = "test"
  container_app_environment_id = local.environment_id
  revision_mode                = "Single"
  template {
    container {
      name   = "web"
      image  = "ghcr.io/example/web:${var.image_tag}"
      cpu    = 0.25
      memory = "0.5Gi"
    }
  }
}

resource "azurerm_container_app" "worker" {
  name                         = "test-worker"
  resource_group_name          = "test"
  container_app_environment_id = local.environment_id
  revision_mode                = "Single"
  template {
    container {
      name   = "worker"
      image  = "ghcr.io/example/worker:${var.image_tag}"
      cpu    = 0.25
      memory = "0.5Gi"
    }
  }
}
