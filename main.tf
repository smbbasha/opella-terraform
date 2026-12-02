resource "random_string" "suffix" {
  length  = 4
  lower   = true
  upper   = false
  numeric = true
  special = false
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name_suffix}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_management_lock" "resource_group" {
  count = var.enable_delete_lock ? 1 : 0

  name       = "lock-cannot-delete"
  scope      = azurerm_resource_group.this.id
  lock_level = "CanNotDelete"
  notes      = "Managed by Terraform. Remove the lock before destroying this environment."
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${local.name_suffix}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = local.tags
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------

module "network" {
  source = "./modules/network"

  name                = "vnet-${local.name_suffix}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  address_space       = var.address_space
  subnets             = local.subnets
  private_dns_zones   = toset(local.private_dns_zones)
  tags                = local.tags
}

# ---------------------------------------------------------------------------
# Storage: private blob, reachable only from the VNet
# ---------------------------------------------------------------------------

module "storage" {
  source = "./modules/storage_account"

  name                = local.storage_account_name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  replication_type    = var.storage.replication_type
  containers          = var.storage.containers
  soft_delete_days    = var.storage.soft_delete_days

  private_endpoint = {
    subnet_id            = module.network.subnet_ids["private_endpoints"]
    private_dns_zone_ids = [module.network.private_dns_zone_ids["privatelink.blob.core.windows.net"]]
  }

  diagnostics = {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  }

  tags = local.tags
}

# ---------------------------------------------------------------------------
# Virtual machine: a dev box inside the VNet that can reach the private storage
# ---------------------------------------------------------------------------

module "vm" {
  source = "./modules/linux_vm"

  name                 = "vm-${local.name_suffix}-01"
  resource_group_name  = azurerm_resource_group.this.name
  location             = azurerm_resource_group.this.location
  subnet_id            = module.network.subnet_ids["workload"]
  size                 = var.vm.size
  zone                 = var.vm.zone
  admin_username       = var.vm.admin_username
  admin_ssh_public_key = var.admin_ssh_public_key
  os_disk              = var.vm.os_disk
  auto_shutdown        = var.vm.auto_shutdown
  admin_principal_ids  = var.vm_admin_principal_ids
  tags                 = local.tags
}

# The VM reads and writes blobs with its managed identity. No keys anywhere.
resource "azurerm_role_assignment" "vm_blob_access" {
  scope                = module.storage.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.vm.principal_id
  principal_type       = "ServicePrincipal"
}

# ---------------------------------------------------------------------------
# Optional: private web app
# ---------------------------------------------------------------------------

resource "azurerm_application_insights" "this" {
  count = var.web_app.enabled ? 1 : 0

  name                         = "appi-${local.name_suffix}"
  resource_group_name          = azurerm_resource_group.this.name
  location                     = azurerm_resource_group.this.location
  workspace_id                 = azurerm_log_analytics_workspace.this.id
  application_type             = "web"
  local_authentication_enabled = false
  tags                         = local.tags
}

module "web_app" {
  source = "./modules/web_app"
  count  = var.web_app.enabled ? 1 : 0

  name                = "app-${local.name_suffix}-${random_string.suffix.result}"
  service_plan_name   = "asp-${local.name_suffix}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location

  sku_name               = var.web_app.sku_name
  worker_count           = var.web_app.worker_count
  zone_balancing_enabled = var.web_app.zone_balancing_enabled
  application_stack      = var.web_app.application_stack
  app_settings           = var.web_app.app_settings
  health_check_path      = var.web_app.health_check_path

  integration_subnet_id      = module.network.subnet_ids["app_integration"]
  private_endpoint_subnet_id = module.network.subnet_ids["private_endpoints"]
  private_dns_zone_ids       = [module.network.private_dns_zone_ids["privatelink.azurewebsites.net"]]

  application_insights_connection_string = azurerm_application_insights.this[0].connection_string
  log_analytics_workspace_id             = azurerm_log_analytics_workspace.this.id

  tags = local.tags
}

resource "azurerm_role_assignment" "web_app_telemetry" {
  count = var.web_app.enabled ? 1 : 0

  scope                = azurerm_application_insights.this[0].id
  role_definition_name = "Monitoring Metrics Publisher"
  principal_id         = module.web_app[0].principal_id
  principal_type       = "ServicePrincipal"
}
