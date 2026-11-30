locals {
  # One Container App per environment, all sharing one environment and one
  # resource group. Dev and staging are identical; prod may scale out further.
  environments = {
    dev     = { max_replicas = 1 }
    staging = { max_replicas = 1 }
    prod    = { max_replicas = 2 }
  }

  tags = {
    app        = var.app_name
    managed_by = "terraform"
    purpose    = "learning-lab"
  }
}

# Created by scripts/bootstrap-azure.sh, together with the CI identity that has
# Contributor on this one group only.
data "azurerm_resource_group" "rg" {
  name = "rg-${var.app_name}"
}

resource "azurerm_log_analytics_workspace" "logs" {
  name                = "log-${var.app_name}"
  location            = data.azurerm_resource_group.rg.location
  resource_group_name = data.azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = var.log_daily_quota_gb
  tags                = local.tags
}

resource "azurerm_container_app_environment" "env" {
  name                       = "cae-${var.app_name}"
  location                   = data.azurerm_resource_group.rg.location
  resource_group_name        = data.azurerm_resource_group.rg.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.logs.id
  tags                       = local.tags
}

resource "azurerm_container_app" "app" {
  for_each = local.environments

  name                         = "ca-${var.app_name}-${each.key}"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = data.azurerm_resource_group.rg.name
  revision_mode                = "Single"
  tags                         = merge(local.tags, { environment = each.key })

  template {
    min_replicas = 0 # scale to zero: no cost while idle, cold start on first request
    max_replicas = each.value.max_replicas

    container {
      name   = "app"
      image  = var.initial_image
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name  = "APP_ENV"
        value = each.key
      }
      env {
        name  = "APP_PLATFORM"
        value = "azure-container-apps"
      }
      env {
        name  = "APP_VERSION"
        value = "initial"
      }
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  lifecycle {
    # The pipeline owns the image and the version variable after the first
    # apply (`az containerapp update`), so Terraform must not revert them.
    ignore_changes = [
      template[0].container[0].image,
      template[0].container[0].env,
    ]
  }
}
