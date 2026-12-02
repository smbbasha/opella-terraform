provider "azurerm" {
  # Both are required inputs, so a plan can never land in whatever subscription
  # happens to be the Azure CLI default.
  subscription_id = var.subscription_id
  tenant_id       = var.tenant_id

  storage_use_azuread = true

  # Register only what this configuration uses.
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.Compute",
    "Microsoft.DevTestLab",
    "Microsoft.Insights",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.Storage",
    "Microsoft.Web",
  ]

  features {
    # Azure adds a "Failure Anomalies" alert rule next to every Application
    # Insights resource. Terraform doesn't own it, so keep it disabled; this also
    # lets `terraform destroy` remove the resource group cleanly.
    application_insights {
      disable_generated_rule = true
    }

    resource_group {
      prevent_deletion_if_contains_resources = true
    }

    virtual_machine {
      delete_os_disk_on_deletion = true
    }
  }
}
