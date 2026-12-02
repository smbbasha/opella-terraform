mock_provider "azurerm" {}

variables {
  name                                   = "app-opella-dev-cin-ab12"
  service_plan_name                      = "asp-opella-dev-cin"
  resource_group_name                    = "rg-opella-dev-cin"
  location                               = "centralindia"
  sku_name                               = "P1v3"
  application_stack                      = { python_version = "3.12" }
  integration_subnet_id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-cin/providers/Microsoft.Network/virtualNetworks/vnet-opella-dev-cin/subnets/snet-app-integration"
  private_endpoint_subnet_id             = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-cin/providers/Microsoft.Network/virtualNetworks/vnet-opella-dev-cin/subnets/snet-private-endpoints"
  private_dns_zone_ids                   = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-cin/providers/Microsoft.Network/privateDnsZones/privatelink.azurewebsites.net"]
  application_insights_connection_string = "InstrumentationKey=00000000-0000-0000-0000-000000000000"
  log_analytics_workspace_id             = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-cin/providers/Microsoft.OperationalInsights/workspaces/log-opella-dev-cin"
}

run "transport_is_hardened" {
  command = plan

  assert {
    condition     = azurerm_linux_web_app.this.https_only
    error_message = "HTTPS only must be on."
  }

  assert {
    condition     = azurerm_linux_web_app.this.site_config[0].minimum_tls_version == "1.2" && azurerm_linux_web_app.this.site_config[0].scm_minimum_tls_version == "1.2"
    error_message = "TLS 1.2 is the floor for both the app and SCM."
  }

  assert {
    condition     = azurerm_linux_web_app.this.site_config[0].ftps_state == "Disabled"
    error_message = "FTP and FTPS must be disabled."
  }
}

run "no_public_or_password_access" {
  command = plan

  assert {
    condition     = azurerm_linux_web_app.this.public_network_access_enabled == false
    error_message = "Public network access must be off by default."
  }

  assert {
    condition     = !azurerm_linux_web_app.this.ftp_publish_basic_authentication_enabled && !azurerm_linux_web_app.this.webdeploy_publish_basic_authentication_enabled
    error_message = "Basic-auth publishing must be disabled."
  }

  assert {
    condition     = azurerm_linux_web_app.this.site_config[0].ip_restriction_default_action == "Deny" && azurerm_linux_web_app.this.site_config[0].scm_ip_restriction_default_action == "Deny"
    error_message = "Access restrictions must default to Deny."
  }

  assert {
    condition     = azurerm_linux_web_app.this.site_config[0].remote_debugging_enabled == false
    error_message = "Remote debugging must be off."
  }
}

run "traffic_stays_in_the_vnet" {
  command = plan

  assert {
    condition     = azurerm_linux_web_app.this.site_config[0].vnet_route_all_enabled
    error_message = "All outbound traffic should route through the VNet."
  }

  assert {
    condition     = azurerm_private_endpoint.this.private_service_connection[0].subresource_names == tolist(["sites"])
    error_message = "Private endpoint must target the sites sub-resource."
  }

  assert {
    condition     = azurerm_linux_web_app.this.identity[0].type == "SystemAssigned"
    error_message = "The app should run with a managed identity."
  }
}

run "zone_balancing_needs_two_instances" {
  command = plan

  variables {
    zone_balancing_enabled = true
    worker_count           = 1
  }

  expect_failures = [azurerm_service_plan.this]
}
