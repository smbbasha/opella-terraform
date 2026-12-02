locals {
  uses_container = var.application_stack.docker_image_name != null

  # Platform settings win over anything passed in, so they cannot be switched off by accident.
  app_settings = merge(var.app_settings, {
    APPLICATIONINSIGHTS_CONNECTION_STRING     = var.application_insights_connection_string
    APPLICATIONINSIGHTS_AUTHENTICATION_STRING = "Authorization=AAD"
  })
}

resource "azurerm_service_plan" "this" {
  #checkov:skip=CKV_AZURE_211:SKU is chosen per environment. Prod runs P1v3; B1 in dev is deliberate.
  #checkov:skip=CKV_AZURE_212:Instance count is set per environment. Prod runs 3.
  #checkov:skip=CKV_AZURE_225:Zone redundancy is set per environment. Prod has it on.
  name                   = var.service_plan_name
  resource_group_name    = var.resource_group_name
  location               = var.location
  os_type                = "Linux"
  sku_name               = var.sku_name
  worker_count           = var.worker_count
  zone_balancing_enabled = var.zone_balancing_enabled
  tags                   = var.tags

  lifecycle {
    precondition {
      condition     = !var.zone_balancing_enabled || var.worker_count >= 2
      error_message = "Zone balancing needs at least 2 instances (worker_count >= 2)."
    }
  }
}

resource "azurerm_linux_web_app" "this" {
  #checkov:skip=CKV_AZURE_13:Users authenticate in the application itself; the site is only reachable through its private endpoint.
  #checkov:skip=CKV_AZURE_17:Mutual TLS is not required for a private-only app. Turn on client certificates if callers can present them.
  #checkov:skip=CKV_AZURE_88:The app is stateless and needs no Azure Files mount.
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.this.id

  https_only                    = true
  public_network_access_enabled = var.public_network_access_enabled
  virtual_network_subnet_id     = var.integration_subnet_id
  client_affinity_enabled       = false

  # No publishing passwords. Deployments authenticate with Entra ID.
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false

  identity {
    type = "SystemAssigned"
  }

  site_config {
    always_on                = true
    ftps_state               = "Disabled"
    http2_enabled            = true
    minimum_tls_version      = var.minimum_tls_version
    scm_minimum_tls_version  = var.minimum_tls_version
    remote_debugging_enabled = false
    use_32_bit_worker        = false
    websockets_enabled       = false
    vnet_route_all_enabled   = true

    health_check_path                 = var.health_check_path
    health_check_eviction_time_in_min = 5

    # Anything not explicitly allowed is refused. Private endpoint traffic is not
    # subject to these rules, so the app stays reachable from inside the VNet.
    ip_restriction_default_action     = "Deny"
    scm_ip_restriction_default_action = "Deny"

    container_registry_use_managed_identity = local.uses_container

    application_stack {
      python_version      = var.application_stack.python_version
      node_version        = var.application_stack.node_version
      dotnet_version      = var.application_stack.dotnet_version
      docker_image_name   = var.application_stack.docker_image_name
      docker_registry_url = var.application_stack.docker_registry_url
    }
  }

  # Short-lived logs on the instance for quick troubleshooting. The long-term copy
  # goes to Log Analytics through the diagnostic setting below.
  logs {
    detailed_error_messages = true
    failed_request_tracing  = true

    http_logs {
      file_system {
        retention_in_days = 7
        retention_in_mb   = 35
      }
    }
  }

  app_settings = local.app_settings
  tags         = var.tags

  lifecycle {
    # Set by the deployment pipeline, not by Terraform.
    ignore_changes = [
      app_settings["WEBSITE_RUN_FROM_PACKAGE"],
    ]
  }
}

resource "azurerm_private_endpoint" "this" {
  name                          = "pep-${var.name}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  subnet_id                     = var.private_endpoint_subnet_id
  custom_network_interface_name = "nic-pep-${var.name}"
  tags                          = var.tags

  private_service_connection {
    name                           = "psc-${var.name}"
    private_connection_resource_id = azurerm_linux_web_app.this.id
    subresource_names              = ["sites"]
    is_manual_connection           = false
  }

  # Registers both <app>.privatelink.azurewebsites.net and the .scm record.
  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = var.private_dns_zone_ids
  }
}

resource "azurerm_monitor_diagnostic_setting" "web_app" {
  name                       = "diag-${var.name}"
  target_resource_id         = azurerm_linux_web_app.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = toset(var.diagnostic_log_categories)

    content {
      category = enabled_log.value
    }
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
