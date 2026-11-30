terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# Local state on purpose: this infrastructure is created once, by one person.
# A team would use a remote backend (Azure Storage) with locking.
provider "azurerm" {
  features {}

  # scripts/bootstrap-azure.sh registers the resource providers once.
  resource_provider_registrations = "none"
  # Authentication: your own `az login`. Set the subscription for the provider:
  #   export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
}
