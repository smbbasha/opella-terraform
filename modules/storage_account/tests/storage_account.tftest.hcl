mock_provider "azurerm" {}

variables {
  name                = "stopelladeveusab12"
  resource_group_name = "rg-opella-dev-eus"
  location            = "eastus"
  containers          = ["data"]
}

run "locked_down_by_default" {
  command = plan

  assert {
    condition     = azurerm_storage_account.this.shared_access_key_enabled == false
    error_message = "Account keys must be disabled; access is through Entra ID."
  }

  assert {
    condition     = azurerm_storage_account.this.public_network_access_enabled == false && azurerm_storage_account.this.network_rules[0].default_action == "Deny"
    error_message = "The account must not be reachable from the internet."
  }

  assert {
    condition     = azurerm_storage_account.this.allow_nested_items_to_be_public == false
    error_message = "Anonymous blob access must be off."
  }

  assert {
    condition     = azurerm_storage_account.this.min_tls_version == "TLS1_2" && azurerm_storage_account.this.https_traffic_only_enabled
    error_message = "HTTPS with TLS 1.2+ only."
  }

  assert {
    condition     = azurerm_storage_account.this.blob_properties[0].versioning_enabled && azurerm_storage_account.this.blob_properties[0].delete_retention_policy[0].days == 7
    error_message = "Versioning and soft delete should be on."
  }

  assert {
    condition     = azurerm_storage_container.this["data"].container_access_type == "private"
    error_message = "Containers must be private."
  }
}

run "private_endpoint_and_logs" {
  command = plan

  variables {
    private_endpoint = {
      subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-eus/providers/Microsoft.Network/virtualNetworks/vnet-opella-dev-eus/subnets/snet-private-endpoints"
      private_dns_zone_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-eus/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"]
    }
    diagnostics = {
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-eus/providers/Microsoft.OperationalInsights/workspaces/log-opella-dev-eus"
    }
  }

  assert {
    condition     = azurerm_private_endpoint.blob[0].private_service_connection[0].subresource_names == tolist(["blob"])
    error_message = "Private endpoint should target the blob sub-resource."
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.blob) == 1
    error_message = "Blob diagnostics should be sent to Log Analytics."
  }
}

run "rejects_bad_name" {
  command = plan

  variables {
    name = "Opella-Storage"
  }

  expect_failures = [var.name]
}

run "rejects_bad_replication" {
  command = plan

  variables {
    replication_type = "XYZ"
  }

  expect_failures = [var.replication_type]
}
